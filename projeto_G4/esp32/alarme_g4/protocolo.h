// protocolo.h — G4: constantes do protocolo FPGA <-> ESP32
// Fonte da verdade: docs/protocolo_fpga_esp.md (mudou lá, muda aqui no mesmo commit)
#pragma once

// ---------- Pinos (GPIO da ESP32) ----------
// FPGA -> ESP (entradas)
#define PIN_DADOS0          34
#define PIN_DADOS1          35
#define PIN_DADOS2          36   // VP
#define PIN_DADOS3          39   // VN
#define PIN_REQ             32
#define PIN_INICIO          33
#define PIN_CMD_ACK         25
#define PIN_CMD_OK          26
#define PIN_MODO_DEGRADADO  27
// ESP -> FPGA (saidas)
#define PIN_ACK             23
#define PIN_ARM_REQ         22
#define PIN_DISARM_REQ      21
#define PIN_RECONHECE_REQ   19
#define PIN_EXT_REQ          4   // 4o bit do codigo de comando (FPGA: JXADC10 / N1)
#define PIN_HEARTBEAT       18
// ESP_RESET do FPGA vai direto no pino EN (nao e GPIO)

// ---------- Enderecos (1o nibble) ----------
#define END_CENTRAL     0x0
#define END_ZONA_1      0x1   // ZONA_n = END_ZONA_1 + (n-1), n = 1..4
#define END_SENSORES_1  0x5   // SENSORES_n = END_SENSORES_1 + (n-1)
#define END_ATRASO      0x9
#define END_WATCHDOG    0xA
#define END_VARREDURA   0xF

// ---------- Valores de CENTRAL ----------
#define CENTRAL_DESARMADO    0
#define CENTRAL_TEMPO_SAIDA  1
#define CENTRAL_ARMADO       2
#define CENTRAL_ATRASO       3
#define CENTRAL_ALARME       4

// ---------- Valores de ZONA (bits 2..0) ----------
#define ZONA_ISOLADA    0
#define ZONA_MONITORA   1
#define ZONA_VIGIA      2
#define ZONA_CONFIRMA   3
#define ZONA_AL_NORMAL  4
#define ZONA_AL_DEG     5
#define ZONA_BIT_FALHA  0x8   // bit3

// ---------- Bits de SENSORES ----------
#define SENS_S1        0x1
#define SENS_S2        0x2
#define SENS_PRESENCA  0x4
#define SENS_PRONTA    0x8

// ---------- Codigos de comando ESP -> FPGA ----------
// 4 linhas {EXT, RECONHECE, DISARM, ARM} sobem juntas; o FPGA le o codigo 2 ms depois.
#define COD_ARMAR        0x1
#define COD_DESARMAR     0x2
#define COD_RECONHECER   0x4
#define COD_DISPARAR     0x7   // alarme ja, sem esperar o atraso (so com a central armada)
#define COD_REATIVAR(z)  (0x8 | ((z) - 1))   // z = 1..4
#define COD_ISOLAR(z)    (0xC | ((z) - 1))

// ---------- Tempos ----------
// valor de END_ATRASO (0..7) -> segundos
static const int ATRASO_SEGUNDOS[8] = {0, 10, 20, 30, 45, 60, 90, 120};
#define HEARTBEAT_MEIO_MS     250   // inverte o pino a cada 250 ms
#define TIMEOUT_HANDSHAKE_US  2000
#define TIMEOUT_COMANDO_MS    100
