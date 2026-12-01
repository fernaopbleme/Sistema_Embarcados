#!/usr/bin/env python3
"""
ponte.py — G4
Backend que liga o broker MQTT (EMQX) ao banco (Supabase).

  MQTT -> banco : estado retido vai para estado_atual; g4/evento vai para eventos;
                  g4/cmd/resposta completa a linha do comando em comandos.
  banco -> MQTT : a cada 1 s procura comandos novos (enviado_em vazio) e publica em g4/cmd.

Configuração: .env na raiz do repositório (local) ou variáveis de ambiente (Azure).
Uso: python3 backend/ponte/ponte.py
"""
import json
import logging
import os
import re
import ssl
import time
import uuid
from datetime import datetime, timedelta, timezone
from pathlib import Path

import httpx
import paho.mqtt.client as mqtt

try:
    import certifi
    CA = certifi.where()
except ImportError:
    CA = None

# ---------------------------------------------------------------- configuração
RAIZ = Path(__file__).resolve().parents[2]
arq = RAIZ / ".env"
if arq.exists():
    for linha in arq.read_text(encoding="utf-8").splitlines():
        linha = linha.strip()
        if linha and not linha.startswith("#") and "=" in linha:
            k, v = linha.split("=", 1)
            os.environ.setdefault(k.strip(), v.strip().strip('"'))


def env(nome, padrao=None):
    v = os.environ.get(nome, padrao)
    if v is None or v == "":
        raise SystemExit(f"Falta {nome} no .env / nas variáveis de ambiente.")
    return v


P = os.environ.get("MQTT_PREFIXO", "g4")
# o backend pode ter usuário próprio no broker; se não tiver, usa o do .env
MQTT_USUARIO = os.environ.get("BACKEND_MQTT_USUARIO") or env("MQTT_USUARIO")
MQTT_SENHA = os.environ.get("BACKEND_MQTT_SENHA") or env("MQTT_SENHA")
REST = os.environ.get("SUPABASE_REST_URL") or env("SUPABASE_URL").rstrip("/") + "/rest/v1"
CHAVE = env("SUPABASE_SERVICE_KEY")
COMANDO_VALIDADE_S = 60   # comando mais velho que isso é descartado (não arma a casa horas depois)

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(message)s", datefmt="%H:%M:%S")
log = logging.getLogger("ponte")
logging.getLogger("httpx").setLevel(logging.WARNING)   # sem uma linha por requisição


# ---------------------------------------------------------------- banco (API REST do Supabase)
class Banco:
    def __init__(self):
        self.http = httpx.Client(base_url=REST, timeout=10, headers={
            "apikey": CHAVE, "Authorization": f"Bearer {CHAVE}", "Content-Type": "application/json"})

    def _ok(self, r):
        if r.status_code >= 300:
            log.error("Supabase %s %s: %s", r.request.method, r.request.url.path, r.text[:200])
        return r

    def salvar_estado(self, chave, dados, ts):
        # upsert: cria a linha ou substitui a que já existe com a mesma chave
        self._ok(self.http.post("/estado_atual", params={"on_conflict": "chave"},
                                headers={"Prefer": "resolution=merge-duplicates"},
                                json={"chave": chave, "dados": dados, "ts": ts,
                                      "atualizado_em": agora()}))

    def salvar_evento(self, e):
        # mesma id repetida (QoS 1) é ignorada
        self._ok(self.http.post("/eventos", params={"on_conflict": "id"},
                                headers={"Prefer": "resolution=ignore-duplicates"},
                                json={"id": e["id"], "tipo": e["tipo"], "zona": e.get("zona"),
                                      "detalhe": e.get("detalhe", ""), "origem": e.get("origem", "central"),
                                      "ts": e["ts"]}))

    def comandos_pendentes(self):
        r = self._ok(self.http.get("/comandos", params={
            "select": "id,cmd,usuario,criado_em", "enviado_em": "is.null", "order": "criado_em.asc"}))
        return r.json() if r.status_code == 200 else []

    def atualizar_comando(self, cid, campos):
        self._ok(self.http.patch("/comandos", params={"id": f"eq.{cid}"}, json=campos))


