// estado_central.h - Grupo G4
// Guarda o ultimo valor de cada endereco do protocolo (docs/protocolo_fpga_esp.md)
// e decide quais EVENTOS publicar quando um valor muda.
// Nao depende do Arduino: e testado no computador (esp32/teste/teste_estado.cpp).
#pragma once
#include <stdint.h>
#include <stddef.h>
#include "protocolo.h"

struct Evento {
    const char* tipo;     // ARMADO, DESARMADO, ZONA_VIOLADA, ALARME, SENSOR, FALHA, ...
    int zona;             // 1..4, ou 0 = sem zona
    char detalhe[48];
};

class EstadoCentral {
public:
    // ultimo valor recebido de cada endereco (-1 = ainda nao recebido)
    int central = -1;
    int zona[5]     = {-1, -1, -1, -1, -1};   // indice 1..4: nibble {F, estado da mef_zona}
    int sensores[5] = {-1, -1, -1, -1, -1};   // indice 1..4: nibble {pronta, cabo ok, s2, s1}
    int atraso = -1;
    int watchdog = -1;
    int watchdog_salvo = 0;                   // lido da memoria da ESP no boot
    bool varredura_completa = false;          // ja chegou um fim de varredura (end. 15)

    // o que mudou desde a ultima publicacao (o .ino publica e limpa)
    bool mudou_central = false;
    bool mudou_zona[5] = {false, false, false, false, false};

    // chegou uma mensagem do FPGA (endereco, valor)
    void recebe(uint8_t ender, uint8_t valor, uint32_t agora_ms);
    // retira o evento mais antigo da fila; false se vazia
    bool pega_evento(Evento& e);
    // evento gerado pelo proprio firmware (ex.: RECONHECIDO)
    void novo_evento(const char* tipo, int zona, const char* detalhe);

    int  estado_zona(int n) const { return zona[n] < 0 ? -1 : (zona[n] & 7); }
    bool falha(int n)   const { return zona[n] >= 0 && (zona[n] & ZONA_BIT_FALHA); }
    bool pronta(int n)  const { return sensores[n] >= 0 && (sensores[n] & SENS_PRONTA); }
    bool cabo_ok(int n) const { return sensores[n] >= 0 && (sensores[n] & SENS_PRESENCA); }
    bool s1(int n)      const { return sensores[n] >= 0 && (sensores[n] & SENS_S1); }
    bool s2(int n)      const { return sensores[n] >= 0 && (sensores[n] & SENS_S2); }

    // texto para a resposta de um ARMAR recusado
    void motivo_recusa(char* buf, size_t tam) const;

    static const char* nome_central(int c);
    static const char* nome_zona(int estado);

private:
    static const int FILA = 16;
    Evento fila[FILA];
    int inicio = 0, qtd = 0;
    uint32_t ultimo_sensor_ms[5] = {0, 0, 0, 0, 0};
    bool zona_em_alarme(int n) const;
};
