// teste_estado.cpp - testa a logica de eventos no computador (sem ESP32)
// Rodar:  g++ -std=c++17 -Wall -I../alarme_g4 teste_estado.cpp ../alarme_g4/estado_central.cpp -o t && ./t
#include "estado_central.h"
#include <stdio.h>
#include <string.h>

static int erros = 0;
static void confere(const char* nome, bool ok) {
    printf("%s %s\n", ok ? "OK   " : "ERRO ", nome);
    if (!ok) erros++;
}
static bool proximo(EstadoCentral& c, const char* tipo, int zona = -1, const char* detalhe = nullptr) {
    Evento e;
    if (!c.pega_evento(e)) return false;
    if (strcmp(e.tipo, tipo) != 0) { printf("      (veio %s)\n", e.tipo); return false; }
    if (zona >= 0 && e.zona != zona) return false;
    if (detalhe && strcmp(e.detalhe, detalhe) != 0) { printf("      (detalhe: %s)\n", e.detalhe); return false; }
    return true;
}
static void varredura(EstadoCentral& c, int central, int z, int s, uint32_t t) {
    c.recebe(END_CENTRAL, central, t);
    for (int n = 0; n < 4; n++) c.recebe(END_ZONA_1 + n, z, t);
    for (int n = 0; n < 4; n++) c.recebe(END_SENSORES_1 + n, s, t);
    c.recebe(END_ATRASO, 1, t);
    c.recebe(END_WATCHDOG, 0, t);
    c.recebe(END_VARREDURA, 0, t);
}

int main() {
    EstadoCentral c;
    Evento e;
    const int PRONTA = SENS_PRONTA | SENS_PRESENCA;

    varredura(c, CENTRAL_DESARMADO, ZONA_MONITORA, PRONTA, 0);
    confere("varredura inicial: estado completo e nenhum evento", c.varredura_completa && !c.pega_evento(e));
    confere("varredura inicial: tudo marcado para publicar", c.mudou_central && c.mudou_zona[1] && c.mudou_zona[4]);

    c.recebe(END_CENTRAL, CENTRAL_TEMPO_SAIDA, 1000);
    confere("arme: evento ARMADO", proximo(c, "ARMADO"));
    c.recebe(END_CENTRAL, CENTRAL_ARMADO, 2000);
    confere("tempo de saida -> armado: sem evento repetido", !c.pega_evento(e));

    c.recebe(END_ZONA_1 + 2, ZONA_VIGIA, 2100);
    c.recebe(END_ZONA_1 + 2, ZONA_CONFIRMA, 3000);
    confere("CONFIRMA ainda nao gera evento", !c.pega_evento(e));
    c.recebe(END_ZONA_1 + 2, ZONA_AL_DEG, 3100);
    confere("AL_DEG na zona 3: ZONA_VIOLADA degradado", proximo(c, "ZONA_VIOLADA", 3, "so 1 sensor (degradado)"));
    c.recebe(END_CENTRAL, CENTRAL_ATRASO, 3100);
    confere("atraso: sem evento", !c.pega_evento(e));
    c.recebe(END_CENTRAL, CENTRAL_ALARME, 13000);
    confere("ALARME com a lista de zonas", proximo(c, "ALARME", 0, "zonas 3"));

    c.recebe(END_CENTRAL, CENTRAL_DESARMADO, 20000);
    confere("desarme: DESARMADO", proximo(c, "DESARMADO"));

    c.recebe(END_SENSORES_1 + 1, PRONTA | SENS_S2, 21000);
    confere("reed abriu desarmado: evento SENSOR na zona 2", proximo(c, "SENSOR", 2, "sensor B, central desarmada"));
    c.recebe(END_SENSORES_1 + 1, PRONTA, 22000);
    c.recebe(END_SENSORES_1 + 1, PRONTA | SENS_S2, 23000);
    confere("SENSOR repetido em menos de 10 s: ignorado", !c.pega_evento(e));
    c.recebe(END_SENSORES_1 + 1, PRONTA, 30000);
    c.recebe(END_SENSORES_1 + 1, PRONTA | SENS_S2, 32000);
    confere("SENSOR depois de 10 s: registrado", proximo(c, "SENSOR", 2));

    c.recebe(END_SENSORES_1 + 3, 0, 33000);           // zona 4: sem cabo, nao pronta
    c.recebe(END_ZONA_1 + 3, ZONA_BIT_FALHA | ZONA_MONITORA, 33000);
    confere("F na zona 4 com cabo solto", proximo(c, "FALHA", 4, "cabo da zona solto"));
    char motivo[64];
    c.motivo_recusa(motivo, sizeof(motivo));
    confere("motivo de recusa cita a zona 4", strcmp(motivo, "zona(s) nao pronta(s): 4") == 0);
    c.recebe(END_ZONA_1 + 3, ZONA_MONITORA, 34000);
    confere("F resolvida", proximo(c, "FALHA_RESOLVIDA", 4));

    c.recebe(END_ZONA_1, ZONA_ISOLADA, 35000);
    confere("zona 1 isolada", proximo(c, "ZONA_ISOLADA", 1));
    c.recebe(END_ZONA_1, ZONA_MONITORA, 36000);
    confere("zona 1 reativada", proximo(c, "ZONA_ATIVA", 1));

    c.recebe(END_WATCHDOG, 1, 37000);
    confere("contador de resets subiu: ESP_REINICIADA", proximo(c, "ESP_REINICIADA"));

    EstadoCentral boot;                               // ESP reiniciada: lembra do ultimo valor salvo
    boot.watchdog_salvo = 1;
    boot.recebe(END_WATCHDOG, 1, 0);
    confere("depois do boot, mesmo contador: sem evento", !boot.pega_evento(e));
    EstadoCentral boot2;
    boot2.watchdog_salvo = 1;
    boot2.recebe(END_WATCHDOG, 2, 0);
    confere("depois do boot, contador maior: ESP_REINICIADA", proximo(boot2, "ESP_REINICIADA"));

    EstadoCentral cheia;                              // sem internet por muito tempo
    for (int i = 0; i < 20; i++) cheia.novo_evento("SENSOR", 1, "");
    int n = 0;
    while (cheia.pega_evento(e)) n++;
    confere("fila cheia guarda so os 16 mais recentes", n == 16);

    printf("FIM: %d erro(s)\n", erros);
    return erros ? 1 : 0;
}
