# Firmware da ESP32 — responsável: Fernão

> **Na placa:** a Basys roda o project_G4, então a ESP32 grava a **ponte** `ponte_nuvem_g4/` (mesmos
> tópicos e JSON, outro protocolo com a FPGA). O `secrets.h` é o mesmo: o `gerar_secrets.py` escreve nas
> duas pastas. Na ponte, `FPGA_V2 = true` exige a `mef_central` v2 (`fpga/project_G4/src`). O `alarme_g4/`
> abaixo é da FPGA `fpga/src`.

A ESP32 é a ponte entre o FPGA e a nuvem. Ela recebe pelos fios o estado da central e das zonas e publica no
MQTT. No caminho contrário, recebe os comandos do app e repassa ao FPGA. **Quem decide o alarme é sempre o
FPGA:** sem Wi-Fi, a casa continua protegida.

| Arquivo (`alarme_g4/`) | O que faz |
|---|---|
| `alarme_g4.ino` | Wi-Fi, MQTT com TLS, relógio (NTP), publicações e comandos |
| `link_fpga.h/.cpp` | pinos do protocolo: recebe os nibbles por interrupção no REQ (responde o ACK na hora), envia comandos e mantém o heartbeat |
| `estado_central.h/.cpp` | guarda o último valor de cada endereço e decide os eventos (ARMADO, ZONA_VIOLADA, ALARME, FALHA, SENSOR...). Não depende do Arduino |
| `protocolo.h` | números do protocolo (pinos, endereços, códigos), iguais aos do VHDL |
| `secrets.example.h` | modelo do `secrets.h` (Wi-Fi, EMQX, certificado). O `secrets.h` não vai para o GitHub |

Documentos: protocolo com o FPGA em `docs/protocolo_fpga_esp.md`, tópicos MQTT em `docs/topicos_mqtt.md`.

## O que ela publica

| Quando | Tópico |
|---|---|
| ao conectar e a cada mudança (e a cada 5 min, para garantir) | `g4/central/estado`, `g4/zona/1..4/estado` (retidos) |
| armou, desarmou, zona violada, alarme, falha, zona isolada, sensor disparado com a central desarmada, ESP reiniciada | `g4/evento` |
| resposta de cada comando | `g4/cmd/resposta` |
| online / offline (testamento do MQTT) | `g4/esp/status` |

"Zona violada" sai **uma vez por invasão**, quando a MEF conclui: AL_NORMAL ("2 sensores") ou AL_DEG ("só 1
sensor"). Eventos de sensor com a central desarmada vão para o histórico (dados para a IA), no máximo 1 a
cada 10 s por zona.

## Gravar na ESP32 (Arduino IDE)

1. **Placa:** em *Preferências > URLs adicionais*, adicione
   `https://espressif.github.io/arduino-esp32/package_esp32_index.json`. Depois, em *Gerenciador de placas*,
   instale **esp32 (Espressif)**.
2. **Bibliotecas:** em *Gerenciar bibliotecas*, instale **PubSubClient** (Nick O'Leary) e **ArduinoJson**
   versão 7 (Benoit Blanchon).
3. **EMQX:** em *Access Control > Authentication*, crie o usuário `g4-esp32`. Em *Overview*, baixe o
   **CA Certificate**.
4. **Segredos:** copie `alarme_g4/secrets.example.h` para `alarme_g4/secrets.h` e preencha o Wi-Fi (2,4 GHz),
   o endereço do EMQX, o usuário `g4-esp32` com a senha e o conteúdo do certificado.
5. Abra `alarme_g4/alarme_g4.ino`, escolha a placa **ESP32 Dev Module** e a porta, e clique em **Carregar**.
6. **Monitor serial a 115200:** deve aparecer `MQTT... conectado` e, com o FPGA ligado, os eventos.

Quem preferir VS Code: o `platformio.ini` desta pasta faz o mesmo com o PlatformIO.

## Ligações

A tabela completa de pinos está em `docs/protocolo_fpga_esp.md`, seção 2, e o passo a passo de bancada em `docs/roteiro_bancada.md`. Resumo: GND comum, resistor de
330 Ω em série em cada fio, e o EN da ESP ligado ao pino JXADC7 do Basys (o FPGA só puxa para 0 para
reiniciar a ESP).

## Testes sem a placa

- **Lógica de eventos, no computador:**
  `cd esp32/teste && g++ -std=c++17 -I../alarme_g4 teste_estado.cpp ../alarme_g4/estado_central.cpp -o t && ./t`
  (21 casos).
- **Nuvem e app sem a ESP:** `backend/simulador/central_falsa.py` publica nos mesmos tópicos.
