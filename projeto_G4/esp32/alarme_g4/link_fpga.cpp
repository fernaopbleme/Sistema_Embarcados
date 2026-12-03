// link_fpga.cpp - Grupo G4 (veja link_fpga.h)
#include <Arduino.h>
#include "soc/soc.h"
#include "soc/gpio_reg.h"
#include "link_fpga.h"
#include "protocolo.h"

namespace link_fpga {

static QueueHandle_t fila;                       // nibbles recebidos (bit 4 = INICIO)
static volatile uint32_t ultimo_loop = 0;
static int ender_pendente = -1;

// GPIOs 32 a 39 ficam no registrador GPIO_IN1 (bit = pino - 32)
static inline uint32_t bit_in1(int pino) { return 1UL << (pino - 32); }

// Interrupcao em qualquer borda do REQ. Le os pinos direto do registrador (rapido e
// seguro dentro da interrupcao) e responde o ACK sem esperar o loop().
static void IRAM_ATTR isr_req() {
    uint32_t in1 = REG_READ(GPIO_IN1_REG);
    if (in1 & bit_in1(PIN_REQ)) {                // REQ subiu: dado valido
        uint8_t d = 0;
        if (in1 & bit_in1(PIN_DADOS0)) d |= 1;
        if (in1 & bit_in1(PIN_DADOS1)) d |= 2;
        if (in1 & bit_in1(PIN_DADOS2)) d |= 4;
        if (in1 & bit_in1(PIN_DADOS3)) d |= 8;
        if (in1 & bit_in1(PIN_INICIO)) d |= 0x10;
        BaseType_t acordou = pdFALSE;
        xQueueSendFromISR(fila, &d, &acordou);
        REG_WRITE(GPIO_OUT_W1TS_REG, 1UL << PIN_ACK);   // ACK = 1
        if (acordou) portYIELD_FROM_ISR();
    } else {                                     // REQ desceu: solta o ACK
        REG_WRITE(GPIO_OUT_W1TC_REG, 1UL << PIN_ACK);   // ACK = 0
    }
}

static void tarefa_heartbeat(void*) {
    bool nivel = false;
    for (;;) {
        if (millis() - ultimo_loop < 20000) {   // loop() vivo: mostra sinal de vida ao FPGA
            nivel = !nivel;
            digitalWrite(PIN_HEARTBEAT, nivel);
        }
        vTaskDelay(pdMS_TO_TICKS(HEARTBEAT_MEIO_MS));
    }
}

void inicia() {
    const int entradas[] = {PIN_DADOS0, PIN_DADOS1, PIN_DADOS2, PIN_DADOS3, PIN_REQ, PIN_INICIO,
                            PIN_CMD_ACK, PIN_CMD_OK, PIN_MODO_DEGRADADO};
    for (int p : entradas) pinMode(p, INPUT);   // o FPGA sempre comanda esses pinos
    const int saidas[] = {PIN_ACK, PIN_ARM_REQ, PIN_DISARM_REQ, PIN_RECONHECE_REQ, PIN_EXT_REQ, PIN_HEARTBEAT};
    for (int p : saidas) { pinMode(p, OUTPUT); digitalWrite(p, LOW); }

    fila = xQueueCreate(64, sizeof(uint8_t));
    ultimo_loop = millis();
    attachInterrupt(digitalPinToInterrupt(PIN_REQ), isr_req, CHANGE);
    xTaskCreatePinnedToCore(tarefa_heartbeat, "heartbeat", 2048, nullptr, 1, nullptr, 1);
}

bool pega_mensagem(uint8_t& ender, uint8_t& valor) {
    uint8_t d;
    while (xQueueReceive(fila, &d, 0) == pdTRUE) {
        if (d & 0x10) {                          // 1o nibble: endereco
            ender_pendente = d & 0x0F;
        } else if (ender_pendente >= 0) {        // 2o nibble: valor
            ender = ender_pendente;
            valor = d & 0x0F;
            ender_pendente = -1;
            return true;
        }                                        // valor sem endereco: descarta
    }
    return false;
}

static bool espera(int pino, int nivel, uint32_t ms) {
    uint32_t t0 = millis();
    while (digitalRead(pino) != nivel) {
        if (millis() - t0 > ms) return false;
        delay(1);
    }
    return true;
}

// mascara das linhas de comando para um codigo {EXT, RECONHECE, DISARM, ARM}
static uint32_t mascara(uint8_t codigo) {
    uint32_t m = 0;
    if (codigo & 0x1) m |= 1UL << PIN_ARM_REQ;
    if (codigo & 0x2) m |= 1UL << PIN_DISARM_REQ;
    if (codigo & 0x4) m |= 1UL << PIN_RECONHECE_REQ;
    if (codigo & 0x8) m |= 1UL << PIN_EXT_REQ;
    return m;
}

int comando(uint8_t codigo) {
    espera(PIN_CMD_ACK, LOW, TIMEOUT_COMANDO_MS);  // termina um comando anterior, se houver
    uint32_t m = mascara(codigo);
    REG_WRITE(GPIO_OUT_W1TS_REG, m);             // todas as linhas do codigo sobem juntas
    bool respondeu = espera(PIN_CMD_ACK, HIGH, TIMEOUT_COMANDO_MS);
    int ok = digitalRead(PIN_CMD_OK);
    REG_WRITE(GPIO_OUT_W1TC_REG, m);             // e descem juntas
    if (!respondeu) return -1;
    espera(PIN_CMD_ACK, LOW, TIMEOUT_COMANDO_MS);
    return ok ? 1 : 0;
}

bool modo_degradado() { return digitalRead(PIN_MODO_DEGRADADO) == HIGH; }

void loop_vivo() { ultimo_loop = millis(); }

}  // namespace link_fpga
