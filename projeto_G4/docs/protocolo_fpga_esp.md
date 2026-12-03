# Protocolo FPGA ↔ ESP32 — G4

Os dois lados usam estes números: o VHDL (`interface_esp`, `supervisor_esp`) e o firmware (`esp32/alarme_g4/protocolo.h`).
Mudou algo aqui? Mude nos dois lugares no mesmo commit.

## 1. Ideia geral

> Orientação do professor: "Dá para comunicar de forma simples entre pinos do FPGA e GPIOs da ESP."
> É exatamente o que este protocolo faz: fios diretos entre o Pmod e os GPIOs, sem UART, SPI ou I2C.

- **FPGA → ESP32: mensagens de estado.** Cada mensagem tem 8 bits, enviados em 2 nibbles (4 bits) pelo
  barramento `DADOS[3:0]`, com handshake `REQ`/`ACK`. O primeiro nibble é o **endereço** (o que é) e o
  segundo é o **valor**.
- **ESP32 → FPGA: comandos.** 4 linhas (`ARM_REQ`, `DISARM_REQ`, `RECONHECE_REQ`, `EXT_REQ`) formam um
  código de 4 bits, com resposta em `CMD_ACK`/`CMD_OK`. Os 3 comandos originais continuam sendo "uma linha
  só"; os novos (isolar/reativar zona e disparar, usados pela voz e pela IA) combinam linhas.
- **Vigilância.** A ESP inverte `HEARTBEAT` a cada 250 ms. Se o FPGA ficar 3 s sem ver mudança, ele assume
  que a ESP travou, liga `MODO_DEGRADADO` e reinicia a ESP por `ESP_RESET`. **A central continua funcionando
  sem a ESP** (alarme local, display e chaves).

Por que paralelo com handshake e não UART? É o mesmo tipo de MEF com `REQ`/`ACK` visto em aula, fácil de ver
no Surfer e no osciloscópio. Também não depende de baud rate: o clk do FPGA (125 kHz) e a ESP (240 MHz) têm
velocidades muito diferentes, e o handshake espera o mais lento.

## 2. Ligações

Tudo em 3,3 V (Basys 3 e ESP32 têm o mesmo nível). **GND comum obrigatório** (pino 5 ou 11 do Pmod).
Coloque um resistor de 330 Ω em série em cada fio: ele protege os dois lados se alguém configurar um pino errado.

| Sinal | Sentido | Pmod | Pino FPGA | GPIO ESP32 | Observação |
|---|---|---|---|---|---|
| DADOS0 | FPGA → ESP | JC1 | K17 | 34 | só entrada na ESP (ok) |
| DADOS1 | FPGA → ESP | JC2 | M18 | 35 | só entrada |
| DADOS2 | FPGA → ESP | JC3 | N17 | 36 (VP) | só entrada |
| DADOS3 | FPGA → ESP | JC4 | P18 | 39 (VN) | só entrada |
| REQ | FPGA → ESP | JC7 | L17 | 32 | |
| MODO_DEGRADADO | FPGA → ESP | JC8 | M19 | 27 | |
| CMD_ACK | FPGA → ESP | JC9 | P17 | 25 | |
| CMD_OK | FPGA → ESP | JC10 | R18 | 26 | |
| ACK | ESP → FPGA | JXADC1 | J3 | 23 | |
| ARM_REQ | ESP → FPGA | JXADC2 | L3 | 22 | |
| DISARM_REQ | ESP → FPGA | JXADC3 | M2 | 21 | |
| HEARTBEAT | ESP → FPGA | JXADC4 | N2 | 18 | |
| ESP_RESET | FPGA → ESP | JXADC7 | K3 | EN | FPGA só puxa para 0 (senão 'Z') |
| INICIO | FPGA → ESP | JXADC8 | M3 | 33 | **novo**: marca o 1º nibble |
| RECONHECE_REQ | ESP → FPGA | JXADC9 | M1 | 19 | **novo**: reconhecer zona degradada pelo app |
| EXT_REQ | ESP → FPGA | JXADC10 | N1 | 4 | **novo**: 4º bit do código de comando (voz e IA) |

