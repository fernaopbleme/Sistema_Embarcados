# Roteiro de bancada: integração FPGA + ESP32 — G4

> **Atenção:** este roteiro é da FPGA `fpga/src` (central_g4_top) com o firmware `esp32/alarme_g4`. A placa
> está com o **project_G4** (block design do Léo e do Rafael). Para ele, use a ponte
> `esp32/ponte_nuvem_g4` e a `mef_central` v2 de `fpga/project_G4` (veja o README dessa pasta).

Tudo o que dá para fazer em casa vem primeiro. Na faculdade sobra sintetizar, gravar, ligar os fios e
testar na ordem abaixo. Em cada passo: o que fazer, o que deve acontecer e o que conferir se não acontecer.

## 0. Em casa (Mac)

1. **Usuário da ESP no EMQX:** Access Control > Authentication > **+ Add**: usuário `g4-esp32` e uma senha.
2. **Certificado:** Overview > **CA Certificate** > download (vai para Downloads, um `.crt`).
3. **No `.env`** (pasta `projeto_G4`), acrescente:
   ```
   WIFI_SSID=nome do roteador do celular
   WIFI_SENHA=senha do roteador
   ESP_MQTT_SENHA=senha do g4-esp32
   ```
   Use o **roteador do celular**: a rede da faculdade costuma pedir usuário e senha (WPA2-Enterprise), e o
   firmware só entra em rede com senha simples. No iPhone, ligue "Maximizar compatibilidade" (2,4 GHz).
4. **Código novo e secrets.h:**
   ```bash
   cd ~/Downloads/EMBARCADOS
   curl -L -o g4.zip https://github.com/fernaopbleme/Sistema_Embarcados/archive/refs/heads/main.zip
   unzip -q -o g4.zip && cp projeto_G4/.env Sistema_Embarcados-main/projeto_G4/.env
   cd Sistema_Embarcados-main/projeto_G4
   python3 -m venv .venv && source .venv/bin/activate && pip install -q platformio esptool
   python3 esp32/gerar_secrets.py
   ```
5. **Compilar e gerar o arquivo único** (para gravar de qualquer computador pelo navegador):
   ```bash
   bash esp32/gerar_bin_unico.sh
   ```
   Sai `esp32/g4_esp32_completo.bin`. **Ele tem as senhas dentro:** leve num pendrive ou no seu Drive,
   nunca no GitHub nem no grupo.
6. **Se a ESP32 estiver com você**, grave e teste já em casa, sem FPGA:
   ```bash
   cd esp32 && pio run -t upload && pio device monitor -b 115200
   ```
   Deve aparecer `Alarme G4 - ESP32 iniciada` e depois `MQTT... conectado`. No app, a faixa "Central sem
   conexão" some. (Sem o FPGA, os estados ficam zerados; é normal.) Feche o simulador antes.

## 1. O que levar

- Basys 3 + cabo micro-USB · ESP32 + cabo USB (de dados, não só de carga)
- Jumpers **macho-fêmea** (16 ou mais) · 8 resistores de 330 Ω · protoboard
- Celular com o roteador ligado · pendrive com o `g4_esp32_completo.bin` · o Mac, se der

## 2. FPGA (computador da faculdade)

1. Baixe o código: https://github.com/fernaopbleme/Sistema_Embarcados/archive/refs/heads/main.zip
   e extraia em **`C:\g4`** (caminho curto, sem espaço nem acento: o Vivado se perde com eles).
2. Vivado > **Tools > Run Tcl Script…** > `C:\g4\Sistema_Embarcados-main\projeto_G4\fpga\vivado\criar_projeto.tcl`.
3. **Generate Bitstream** (ele roda síntese e implementação antes; 5 a 15 min).
   Se der erro, copie a 1ª mensagem vermelha da aba Messages.
4. **Open Hardware Manager > Open Target > Auto Connect > Program Device.**

**Teste só o FPGA (sem a ESP e sem sensores):**

| Faça | Deve acontecer |
|---|---|
| Tudo desligado (SW = 0) | LD8–LD11 acesos (zona desligada conta como pronta) |
| SW15..13 = 000 (atraso 0) e SW0 de 0 para 1 | LD12 (armada) acende |
| SW0 = 0 | LD12 apaga |
| ~13 s depois de gravar, sem ESP | LD14 (modo degradado) acende: o FPGA não recebe o heartbeat. Normal sem ESP |
| (só se os sensores de uma zona estiverem ligados) SWn = 1, espere o LD da zona "pronta" (zona 1: 30 s de aquecimento do PIR), arme e acione os 2 sensores | LD da zona (LD0–3), LD13 e buzzer |

Zona ligada (SWn = 1) **sem os sensores conectados** fica em falha (cabo aberto) e não deixa armar. Para
os testes com a ESP, mantenha SW1–SW4 = 0, a não ser no passo 3.

Chaves: SW0 armar · SW1–4 zonas · SW5 teste · SW6/7 forçar sensor A/B · SW9..8 zona alvo · SW10 falha ·
SW12..11 tempo de correlação · SW15..13 atraso (0, 10, 20, 30, 45, 60, 90, 120 s).
LEDs: LD0–3 alarme por zona · LD4–7 degradado · LD8–11 pronta · LD12 armada · LD13 alarme · LD14 modo
degradado · LD15 estrobo.

