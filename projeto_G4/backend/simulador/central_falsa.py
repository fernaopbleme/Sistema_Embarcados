#!/usr/bin/env python3
"""
central_falsa.py — G4
Imita a ESP32 + FPGA publicando no broker MQTT, para testar nuvem, banco e app sem hardware.
Usa os mesmos tópicos que o firmware real vai usar (docs/topicos_mqtt.md).

Configuração: arquivo .env na raiz do repositório (copie de .env.example).
Uso:  python3 backend/simulador/central_falsa.py
"""
import json
import os
import ssl
import threading
import uuid
from datetime import datetime, timezone
from pathlib import Path

import paho.mqtt.client as mqtt

try:
    import certifi
    CA = certifi.where()
except ImportError:
    CA = None

RAIZ = Path(__file__).resolve().parents[2]


# ---------------------------------------------------------------- configuração
def ler_env():
    arq = RAIZ / ".env"
    if arq.exists():
        for linha in arq.read_text(encoding="utf-8").splitlines():
            linha = linha.strip()
            if linha and not linha.startswith("#") and "=" in linha:
                k, v = linha.split("=", 1)
                os.environ.setdefault(k.strip(), v.strip().strip('"'))


ler_env()
HOST = os.environ.get("MQTT_HOST", "")
PORTA = int(os.environ.get("MQTT_PORTA", "8883"))
USUARIO = os.environ.get("MQTT_USUARIO", "")
SENHA = os.environ.get("MQTT_SENHA", "")
TLS = os.environ.get("MQTT_TLS", "1") == "1"
P = os.environ.get("MQTT_PREFIXO", "g4")
ATRASO_S = int(os.environ.get("SIM_ATRASO_S", "10"))   # atraso de entrada/saída (0 a 120 s)

if not HOST:
    raise SystemExit("Falta MQTT_HOST no .env (copie .env.example para .env e preencha).")


def agora():
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


