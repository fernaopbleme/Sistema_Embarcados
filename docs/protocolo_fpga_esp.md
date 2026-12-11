# Protocolo FPGA ↔ ESP32

As duas placas conversam por fios digitais de 3,3 V, sem UART, SPI ou I2C. São dois canais
independentes:

- **FPGA → ESP32:** o estado das zonas, uma por vez, por 4 fios de dados com aperto de mão REQ/ACK;
  mais 3 fios de estado lidos direto (central armada, disparo, DEG geral).
- **ESP32 → FPGA:** comandos, subindo 1 ou 2 linhas (ARM, DISARM); a FPGA responde em CMD_ACK e CMD_OK.

Quem implementa: `fpga/src/mef_central.vhd` (partes 2 e 5) e `esp32/ponte_nuvem_g4/ponte_nuvem_g4.ino`
(`isrReq`, `recebeZona`, `comandoFpga`). Mudou algo aqui? Mude nos dois lados no mesmo pull request e
rode o `fpga/sim/tb_ponte.vhd`.

Por que fios paralelos com aperto de mão? Não depende de baud rate: a FPGA (100 MHz) e a ESP32
(240 MHz, com o Wi-Fi ocupando o processador) têm ritmos muito diferentes, e o aperto de mão espera o
mais lento. É o mesmo tipo de máquina REQ/ACK vista em aula, fácil de ver no osciloscópio.

## 1. Fios

Tudo em 3,3 V, com **GND comum** (JB5). As saídas da ESP32 passam por 330 Ω, que limitam a corrente se
as placas forem ligadas em momentos diferentes.

| Sinal | Sentido | Basys 3 (pino) | ESP32 |
|---|---|---|---|
| REQ | FPGA → ESP | JC2 (M18) | GPIO4 |
| DADOS0 (DEG) | FPGA → ESP | JC3 (N17) | GPIO18 |
| DADOS1 (AL) | FPGA → ESP | JC4 (P18) | GPIO19 |
| DADOS2 (zona, bit 0) | FPGA → ESP | JC7 (L17) | GPIO21 |
| DADOS3 (zona, bit 1) | FPGA → ESP | JC8 (M19) | GPIO22 |
| ACK | ESP → FPGA | JB7 (A15) | GPIO23 + 330 Ω |
| Central armada | FPGA → ESP | JC9 (P17) | GPIO13 |
| Disparo | FPGA → ESP | JXADC4 (N2) | GPIO14 |
| DEG geral (OU das 4 zonas) | FPGA → ESP | JA9 (H2) | GPIO5 |
| ARM | ESP → FPGA | JB2 (A16) | GPIO16 + 330 Ω |
| DISARM | ESP → FPGA | JB3 (B15) | GPIO17 + 330 Ω |
| CMD_ACK | FPGA → ESP | JB9 (C15) | GPIO36 (VP, só entrada) |
| CMD_OK | FPGA → ESP | JB10 (C16) | GPIO15 (pino de boot) |

Dois pinos da FPGA ficam **sem fio**: JA7 (`esp_heartbeat`) e JA8 (`esp_rst_en`). A FPGA baixa o JA8
quando passa 5 s sem pulso no JA7, e a ponte atual não manda esse pulso; ligado no EN, o JA8
reiniciaria a ESP32 a cada 5 s.

## 2. Estado das zonas (FPGA → ESP32)

Cada nibble descreve uma zona inteira:

| Bit | DADOS[3] | DADOS[2] | DADOS[1] | DADOS[0] |
|---|---|---|---|---|
| Significado | zona (bit 1) | zona (bit 0) | AL: zona em alarme | DEG: falha ou degradado |

A zona vai de `00` (zona 1) a `11` (zona 4). Exemplo: `1011` = zona 3, AL = 1, DEG = 1, alarme degradado.

```
DADOS  ===X====== zona n ======X=================X====== zona n+1 ===
REQ    ____/‾‾‾‾‾‾‾‾‾‾‾\______________________________/‾‾‾‾‾‾‾‾‾\____
ACK    _______/‾‾‾‾‾‾‾‾‾‾‾\______________________________/‾‾‾‾‾‾‾‾‾\_
          1   2        3  4    |<------- 200 ms ------->|
```

1. A cada 200 ms, a FPGA põe uma zona nos DADOS e sobe o REQ.
2. A ESP32, na interrupção do REQ (`isrReq`), lê os 4 bits de uma vez no registrador de entrada, põe o
   nibble numa fila do FreeRTOS e sobe o ACK.
