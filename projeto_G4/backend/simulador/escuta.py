#!/usr/bin/env python3
"""
escuta.py — G4
Mostra tudo que passa no broker (g4/#) e, opcionalmente, manda um comando como se fosse o app.

Uso:
  python3 backend/simulador/escuta.py                  # só escuta
  python3 backend/simulador/escuta.py --cmd DESARMAR   # manda o comando, mostra a resposta e continua escutando
Comandos: ARMAR, DESARMAR, RECONHECER
"""
import argparse
import json
import os
import ssl
import uuid
from datetime import datetime
from pathlib import Path

import paho.mqtt.client as mqtt

try:
    import certifi
    CA = certifi.where()
except ImportError:
    CA = None

RAIZ = Path(__file__).resolve().parents[2]
arq = RAIZ / ".env"
if arq.exists():
    for linha in arq.read_text(encoding="utf-8").splitlines():
        linha = linha.strip()
        if linha and not linha.startswith("#") and "=" in linha:
            k, v = linha.split("=", 1)
            os.environ.setdefault(k.strip(), v.strip().strip('"'))

P = os.environ.get("MQTT_PREFIXO", "g4")
ap = argparse.ArgumentParser()
ap.add_argument("--cmd", choices=["ARMAR", "DESARMAR", "RECONHECER"], type=str.upper)
args = ap.parse_args()

c = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2, client_id=f"g4-escuta-{uuid.uuid4().hex[:6]}")
c.username_pw_set(os.environ.get("MQTT_USUARIO", ""), os.environ.get("MQTT_SENHA", ""))
if os.environ.get("MQTT_TLS", "1") == "1":
    c.tls_set(ca_certs=CA, cert_reqs=ssl.CERT_REQUIRED)


def ao_conectar(cli, _u, _f, rc, _p):
    if rc != 0:
        print("Falha ao conectar:", rc)
        return
    print("Escutando g4/# ... (Ctrl+C para sair)\n")
    cli.subscribe(f"{P}/#", qos=1)
    if args.cmd:
        pedido = {"cmd": args.cmd, "id": str(uuid.uuid4()), "origem": "app:escuta"}
        cli.publish(f"{P}/cmd", json.dumps(pedido), qos=1)


def ao_receber(_cli, _u, msg):
    hora = datetime.now().strftime("%H:%M:%S")
    retido = " (retida)" if msg.retain else ""
    try:
        dados = json.loads(msg.payload)
        texto = json.dumps(dados, ensure_ascii=False)
    except ValueError:
        texto = msg.payload.decode(errors="replace")
    print(f"{hora}  {msg.topic}{retido}\n          {texto}")


c.on_connect = ao_conectar
c.on_message = ao_receber
c.connect(os.environ["MQTT_HOST"], int(os.environ.get("MQTT_PORTA", "8883")), keepalive=30)
try:
    c.loop_forever()
except KeyboardInterrupt:
    print("\nFim.")
