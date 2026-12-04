// secrets.example.h - Grupo G4
// Copie para secrets.h (mesma pasta) e preencha. O secrets.h NUNCA vai para o GitHub (.gitignore).
#pragma once

// Wi-Fi (2,4 GHz: a ESP32 nao conecta em rede so de 5 GHz)
#define WIFI_SSID      "nome_da_rede"
#define WIFI_PASSWORD  "senha_da_rede"

// EMQX Cloud (Overview do deployment). Crie o usuario g4-esp32 em Access Control > Authentication.
#define MQTT_HOST      "xxxxxxxx.ala.us-east-1.emqxsl.com"
#define MQTT_PORT      8883
#define MQTT_USER      "g4-esp32"
#define MQTT_PASSWORD  "senha_do_g4-esp32"
#define MQTT_PREFIXO   "g4"

// Certificado da autoridade (CA) do EMQX: no console do deployment, Overview > CA Certificate
// (download). Abra o arquivo .crt num editor e cole o conteudo inteiro entre as linhas abaixo.
static const char MQTT_CA_CERT[] = R"PEM(
-----BEGIN CERTIFICATE-----
cole aqui
-----END CERTIFICATE-----
)PEM";
