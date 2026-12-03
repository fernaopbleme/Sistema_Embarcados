#!/usr/bin/env python3
"""
ponte.py — G4
Backend que liga o broker MQTT (EMQX) ao banco (Supabase).

  MQTT -> banco : estado retido vai para estado_atual; g4/evento vai para eventos;
                  g4/cmd/resposta completa a linha do comando em comandos.
  banco -> MQTT : a cada 1 s procura comandos novos (enviado_em vazio) e publica em g4/cmd.
  Avisos        : zona violada, alarme, falha, central sem internet -> ntfy (push no celular)
                  e, se configurado, Telegram.

Configuração: .env na raiz do repositório (local) ou variáveis de ambiente (VM).
Uso: python3 backend/ponte/ponte.py
"""
import json
import logging
import os
import re
import ssl
import time
import uuid
from collections import deque
from datetime import datetime, timedelta, timezone
from pathlib import Path

import httpx
import paho.mqtt.client as mqtt

from ntfy import Ntfy
from telegram import Bot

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
TELEGRAM_TOKEN = os.environ.get("TELEGRAM_TOKEN", "")   # opcional: sem ele a ponte roda sem bot
NTFY_TOPICO = os.environ.get("NTFY_TOPICO", "")         # opcional: sem ele, sem push pelo ntfy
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
            "select": "id,cmd,usuario,criado_em,zona,origem", "enviado_em": "is.null", "order": "criado_em.asc"}))
        return r.json() if r.status_code == 200 else []

    def atualizar_comando(self, cid, campos):
        self._ok(self.http.patch("/comandos", params={"id": f"eq.{cid}"}, json=campos))

    # --- Telegram
    def perfis_com_telegram(self):
        r = self._ok(self.http.get("/perfis", params={"select": "telegram_chat_id",
                                                      "telegram_chat_id": "not.is.null"}))
        return r.json() if r.status_code == 200 else []

    def vincular_telegram(self, codigo, chat_id):
        """Acha o perfil pelo código de uso único, salva o chat e apaga o código."""
        r = self._ok(self.http.patch("/perfis", params={"telegram_token": f"eq.{codigo}"},
                                     headers={"Prefer": "return=representation"},
                                     json={"telegram_chat_id": chat_id, "telegram_token": None}))
        linhas = r.json() if r.status_code == 200 else []
        return linhas[0] if linhas else None

    def chat_vinculado(self, chat_id):
        r = self._ok(self.http.get("/perfis", params={"select": "id", "telegram_chat_id": f"eq.{chat_id}"}))
        return r.status_code == 200 and len(r.json()) > 0

    def resumo_estado(self):
        r = self._ok(self.http.get("/estado_atual", params={"select": "chave,dados"}))
        est = {l["chave"]: l["dados"] for l in r.json()} if r.status_code == 200 else {}
        linhas = [f"Central: {NOME_CENTRAL.get(est.get('central', {}).get('estado'), 'sem informação')}"]
        if est.get("esp", {}).get("status") != "online":
            linhas.append("(central sem internet: pode estar desatualizado)")
        for n in range(1, 5):
            z = est.get(f"zona/{n}", {})
            extra = " - FALHA" if z.get("falha") else ""
            linhas.append(f"Zona {n} ({COMODOS[n]}): {NOME_ZONA.get(z.get('estado'), 'sem informação')}{extra}")
        return "\n".join(linhas)


def agora():
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def ler_ts(texto):
    return datetime.fromisoformat(texto.replace("Z", "+00:00"))


# ---------------------------------------------------------------- textos dos avisos
COMODOS = {1: "noroeste", 2: "nordeste", 3: "sudoeste", 4: "sudeste"}
NOME_CENTRAL = {"DESARMADO": "desarmada", "TEMPO_SAIDA": "armando (tempo de saída)",
                "ARMADO": "armada", "ATRASO": "atraso de entrada", "ALARME": "EM ALARME"}