# ---------------------------------------------------------------- modelo da central
class Central:
    """Versão simplificada da unidade_controle + 4 mef_zona."""

    def __init__(self, cliente):
        self.c = cliente
        self.estado = "DESARMADO"      # DESARMADO, TEMPO_SAIDA, ARMADO, ATRASO, ALARME
        self.zonas = {n: {"estado": "MONITORA", "falha": False, "deg_retido": False,
                          "isolada": False, "s1": 0, "s2": 0} for n in range(1, 5)}
        self.timer = None
        self.lock = threading.RLock()

    # --- auxiliares
    def pronta(self, n):
        z = self.zonas[n]
        return z["isolada"] or not (z["falha"] or z["deg_retido"] or z["s1"] or z["s2"])

    def armada(self):
        return self.estado in ("ARMADO", "ATRASO", "ALARME")

    def cancelar_timer(self):
        if self.timer:
            self.timer.cancel()
            self.timer = None

    def depois(self, seg, func):
        self.cancelar_timer()
        self.timer = threading.Timer(seg, func)
        self.timer.daemon = True
        self.timer.start()

    # --- publicação
    def pub(self, topico, dados, retido=False):
        self.c.publish(f"{P}/{topico}", json.dumps(dados, ensure_ascii=False), qos=1, retain=retido)

    def pub_central(self):
        self.pub("central/estado", {"estado": self.estado, "atraso_s": ATRASO_S, "ts": agora()}, True)

    def pub_zona(self, n):
        z = self.zonas[n]
        self.pub(f"zona/{n}/estado", {"estado": "ISOLADA" if z["isolada"] else z["estado"],
                                      "falha": z["falha"], "pronta": self.pronta(n),
                                      "s1": z["s1"], "s2": z["s2"], "ts": agora()}, True)

    def evento(self, tipo, zona=None, detalhe="", origem="central"):
        self.pub("evento", {"id": str(uuid.uuid4()), "tipo": tipo, "zona": zona,
                            "detalhe": detalhe, "origem": origem, "ts": agora()})
        print(f"  evento: {tipo}" + (f" zona {zona}" if zona else "") + (f" ({detalhe})" if detalhe else ""))

    def pub_tudo(self):
        self.pub_central()
        for n in self.zonas:
            self.pub_zona(n)

    def mudar_central(self, novo):
        self.estado = novo
        self.pub_central()
        print(f"  central: {novo}")

    # --- comandos (vindos do teclado ou do app)
    def armar(self, origem):
        with self.lock:
            if self.estado != "DESARMADO":
                return False, "a central já está armada"
            nao = [n for n in self.zonas if not self.pronta(n)]
            if nao:
                return False, "zona(s) não pronta(s): " + ", ".join(map(str, nao))
            self.evento("ARMADO", detalhe=f"atraso {ATRASO_S} s", origem=origem)
            if ATRASO_S == 0:
                self._fim_saida()
            else:
                self.mudar_central("TEMPO_SAIDA")
                self.depois(ATRASO_S, self._fim_saida)
            return True, ""

    def _fim_saida(self):
        with self.lock:
            for n, z in self.zonas.items():
                if not z["isolada"]:
                    z["estado"] = "VIGIA"
                    self.pub_zona(n)
            self.mudar_central("ARMADO")

    def desarmar(self, origem):
        with self.lock:
            self.cancelar_timer()
            for n, z in self.zonas.items():
                if z["estado"] == "AL_DEG":
                    z["deg_retido"] = True        # degradado fica retido até reconhecer
                z["estado"] = "MONITORA"
                self.pub_zona(n)
            self.mudar_central("DESARMADO")
            self.evento("DESARMADO", origem=origem)
            return True, ""

    def reconhecer(self, origem):
        with self.lock:
            if self.estado != "DESARMADO":
                return False, "só é possível reconhecer com a central desarmada"
            for n, z in self.zonas.items():
                if z["deg_retido"] and not z["falha"]:
                    z["deg_retido"] = False
                    self.pub_zona(n)
            self.evento("RECONHECIDO", origem=origem)
            return True, ""

    def disparar(self, origem):
        """DISPARAR (IA): com a central armada vai direto ao ALARME, sem esperar o atraso."""
        with self.lock:
            if self.estado not in ("ARMADO", "ATRASO", "ALARME"):
                return False, "só é possível com a central armada"
            self.cancelar_timer()
            if self.estado != "ALARME":
                self.mudar_central("ALARME")
                zonas = [n for n, z in self.zonas.items() if z["estado"] in ("AL_NORMAL", "AL_DEG")]
                self.evento("ALARME", detalhe="antecipado: " + ("zonas " + ", ".join(map(str, zonas)) if zonas else "sem zona"),
                            origem=origem)
            return True, ""

    def isolar(self, n, isolada, origem):
        with self.lock:
            z = self.zonas[n]
            if z["isolada"] != isolada:
                z["isolada"] = isolada
                if not isolada and self.armada():
                    z["estado"] = "VIGIA"
                self.pub_zona(n)
                self.evento("ZONA_ISOLADA" if isolada else "ZONA_ATIVA", n, origem=origem)
            return True, ""

    # --- eventos físicos simulados (só pelo teclado)
    def violar(self, n, degradado=False):
        with self.lock:
            z = self.zonas[n]
            if z["isolada"]:
                print("  zona isolada: ignorado")
                return
            z["s1"] = 1
            z["s2"] = 0 if degradado else 1
            if not self.armada():
                self.pub_zona(n)
                self.evento("SENSOR", n, "central desarmada, sem alarme")
            else:
                z["estado"] = "AL_DEG" if degradado else "AL_NORMAL"
                self.pub_zona(n)
                self.evento("ZONA_VIOLADA", n, "só 1 sensor (degradado)" if degradado else "2 sensores")
                if self.estado == "ARMADO":
                    if ATRASO_S == 0:
                        self._disparar()
                    else:
                        self.mudar_central("ATRASO")
                        self.depois(ATRASO_S, self._disparar)
            # o sensor volta ao repouso depois de 2 s (como um PIR)
            threading.Timer(2, self._repouso, args=(n,)).start()

    def _repouso(self, n):
        with self.lock:
            self.zonas[n]["s1"] = self.zonas[n]["s2"] = 0
            self.pub_zona(n)

    def _disparar(self):
        with self.lock:
            self.mudar_central("ALARME")
            zonas = [n for n, z in self.zonas.items() if z["estado"] in ("AL_NORMAL", "AL_DEG")]
            self.evento("ALARME", detalhe="zonas " + ", ".join(map(str, zonas)))

    def alternar_falha(self, n):
        with self.lock:
            z = self.zonas[n]
            z["falha"] = not z["falha"]
            if z["falha"] and self.armada() and not z["isolada"]:
                z["estado"] = "AL_DEG"
            self.pub_zona(n)
            self.evento("FALHA" if z["falha"] else "FALHA_RESOLVIDA", n, "laço de presença")

    def alternar_isolada(self, n):
        with self.lock:
            z = self.zonas[n]
            z["isolada"] = not z["isolada"]
            self.pub_zona(n)
            self.evento("ZONA_ISOLADA" if z["isolada"] else "ZONA_ATIVA", n)