Mudanças em relação ao plano anterior: `INICIO`, `RECONHECE_REQ` e `EXT_REQ` ocuparam as 3 reservas do JXADC.

GPIOs evitados na ESP32: 0, 2, 5, 12 e 15 (pinos de boot), 6 a 11 (memória flash) e 1/3 (USB serial).

## 3. Mensagens FPGA → ESP32

### 3.1 Tabela de endereços

| Endereço | Nome | Valor (4 bits) |
|---|---|---|
| 0x0 | CENTRAL | 0 DESARMADO, 1 TEMPO_SAIDA, 2 ARMADO, 3 ATRASO, 4 ALARME |
| 0x1–0x4 | ZONA_1..4 | bit3 = F (falha); bits 2..0 = estado da `mef_zona` (tabela 3.2) |
| 0x5–0x8 | SENSORES_1..4 | bit0 = s1, bit1 = s2, bit2 = presença ok, bit3 = pronta |
| 0x9 | ATRASO | índice do atraso nas chaves SW15..SW13 (0 a 7 → 0, 10, 20, 30, 45, 60, 90, 120 s) |
| 0xA | WATCHDOG | quantas vezes o FPGA reiniciou a ESP (0 a 15, para em 15) |
| 0xB–0xE | reservado | — |
| 0xF | VARREDURA | fim de uma varredura completa; valor = contador 0–15 |

Como a `unidade_controle` vira o valor CENTRAL (`eao` de 4 bits → 0 a 4):
`0000`→0 · `0001`,`0010`,`0011`→1 · `0100`→2 · `0101`,`0110`,`0111`→3 · `1000`→4.

### 3.2 Estado da zona (bits 2..0 = `eao` da mef_zona)

| Código | Estado | Display |
|---|---|---|
| 0 | ISOLADA | — |
| 1 | MONITORA | — |
| 2 | VIGIA | — |
| 3 | CONFIRMA | A |
| 4 | AL_NORMAL | A |
| 5 | AL_DEG | d |

Exemplo: zona 3 em AL_NORMAL, sem falha = endereço `0x3`, valor `0x4`.
A ESP publica: "Zona 3 violada".

### 3.3 Quando o FPGA envia

1. **Mudança:** o `interface_esp` guarda o último valor enviado de cada endereço. Quando um valor muda, a
   mensagem entra na fila. A ordem de prioridade é CENTRAL, ZONA_1..4, SENSORES, ATRASO, WATCHDOG.
2. **Varredura a cada 1 s:** o FPGA manda todos os endereços de 0x0 a 0xA e fecha com VARREDURA (0xF).
   Assim a ESP sabe tudo de novo depois de um reset, sem ter que pedir.

### 3.4 Handshake de um nibble (4 fases)

```
           ┌─ nibble 1 (endereço) ─┐ ┌── nibble 2 (valor) ──┐
DADOS  ====X======== end ==========X========= val ==========X===
INICIO ____/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\________________________
REQ    ______/‾‾‾‾‾‾‾‾\_______________/‾‾‾‾‾‾‾‾\______________
ACK    __________/‾‾‾‾‾‾‾‾\_______________/‾‾‾‾‾‾‾‾\__________
             1   2    3   4           1   2    3   4
```

1. O FPGA coloca o nibble em `DADOS` (e `INICIO=1` só no endereço), espera 1 ciclo e sobe `REQ`.
2. A ESP vê `REQ=1`, lê `DADOS` e `INICIO` e sobe `ACK`.
3. O FPGA vê `ACK=1` e desce `REQ`.
4. A ESP vê `REQ=0` e desce `ACK`. Pronto para o próximo nibble.

Regras de segurança:
- A ESP só aceita um valor se o nibble anterior veio com `INICIO=1`. Um valor solto é descartado (isso
  acontece se a ESP reiniciar no meio de uma mensagem).
- **Timeout no FPGA:** se `ACK` não chegar em 2 ms, o FPGA desce `REQ` e reenvia a mensagem inteira
  desde o endereço.
