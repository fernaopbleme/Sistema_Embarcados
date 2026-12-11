# ESP32 — a ponte entre a FPGA e a nuvem

A ESP32 é um tradutor: de um lado fala por fios com a Basys 3, do outro fala MQTT com o broker EMQX.
Ela não decide nada sobre o alarme: sem Wi-Fi, a FPGA continua protegendo a casa, e a ESP32 guarda os
eventos numa fila até a internet voltar.

| Arquivo | O que faz |
|---|---|
| `ponte_nuvem_g4/ponte_nuvem_g4.ino` | o firmware (Arduino): barramento das zonas, comandos, MQTT com TLS, eventos |
| `ponte_nuvem_g4/secrets.example.h` | modelo do `secrets.h` (Wi-Fi, EMQX, certificado). O `secrets.h` não vai para o Git |
| `ponte_nuvem_g4/platformio.ini` | compilar pelo PlatformIO (o CI usa); o Arduino IDE ignora |
| `gerar_secrets.py` | monta o `secrets.h` a partir do `.env` e do certificado do EMQX, sem copiar senha à mão |
| `gerar_bin_unico.sh` | compila e junta tudo num `.bin`, para gravar pelo navegador em qualquer computador |
| `ferramentas/teste_ultrassom/` | sketch que mede o HC-SR04 sozinho e mostra a distância no Monitor Serial |

## Como o firmware funciona

```mermaid
flowchart LR
    FPGA["Basys 3"] -->|"REQ + DADOS[3:0]"| ISR["interrupção isrReq<br/>lê 4 bits, responde ACK"]
    ISR -->|"fila de nibbles<br/>(FreeRTOS)"| CASA["loop: parte da casa<br/>recebeZona, leFiosCentral,<br/>confirmaZonas"]
    FPGA -->|"armada, disparo, DEG"| CASA
    CASA -->|"estado + fila de eventos"| NET["loop: parte da internet<br/>conectaMqtt, executaPedido,<br/>publicaMudancas"]
    NET <-->|"MQTT/TLS"| EMQX["EMQX"]
    NET -->|"ARM, DISARM"| FPGA
    FPGA -->|"CMD_ACK, CMD_OK"| NET
```

- **Interrupção (microssegundos).** A cada borda do REQ, `isrReq` lê os 4 bits de uma vez no registrador
  de entrada, põe na fila e responde o ACK. Fica fora do `loop()` porque o TLS pode travar o laço por
  centenas de milissegundos, e a FPGA ficaria esperando.
- **Fila de nibbles.** Entrega os nibbles da interrupção para o `loop()` sem perder nenhum e sem conflito
  entre os dois (64 posições).
- **Tradução.** `recebeZona` separa zona, AL e DEG; ignora o que não mudou; decide os eventos.
  Como CONFIRMA e AL_NORMAL chegam iguais (AL = 1, DEG = 0), espera o Tcorr + 1 s para saber se foram
  "2 sensores" ou "só 1".
- **Publicação.** Nada vai à nuvem antes das 4 zonas chegarem. Estados são retidos e republicados a cada
  5 min; eventos levam UUID e a hora do acontecimento, e só saem com o relógio acertado pelo NTP.
- **Comandos.** `comandoFpga` sobe ARM e DISARM no mesmo instante (registrador de saída), espera o
  CMD_ACK por até 100 ms e lê o CMD_OK. A resposta volta ao app com o mesmo `id` do pedido.

Tópicos e JSON: [`docs/topicos_mqtt.md`](../docs/topicos_mqtt.md). Protocolo com a FPGA:
[`docs/protocolo_fpga_esp.md`](../docs/protocolo_fpga_esp.md).

## Gravar

1. **Arduino IDE:** em *Preferências > URLs adicionais*, adicione
   `https://espressif.github.io/arduino-esp32/package_esp32_index.json` e instale a placa
   **esp32 (Espressif)**. Em *Gerenciar bibliotecas*, instale **PubSubClient** (Nick O'Leary) e
   **ArduinoJson** versão 7.
2. **EMQX:** em *Access Control > Authentication*, crie o usuário `g4-esp32`; em *Overview*, baixe o
   **CA Certificate**.
3. **Segredos:** na raiz do repositório, `cp .env.example .env`, preencha Wi-Fi (2,4 GHz) e a senha do
   `g4-esp32`, e rode `python3 esp32/gerar_secrets.py`. Ele escreve `esp32/ponte_nuvem_g4/secrets.h`.
4. Abra `ponte_nuvem_g4/ponte_nuvem_g4.ino`, escolha **ESP32 Dev Module** e a porta, e clique em
   **Carregar**.
5. **Monitor Serial a 115200:** deve aparecer `Wi-Fi conectado`, `MQTT... conectado` e,
   com a Basys ligada, `Barramento ok: as 4 zonas chegaram.`

O GPIO15 (CMD_OK) é pino de boot: se a gravação falhar com "Failed to communicate with the flash chip",
desligue a Basys ou tire esse fio durante o upload.

**Sem Arduino IDE:** `bash esp32/gerar_bin_unico.sh` gera `esp32/g4_esp32_completo.bin`, que grava pelo
navegador em https://espressif.github.io/esptool-js/ (endereço 0x0). O `.bin` tem as senhas dentro: não
mande para ninguém.

## Ligações com a Basys 3

| Sinal | ESP32 | Basys 3 | Sentido |
|---|---|---|---|
| GND comum | GND | JB5 | — |
| REQ | GPIO4 | JC2 | FPGA → ESP |
| DADOS0 a 3 | GPIO18, 19, 21, 22 | JC3, JC4, JC7, JC8 | FPGA → ESP |
| ACK | GPIO23, por 330 Ω | JB7 | ESP → FPGA |
| Central armada | GPIO13 | JC9 | FPGA → ESP |
| Disparo | GPIO14 | JXADC4 | FPGA → ESP |
| DEG geral | GPIO5 | JA9 | FPGA → ESP |
| ARM | GPIO16, por 330 Ω | JB2 | ESP → FPGA |
| DISARM | GPIO17, por 330 Ω | JB3 | ESP → FPGA |
| CMD_ACK | GPIO36 (VP) | JB9 | FPGA → ESP |
| CMD_OK | GPIO15 | JB10 | FPGA → ESP |

O VIN da ESP32 também dá os 5 V do PIR, do HC-SR04, do emissor do laser e do módulo de relé. O JA8 da
Basys (reset da ESP32) **não** vai no EN.

## Diagnóstico pelo Monitor Serial

| Mensagem | O que significa |
|---|---|
| `Barramento ok: as 4 zonas chegaram.` | tudo certo; a partir daqui a ponte publica |
| `Sem REQ da FPGA ha 3 s …` | a varredura parou: bitstream, GND comum, fio JC2 → GPIO4 ou ACK GPIO23 → JB7 |
| `status: … nibbles N` (a cada 30 s) | N tem que subir cerca de 5 por segundo |
| botão **BOOT** | imprime Wi-Fi, MQTT, central e as 4 zonas |