# ---------------------------------------------------------------- MQTT
cliente = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2, client_id=f"g4-central-falsa-{uuid.uuid4().hex[:6]}")
central = Central(cliente)

if USUARIO:
    cliente.username_pw_set(USUARIO, SENHA)
if TLS:
    cliente.tls_set(ca_certs=CA, cert_reqs=ssl.CERT_REQUIRED)
# "testamento": se a conexão cair sem aviso, o broker publica offline sozinho
cliente.will_set(f"{P}/esp/status", "offline", qos=1, retain=True)


def ao_conectar(c, _u, _f, rc, _p):
    if rc != 0:
        print("Falha ao conectar:", rc)
        return
    print(f"Conectado a {HOST}:{PORTA}")
    c.publish(f"{P}/esp/status", "online", qos=1, retain=True)
    c.subscribe(f"{P}/cmd", qos=1)
    central.pub_tudo()


def ao_receber(_c, _u, msg):
    try:
        d = json.loads(msg.payload)
        cmd, cid, origem = d["cmd"].upper(), d.get("id", ""), d.get("origem", "app")
        zona = d.get("zona")
    except (ValueError, KeyError, AttributeError):
        print("  comando inválido ignorado:", msg.payload[:80])
        return
    acoes = {"ARMAR": central.armar, "DESARMAR": central.desarmar, "RECONHECER": central.reconhecer,
             "DISPARAR": central.disparar}
    if cmd in ("ISOLAR", "REATIVAR"):
        if zona not in (1, 2, 3, 4):
            ok, motivo = False, "zona inválida"
        else:
            ok, motivo = central.isolar(zona, cmd == "ISOLAR", origem)
    elif cmd not in acoes:
        ok, motivo = False, f"comando desconhecido: {cmd}"
    else:
        ok, motivo = acoes[cmd](origem)
    alvo = f" zona {zona}" if zona else ""
    print(f"  comando {cmd}{alvo} de {origem}: {'aceito' if ok else 'recusado - ' + motivo}")
    resposta = {"id": cid, "cmd": cmd, "ok": ok, "motivo": motivo, "ts": agora()}
    if zona:
        resposta["zona"] = zona
    central.pub("cmd/resposta", resposta)


cliente.on_connect = ao_conectar
cliente.on_message = ao_receber

AJUDA = """
Comandos (digite e Enter):
  a        armar                 d        desarmar
  r        reconhecer degradado  s        mostrar estado
  1 a 4    violar a zona (2 sensores -> AL_NORMAL)
  1d a 4d  violar só com 1 sensor (-> AL_DEG)
  f1 a f4  liga/desliga falha (cabo solto)
  i1 a i4  isola/ativa a zona
  q        sair
"""


def main():
    cliente.connect(HOST, PORTA, keepalive=30)
    cliente.loop_start()
    print(AJUDA)
    try:
        while True:
            t = input("> ").strip().lower()
            if t == "q":
                break
            elif t == "a":
                ok, m = central.armar("teclado")
                if not ok:
                    print("  recusado:", m)
            elif t == "d":
                central.desarmar("teclado")
            elif t == "r":
                ok, m = central.reconhecer("teclado")
                if not ok:
                    print("  recusado:", m)
            elif t == "s":
                print("  central:", central.estado)
                for n, z in central.zonas.items():
                    print(f"  zona {n}: {z} pronta={central.pronta(n)}")
            elif t in ("1", "2", "3", "4"):
                central.violar(int(t))
            elif len(t) == 2 and t[0] in "1234" and t[1] == "d":
                central.violar(int(t[0]), degradado=True)
            elif len(t) == 2 and t[0] == "f" and t[1] in "1234":
                central.alternar_falha(int(t[1]))
            elif len(t) == 2 and t[0] == "i" and t[1] in "1234":
                central.alternar_isolada(int(t[1]))
            elif t:
                print(AJUDA)
    except (KeyboardInterrupt, EOFError):
        pass
    cliente.publish(f"{P}/esp/status", "offline", qos=1, retain=True).wait_for_publish(2)
    cliente.loop_stop()
    cliente.disconnect()
    print("Fim.")


if __name__ == "__main__":
    main()
