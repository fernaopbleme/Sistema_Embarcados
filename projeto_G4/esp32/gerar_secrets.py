#!/usr/bin/env python3
"""gerar_secrets.py — G4
Monta esp32/alarme_g4/secrets.h (e o mesmo em esp32/ponte_nuvem_g4/) a partir do .env (projeto_G4/.env) e do certificado do EMQX,
para não precisar copiar senha e certificado à mão (e errar uma aspa).

Uso (da pasta projeto_G4):   python3 esp32/gerar_secrets.py
Precisa no .env:
    WIFI_SSID=...            rede 2,4 GHz (o roteador do celular serve)
    WIFI_SENHA=...
    ESP_MQTT_SENHA=...       senha do usuário g4-esp32 no EMQX
    (opcionais) ESP_MQTT_USUARIO=g4-esp32   ESP_CA_ARQUIVO=/caminho/do/certificado.crt
E já tem: MQTT_HOST, MQTT_PORTA, MQTT_PREFIXO.
O certificado: EMQX > deployment > Overview > CA Certificate (download). O script procura em
ESP_CA_ARQUIVO, depois em esp32/*.crt, depois o .crt mais novo da pasta Downloads.
O secrets.h fica fora do GitHub (.gitignore). Nenhuma senha é mostrada na tela.
"""
import glob
import os
import sys

AQUI = os.path.dirname(os.path.abspath(__file__))
RAIZ = os.path.dirname(AQUI)
ENV = os.path.join(RAIZ, ".env")
# o mesmo arquivo serve para os dois firmwares (repositorio e ponte do project_G4)
SAIDAS = [os.path.join(AQUI, pasta, "secrets.h") for pasta in ("alarme_g4", "ponte_nuvem_g4")
          if os.path.isdir(os.path.join(AQUI, pasta))]


def ler_env(caminho):
    valores = {}
    with open(caminho, encoding="utf-8") as f:
        for linha in f:
            linha = linha.strip()
            if not linha or linha.startswith("#") or "=" not in linha:
                continue
            k, v = linha.split("=", 1)
            v = v.strip()
            if len(v) >= 2 and v[0] == v[-1] and v[0] in "\"'":
                v = v[1:-1]
            valores[k.strip()] = v
    return valores


def achar_ca(env):
    candidatos = []
    if env.get("ESP_CA_ARQUIVO"):
        candidatos.append(os.path.expanduser(env["ESP_CA_ARQUIVO"]))
    candidatos += sorted(glob.glob(os.path.join(AQUI, "*.crt")) + glob.glob(os.path.join(AQUI, "*.pem")))
    baixados = glob.glob(os.path.expanduser("~/Downloads/*.crt")) + glob.glob(os.path.expanduser("~/Downloads/*.pem"))
    candidatos += sorted(baixados, key=os.path.getmtime, reverse=True)
    for c in candidatos:
        try:
            texto = open(c, encoding="utf-8").read()
        except OSError:
            continue
        if "BEGIN CERTIFICATE" in texto:
            return c, texto.strip()
    return None, None


def c_texto(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def main():
    if not os.path.exists(ENV):
        sys.exit(f"Não achei o .env em {ENV}. Rode da pasta projeto_G4.")
    env = ler_env(ENV)
    faltam = [k for k in ("WIFI_SSID", "WIFI_SENHA", "ESP_MQTT_SENHA", "MQTT_HOST") if not env.get(k)]
    if faltam:
        sys.exit("Falta no .env: " + ", ".join(faltam))
    host = env["MQTT_HOST"].replace("mqtts://", "").replace("ssl://", "").split(":")[0].strip("/")
    porta = int(env.get("MQTT_PORTA") or 8883)
    if porta != 8883:
        print(f"Aviso: MQTT_PORTA={porta}. A ESP32 usa TLS; no EMQX Serverless a porta é 8883.")
        porta = 8883
    caminho_ca, ca = achar_ca(env)
    if not ca:
        sys.exit("Não achei o certificado do EMQX (.crt). Baixe em Overview > CA Certificate "
                 "ou ponha ESP_CA_ARQUIVO=/caminho/arquivo.crt no .env.")

    conteudo = f"""// secrets.h - Grupo G4 (gerado por esp32/gerar_secrets.py; NAO vai para o GitHub)
#pragma once

#define WIFI_SSID      {c_texto(env["WIFI_SSID"])}
#define WIFI_PASSWORD  {c_texto(env["WIFI_SENHA"])}

#define MQTT_HOST      {c_texto(host)}
#define MQTT_PORT      {porta}
#define MQTT_USER      {c_texto(env.get("ESP_MQTT_USUARIO") or "g4-esp32")}
#define MQTT_PASSWORD  {c_texto(env["ESP_MQTT_SENHA"])}
#define MQTT_PREFIXO   {c_texto(env.get("MQTT_PREFIXO") or "g4")}

static const char MQTT_CA_CERT[] = R"PEM(
{ca}
)PEM";
"""
    for saida in SAIDAS:
        with open(saida, "w", encoding="utf-8") as f:
            f.write(conteudo)
        print(f"secrets.h criado: {saida}")
    print(f"  Wi-Fi: {env['WIFI_SSID']} (senha com {len(env['WIFI_SENHA'])} caracteres)")
    print(f"  MQTT:  {host}:{porta} como {env.get('ESP_MQTT_USUARIO') or 'g4-esp32'}")
    print(f"  CA:    {caminho_ca}")


if __name__ == "__main__":
    main()