## 3. Gravar a ESP32 (se não gravou em casa)

- **Com o Mac:** `cd esp32 && pio run -t upload`.
- **Sem o Mac:** no Chrome ou Edge, abra https://espressif.github.io/esptool-js/ > **Connect** (escolha a
  porta da ESP) > em *Flash Address* deixe **0x0** e escolha o `g4_esp32_completo.bin` > **Program**.
  Depois, **Disconnect**, aperte o botão EN da placa e, na aba *Console*, veja `MQTT... conectado`.
  Se o Windows não mostrar a porta, falta o driver USB (CP210x ou CH340, conforme o chip da placa).

**Grave com o fio do EN desligado.** O FPGA pode reiniciar a ESP pelo EN e atrapalhar a gravação.

## 4. Fios (com tudo desligado da USB)

Primeiro o **GND** (qualquer pino GND do Pmod do Basys ↔ GND da ESP). Os resistores de 330 Ω vão em série
nos fios que **saem da ESP** (protegem se algum pino ficar trocado).

| Sinal | Sentido | Basys 3 (pino do Pmod) | ESP32 | 330 Ω |
|---|---|---|---|---|
| DADOS0 | FPGA → ESP | JC1 (K17) | GPIO 34 | |
| DADOS1 | FPGA → ESP | JC2 (M18) | GPIO 35 | |
| DADOS2 | FPGA → ESP | JC3 (N17) | GPIO 36 (VP) | |
| DADOS3 | FPGA → ESP | JC4 (P18) | GPIO 39 (VN) | |
| REQ | FPGA → ESP | JC7 (L17) | GPIO 32 | |
| MODO_DEG | FPGA → ESP | JC8 (M19) | GPIO 27 | |
| CMD_ACK | FPGA → ESP | JC9 (P17) | GPIO 25 | |
| CMD_OK | FPGA → ESP | JC10 (R18) | GPIO 26 | |
| ACK | ESP → FPGA | JXADC1 (J3) | GPIO 23 | sim |
| ARM_REQ | ESP → FPGA | JXADC2 (L3) | GPIO 22 | sim |
| DISARM_REQ | ESP → FPGA | JXADC3 (M2) | GPIO 21 | sim |
| HEARTBEAT | ESP → FPGA | JXADC4 (N2) | GPIO 18 | sim |
| ESP_RESET | FPGA → ESP | JXADC7 (K3) | **EN** | |
| INICIO | FPGA → ESP | JXADC8 (M3) | GPIO 33 | |
| RECONHECE_REQ | ESP → FPGA | JXADC9 (M1) | GPIO 19 | sim |
| EXT_REQ | ESP → FPGA | JXADC10 (N1) | GPIO 4 | sim |

Pinos do Pmod (olhando de frente para o conector): fileira de cima 1–4, depois GND e 3V3; fileira de baixo
7–10, depois GND e 3V3. **Nunca ligue o 3V3 do Pmod no 3V3 da ESP**: cada placa se alimenta pela sua USB.

## 5. Integração, na ordem

| # | Faça | Deve acontecer | Se não acontecer |
|---|---|---|---|
| 1 | Ligue o Basys (bitstream gravado) e depois a ESP. Abra o monitor serial (115200) | `MQTT... conectado`; LD14 apaga em alguns segundos | LD14 aceso: fio do HEARTBEAT (GPIO 18 → N2). `falhou (estado -2)`: Wi-Fi ou porta 8883 bloqueada |
| 2 | Abra o app | estado "Desarmada", 4 zonas, sem a faixa de "sem conexão" | Nada muda: confira os 4 fios de DADOS e o REQ/ACK |
| 3 | SW1 = 1 por alguns segundos, depois SW1 = 0 | a zona 1 muda no app (sem sensor: falha de cabo) e volta | Zona errada: DADOS trocados entre si |
| 4 | **Armar pelo app** | "aceito", LD12 acende | "o FPGA não respondeu": CMD_ACK (P17 → GPIO 25) ou ARM_REQ |
| 5 | Desarmar pelo app | "aceito", LD12 apaga | DISARM_REQ (GPIO 21 → M2) |
| 6 | Isolar a zona 1 pelo app (menu ⋯) | zona 1 "Isolada" no app | EXT_REQ (GPIO 4 → N1) ou RECONHECE_REQ |
| 7 | (com sensores de uma zona ligados) SWn = 1, arme com SW15..13 = 001 (10 s) e acione os sensores | app mostra "Atraso de entrada" e, em 10 s, ALARME; aviso no celular com o risco da IA | — |
| 8 | Voz: "foi alarme falso" | desarma | — |
| 9 | Voz: "socorro" com a central desarmada | ALARME na hora (pânico) | — |
| 10 | Tire o fio do HEARTBEAT por 5 s | LD14 acende (modo degradado) e a ESP reinicia pelo EN | — |

**Feche o simulador** (`central_falsa.py`) quando a ESP de verdade estiver ligada: os dois publicam nos
mesmos tópicos e o app fica pulando entre eles.

Anote o que funcionou e o que não funcionou (com foto dos LEDs e o texto do monitor serial): é o material
para corrigir depois e para o relatório.