3. A FPGA vê o ACK (passado por um sincronizador de 3 flip-flops), desce o REQ e passa para a próxima zona.
4. A ESP32 vê o REQ descer e desce o ACK.

As 4 zonas chegam em menos de 1 s. Regras:

- **Sem ACK, sem avanço.** A FPGA fica esperando na mesma zona. Foi o defeito do fio solto no JB7.
- **Borda perdida.** Se a interrupção perder uma borda, o `loop()` da ESP32 vê REQ alto com ACK baixo por
  mais de 5 ms e responde por conta própria.
- **Nada pela metade.** A ESP32 só publica na nuvem depois de receber as 4 zonas (`Barramento ok` no
  Monitor Serial). Sem REQ por 3 s, avisa no log.
- **CONFIRMA e AL_NORMAL chegam iguais** (AL = 1, DEG = 0). Para separar "2 sensores" de "só 1 sensor",
  a ESP32 espera o Tcorr + 1 s: se o DEG subir nesse tempo, o evento é de alarme degradado.

Os 3 fios de estado (armada, disparo, DEG geral) são lidos direto pela ESP32 a cada volta do `loop()`.
Com eles e com os AL das zonas, a ESP32 monta o estado da central (`calculaCentral`): disparo = 1 é
ALARME; armada com alguma zona em AL é ATRASO; armada sem AL é ARMADO; o resto é DESARMADO.

## 3. Comandos (ESP32 → FPGA)

| Comando (MQTT) | ARM (JB2) | DISARM (JB3) | O que a FPGA faz |
|---|---|---|---|
| ARMAR | 1 | 0 | arma, se nenhuma zona habilitada estiver com DEG; senão recusa |
| DESARMAR | 0 | 1 | desarma de qualquer estado, inclusive do disparo |
| RECONHECER | 0 | 1, com a central já desarmada | apaga a marca de degradado das zonas (como o BTNL) |
| DISPARAR | 1 | 1 | vai direto a DISPARO, sem atraso (pânico por voz e contramedida da IA) |

```
ARM/DISARM ____/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\_________   (as duas sobem no mesmo instante)
CMD_OK     ===============X== 1 ou 0 ======X=====
CMD_ACK    _______________/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\___
               |<- 2-3 ms ->|
```

1. A ESP32 sobe as linhas do comando com uma única escrita no registrador `GPIO_OUT_W1TS`, para as duas
   chegarem juntas.
2. A FPGA vê uma linha subir e espera 2 a 3 ms para elas assentarem (`C_ASSENTA`). Se as duas descerem
   antes, era ruído: o testbench confirma que um pulso de 300 ns é ignorado.
3. A FPGA decide, põe o resultado em CMD_OK (1 = aceito, 0 = recusado) e sobe o CMD_ACK.
4. A ESP32 lê o CMD_OK e desce as linhas. Sem CMD_ACK em 100 ms, responde "a FPGA não respondeu".
5. A FPGA vê as linhas em 0 e desce o CMD_ACK.

No ciclo em que é decidido, o comando remoto tem prioridade sobre os botões da placa.

Alguns pedidos a ESP32 responde sozinha, sem mexer nos fios:

| Pedido | Resposta da ESP32 |
|---|---|
| ARMAR com a central já armada | recusa ("a central já está armada"), para não tirar a central do ATRASO ou do DISPARO |
| RECONHECER com a central armada | recusa ("desarme a central antes de reconhecer") |
| ISOLAR ou REATIVAR zona | recusa: nesta FPGA, a zona liga e desliga pela chave SW0 a SW3 |

A resposta volta ao app em `g4/cmd/resposta`, com o mesmo `id` do pedido e o motivo da recusa
(`docs/topicos_mqtt.md`).

**Segurança.** A FPGA aceita qualquer pulso nessas linhas. A proteção fica antes: a ESP32 só aceita o
tópico `g4/cmd` do broker, com TLS e login, e só o backend publica nele, depois de o app pedir com usuário
logado.

## 4. Testar

- **Simulação:** `fpga/sim/tb_ponte.vhd` faz o papel da ESP32 (responde ACK, manda comandos) em 7
  cenários. Comandos em [`fpga/README.md`](../fpga/README.md#simulação).
- **Na placa:** com `LOG_BARRAMENTO = true` no firmware, o Monitor Serial imprime cada nibble recebido.
  O botão BOOT da ESP32 imprime o painel com as 4 zonas.
