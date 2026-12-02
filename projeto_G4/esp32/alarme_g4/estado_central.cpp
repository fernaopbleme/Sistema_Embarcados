// estado_central.cpp - Grupo G4 (veja estado_central.h)
#include "estado_central.h"
#include <stdio.h>
#include <string.h>

static const uint32_t SENSOR_INTERVALO_MS = 10000;   // no maximo 1 evento SENSOR por zona a cada 10 s

const char* EstadoCentral::nome_central(int c) {
    switch (c) {
        case CENTRAL_DESARMADO:   return "DESARMADO";
        case CENTRAL_TEMPO_SAIDA: return "TEMPO_SAIDA";
        case CENTRAL_ARMADO:      return "ARMADO";
        case CENTRAL_ATRASO:      return "ATRASO";
        case CENTRAL_ALARME:      return "ALARME";
        default:                  return "DESCONHECIDO";
    }
}

const char* EstadoCentral::nome_zona(int e) {
    switch (e) {
        case ZONA_ISOLADA:   return "ISOLADA";
        case ZONA_MONITORA:  return "MONITORA";
        case ZONA_VIGIA:     return "VIGIA";
        case ZONA_CONFIRMA:  return "CONFIRMA";
        case ZONA_AL_NORMAL: return "AL_NORMAL";
        case ZONA_AL_DEG:    return "AL_DEG";
        default:             return "DESCONHECIDO";
    }
}

bool EstadoCentral::zona_em_alarme(int n) const {
    int e = estado_zona(n);
    return e == ZONA_CONFIRMA || e == ZONA_AL_NORMAL || e == ZONA_AL_DEG;
}

void EstadoCentral::novo_evento(const char* tipo, int z, const char* detalhe) {
    if (qtd == FILA) {                       // fila cheia (sem internet): descarta o mais antigo
        inicio = (inicio + 1) % FILA;
        qtd--;
    }
    Evento& e = fila[(inicio + qtd) % FILA];
    e.tipo = tipo;
    e.zona = z;
    snprintf(e.detalhe, sizeof(e.detalhe), "%s", detalhe ? detalhe : "");
    qtd++;
}

bool EstadoCentral::pega_evento(Evento& e) {
    if (qtd == 0) return false;
    e = fila[inicio];
    inicio = (inicio + 1) % FILA;
    qtd--;
    return true;
}

void EstadoCentral::recebe(uint8_t ender, uint8_t valor, uint32_t agora_ms) {
    valor &= 0x0F;

    if (ender == END_CENTRAL) {
        int antigo = central;
        if (antigo == (int)valor) return;
        central = valor;
        mudou_central = true;
        if (antigo < 0) return;              // primeiro valor: so registra
        if (antigo == CENTRAL_DESARMADO && valor != CENTRAL_DESARMADO)
            novo_evento("ARMADO", 0, "");
        if (valor == CENTRAL_DESARMADO)
            novo_evento("DESARMADO", 0, "");
        if (valor == CENTRAL_ALARME) {
            char txt[48] = "zonas";
            for (int n = 1; n <= 4; n++)
                if (zona_em_alarme(n)) {
                    char z[4];
                    snprintf(z, sizeof(z), " %d", n);
                    strncat(txt, z, sizeof(txt) - strlen(txt) - 1);
                }
            novo_evento("ALARME", 0, txt);
        }
        return;
    }

    if (ender >= END_ZONA_1 && ender < END_ZONA_1 + 4) {
        int n = ender - END_ZONA_1 + 1;
        int antigo = zona[n];
        if (antigo == (int)valor) return;
        zona[n] = valor;
        mudou_zona[n] = true;
        if (antigo < 0) return;
        int ea = antigo & 7, en = valor & 7;
        bool al_ant = (ea == ZONA_AL_NORMAL || ea == ZONA_AL_DEG);
        bool al_nov = (en == ZONA_AL_NORMAL || en == ZONA_AL_DEG);
        if (al_nov && !al_ant)               // um evento por invasao: quando a MEF conclui
            novo_evento("ZONA_VIOLADA", n, en == ZONA_AL_NORMAL ? "2 sensores" : "so 1 sensor (degradado)");
        if (en == ZONA_ISOLADA && ea != ZONA_ISOLADA) novo_evento("ZONA_ISOLADA", n, "");
        if (ea == ZONA_ISOLADA && en != ZONA_ISOLADA) novo_evento("ZONA_ATIVA", n, "");
        bool f_ant = antigo & ZONA_BIT_FALHA, f_nov = valor & ZONA_BIT_FALHA;
        if (f_nov && !f_ant) novo_evento("FALHA", n, cabo_ok(n) ? "sensor travado ou falha injetada" : "cabo da zona solto");
        if (!f_nov && f_ant) novo_evento("FALHA_RESOLVIDA", n, "");
        return;
    }

    if (ender >= END_SENSORES_1 && ender < END_SENSORES_1 + 4) {
        int n = ender - END_SENSORES_1 + 1;
        int antigo = sensores[n];
        if (antigo == (int)valor) return;
        sensores[n] = valor;
        mudou_zona[n] = true;
        if (antigo < 0) return;
        // sensor disparou com a central desarmada: nao e alarme, mas vai para o historico
        // (dados para a IA de falso positivo). Limitado para nao lotar o banco.
        int subiu = (valor & (SENS_S1 | SENS_S2)) & ~(antigo & (SENS_S1 | SENS_S2));
        if (subiu && central == CENTRAL_DESARMADO &&
            (ultimo_sensor_ms[n] == 0 || agora_ms - ultimo_sensor_ms[n] >= SENSOR_INTERVALO_MS)) {
            ultimo_sensor_ms[n] = agora_ms ? agora_ms : 1;
            novo_evento("SENSOR", n, (subiu & SENS_S1) ? "sensor A, central desarmada" : "sensor B, central desarmada");
        }
        return;
    }

    if (ender == END_ATRASO) {
        if (atraso != (int)valor) { atraso = valor; mudou_central = true; }
        return;
    }

    if (ender == END_WATCHDOG) {
        int ref = watchdog >= 0 ? watchdog : watchdog_salvo;
        if ((int)valor > ref) novo_evento("ESP_REINICIADA", 0, "travou e foi reiniciada pelo FPGA");
        watchdog = valor;
        return;
    }

    if (ender == END_VARREDURA) varredura_completa = true;
}

void EstadoCentral::motivo_recusa(char* buf, size_t tam) const {
    if (central < 0) { snprintf(buf, tam, "sem comunicacao com o FPGA"); return; }
    if (central != CENTRAL_DESARMADO) { snprintf(buf, tam, "a central ja esta armada"); return; }
    char lista[16] = "";
    for (int n = 1; n <= 4; n++)
        if (!pronta(n)) {
            char z[4];
            snprintf(z, sizeof(z), lista[0] ? ", %d" : "%d", n);
            strncat(lista, z, sizeof(lista) - strlen(lista) - 1);
        }
    if (lista[0]) snprintf(buf, tam, "zona(s) nao pronta(s): %s", lista);
    else          snprintf(buf, tam, "recusado pela central");
}