- **Timeout na ESP:** se `REQ` não descer em 2 ms depois do `ACK`, a ESP desce `ACK` assim mesmo.

## 4. Comandos ESP32 → FPGA

As 4 linhas de comando formam um código `{EXT, RECONHECE, DISARM, ARM}`:

```
linhas   ____/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\__________   (as do código sobem juntas)
CMD_OK   ===========X== 1/0 ==========X===
CMD_ACK  _____________/‾‾‾‾‾‾‾‾‾‾‾‾‾\______
              |<-2 ms->|
```

1. A ESP sobe **juntas** as linhas do código (um único `REG_WRITE` no `GPIO_OUT_W1TS`) e as mantém em 1.
2. O FPGA vê a primeira linha subir, espera **2 ms** para todas assentarem e lê o código.
3. O FPGA executa, coloca o resultado em `CMD_OK` (1 = aceito, 0 = recusado) e sobe `CMD_ACK`.
4. A ESP lê `CMD_OK` e desce todas as linhas.
5. O FPGA vê as 4 linhas em 0 e desce `CMD_ACK`.

| Código | Comando | Aceito quando | Recusado quando |
|---|---|---|---|
| `0001` | ARMAR | central DESARMADA e as 4 zonas prontas | alguma zona não pronta (a ESP vê qual pelo bit "pronta" de SENSORES_n) |
| `0010` | DESARMAR | sempre (cancela atraso e alarme) | — |
| `0100` | RECONHECER | central DESARMADA | central armada |
| `0111` | DISPARAR | sempre (desarmada, também arma: é o pânico por voz) | — |
| `10zz` | REATIVAR zona zz+1 | sempre | — |
| `11zz` | ISOLAR zona zz+1 | sempre | — |
| outros | — | — | sempre (código inválido) |

- **ISOLAR/REATIVAR**: o FPGA guarda uma máscara de 4 bits. A zona vigia só com a chave SW1–SW4 ligada **e**
  sem isolamento pelo app (`en_z = SW and not iso`). Uma zona isolada aparece como `ISOLADA` no endereço da
  zona e conta como pronta (não impede armar).
- **DISPARAR**: leva a `unidade_controle` direto ao estado de disparo (`1000`) de qualquer estado, sem tempo
  de saída nem atraso. Fica valendo até o desarme. É o "pânico" falado (morador em casa, central desarmada) e a
  contramedida da IA de risco (`docs/ia.md`), que só o envia com a central armada.

O arme tem duas origens que convivem: a chave SW0 e o app. No `interface_esp`, `seg` vira um registrador.
A **borda** de subida da SW0 ou um ARM_REQ aceito armam; a borda de descida da SW0 ou um DISARM_REQ desarmam.
O comando que chegou por último vale.

Segurança: o FPGA confia em qualquer pulso nessas linhas. A proteção fica na ESP, que só aceita comandos
do tópico MQTT do grupo, com TLS e login, e no app, que exige login para armar e desarmar. Credenciais ficam
em `esp32/secrets.h`, que não vai para o GitHub.

## 5. Vigilância (supervisor_esp)

| Item | Valor |
|---|---|
| ESP inverte HEARTBEAT | a cada 250 ms |
| FPGA declara ESP travada | 3 s sem nenhuma borda |
| Pulso de reset (`ESP_RESET=0`) | 100 ms |
| Espera após reset (boot da ESP) | 10 s, sem novo reset |
| `MODO_DEGRADADO` | 1 desde a falha até a primeira varredura completa após a volta |

Ao voltar, a ESP lê o endereço WATCHDOG e publica na nuvem quantas vezes foi reiniciada.

## 6. Como testar sem hardware

- **ESP32:** no Wokwi, ligue botões e chaves nos GPIOs da tabela 2 e mova os sinais à mão, imitando o FPGA.
- **FPGA:** o testbench do `interface_esp` faz o papel da ESP. Ele responde `ACK` com atraso variável e
  confere se cada mensagem chegou certa.