def agora():
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def ler_ts(texto):
    return datetime.fromisoformat(texto.replace("Z", "+00:00"))


banco = Banco()

# ---------------------------------------------------------------- MQTT -> banco
RE_ZONA = re.compile(rf"^{re.escape(P)}/zona/([1-4])/estado$")


def ao_receber(_c, _u, msg):
    topico = msg.topic
    try:
        if topico == f"{P}/esp/status":
            texto = msg.payload.decode()
            banco.salvar_estado("esp", {"status": texto}, agora())
            log.info("ESP %s", texto)
            return
        dados = json.loads(msg.payload)
        if topico == f"{P}/central/estado":
            banco.salvar_estado("central", dados, dados.get("ts") or agora())
            log.info("central %s", dados.get("estado"))
        elif (m := RE_ZONA.match(topico)):
            banco.salvar_estado(f"zona/{m.group(1)}", dados, dados.get("ts") or agora())
        elif topico == f"{P}/evento":
            banco.salvar_evento(dados)
            log.info("evento %s%s", dados.get("tipo"), f" zona {dados['zona']}" if dados.get("zona") else "")
        elif topico == f"{P}/cmd/resposta":
            uuid.UUID(str(dados.get("id")))          # ignora respostas sem id válido
            banco.atualizar_comando(dados["id"], {"ok": bool(dados.get("ok")),
                                                  "motivo": dados.get("motivo") or None,
                                                  "respondido_em": agora()})
            log.info("resposta %s: %s", dados.get("cmd"), "ok" if dados.get("ok") else dados.get("motivo"))
    except (ValueError, KeyError, TypeError) as erro:
        log.warning("mensagem ignorada em %s: %s", topico, erro)
    except httpx.HTTPError as erro:
        log.error("falha ao falar com o Supabase: %s", erro)


def ao_conectar(c, _u, _f, rc, _p):
    if rc != 0:
        log.error("falha ao conectar no broker: %s", rc)
        return
    log.info("conectado ao broker")
    for t in ("esp/status", "central/estado", "zona/+/estado", "evento", "cmd/resposta"):
        c.subscribe(f"{P}/{t}", qos=1)


cliente = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2, client_id=f"g4-ponte-{uuid.uuid4().hex[:6]}")
cliente.username_pw_set(MQTT_USUARIO, MQTT_SENHA)
if os.environ.get("MQTT_TLS", "1") == "1":
    cliente.tls_set(ca_certs=CA, cert_reqs=ssl.CERT_REQUIRED)
cliente.on_connect = ao_conectar
cliente.on_message = ao_receber


# ---------------------------------------------------------------- banco -> MQTT
def enviar_comandos():
    for cmd in banco.comandos_pendentes():
        idade = datetime.now(timezone.utc) - ler_ts(cmd["criado_em"])
        if idade > timedelta(seconds=COMANDO_VALIDADE_S):
            banco.atualizar_comando(cmd["id"], {"enviado_em": agora(), "ok": False,
                                                "motivo": "expirado (backend estava fora do ar)",
                                                "respondido_em": agora()})
            log.warning("comando %s expirado", cmd["cmd"])
            continue
        pedido = {"cmd": cmd["cmd"], "id": cmd["id"], "origem": f"app:{cmd['usuario']}"}
        cliente.publish(f"{P}/cmd", json.dumps(pedido), qos=1)
        banco.atualizar_comando(cmd["id"], {"enviado_em": agora()})
        log.info("comando %s enviado", cmd["cmd"])


def main():
    cliente.connect(env("MQTT_HOST"), int(os.environ.get("MQTT_PORTA", "8883")), keepalive=30)
    cliente.loop_start()
    log.info("ponte rodando (Ctrl+C para parar)")
    try:
        while True:
            if cliente.is_connected():
                try:
                    enviar_comandos()
                except httpx.HTTPError as erro:
                    log.error("falha ao buscar comandos: %s", erro)
            time.sleep(1)
    except KeyboardInterrupt:
        pass
    cliente.loop_stop()
    cliente.disconnect()
    log.info("fim")


if __name__ == "__main__":
    main()