NOME_ZONA = {"ISOLADA": "isolada", "MONITORA": "monitorando", "VIGIA": "vigiando",
             "CONFIRMA": "confirmando", "AL_NORMAL": "VIOLADA", "AL_DEG": "VIOLADA (degradado)"}


def texto_aviso(e):
    """Só estes eventos viram aviso; o resto fica no histórico do app.
    Devolve (título, texto, prioridade 1-5 do ntfy, tags/emojis do ntfy) ou None."""
    z, d = e.get("zona"), e.get("detalhe") or ""
    onde = f"Zona {z} ({COMODOS.get(z, '?')})"
    return {
        "ZONA_VIOLADA": (f"🚨 {onde} violada", d or "sensor disparou", 5, ["rotating_light"]),
        "ALARME": ("🔊 ALARME DISPARADO", d or "sirene e contramedidas ligadas", 5, ["loudspeaker"]),
        "FALHA": (f"⚠️ Falha na {onde.lower()}", d or "verifique o sensor", 4, ["warning"]),
        "ESP_REINICIADA": ("⚠️ ESP32 reiniciada", "travou e foi reiniciada pelo FPGA", 3, ["warning"]),
    }.get(e.get("tipo"))


def avisar(aviso):
    """Manda o aviso por todos os canais configurados."""
    titulo, texto, prioridade, tags = aviso
    if push:
        push.avisar(titulo, texto, prioridade, tags)
    if bot:
        bot.avisar_todos(f"{titulo}\n{texto}")


banco = Banco()
bot = Bot(TELEGRAM_TOKEN, banco, os.environ.get("TELEGRAM_API", "https://api.telegram.org")) \
    if TELEGRAM_TOKEN else None
push = Ntfy(NTFY_TOPICO, os.environ.get("NTFY_SERVIDOR", "https://ntfy.sh"),
            os.environ.get("NTFY_TOKEN") or None) if NTFY_TOPICO else None
avisados = deque(maxlen=200)     # ids de eventos já avisados (QoS 1 pode repetir mensagem)
ultimo_esp = {"status": None}    # para avisar só quando a ESP muda de online/offline

# ---------------------------------------------------------------- MQTT -> banco
RE_ZONA = re.compile(rf"^{re.escape(P)}/zona/([1-4])/estado$")


def ao_receber(_c, _u, msg):
    topico = msg.topic
    try:
        if topico == f"{P}/esp/status":
            texto = msg.payload.decode()
            banco.salvar_estado("esp", {"status": texto}, agora())
            log.info("ESP %s", texto)
            anterior, ultimo_esp["status"] = ultimo_esp["status"], texto
            if anterior is not None and anterior != texto:
                avisar(("📡 Central sem internet", "os avisos podem atrasar", 4, ["satellite"])
                       if texto == "offline" else
                       ("✅ Central conectada de novo", "avisos normalizados", 2, ["white_check_mark"]))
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
            aviso = texto_aviso(dados)
            if aviso and dados["id"] not in avisados:
                avisados.append(dados["id"])
                avisar(aviso)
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
        origem = cmd.get("origem") or "app"
        pedido = {"cmd": cmd["cmd"], "id": cmd["id"],
                  "origem": "ia" if origem == "ia" else f"{origem}:{cmd['usuario']}"}
        if cmd.get("zona"):
            pedido["zona"] = cmd["zona"]
        cliente.publish(f"{P}/cmd", json.dumps(pedido), qos=1)
        banco.atualizar_comando(cmd["id"], {"enviado_em": agora()})
        log.info("comando %s enviado", cmd["cmd"])


def main():
    cliente.connect(env("MQTT_HOST"), int(os.environ.get("MQTT_PORTA", "8883")), keepalive=30)
    cliente.loop_start()
    if bot:
        bot.iniciar()
    log.info("avisos: ntfy %s, Telegram %s", "ligado" if push else "desligado (falta NTFY_TOPICO)",
             "ligado" if bot else "desligado")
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
