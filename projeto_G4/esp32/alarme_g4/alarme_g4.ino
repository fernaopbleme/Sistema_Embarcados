// alarme_g4.ino - Grupo G4 - firmware da ESP32 (responsavel: Fernao)
//
// A ESP32 e a ponte entre o FPGA (fios, docs/protocolo_fpga_esp.md) e a nuvem
// (MQTT no EMQX, topicos em docs/topicos_mqtt.md):
//   FPGA -> ESP : estado da central e das zonas  -> publica g4/central/estado, g4/zona/n/estado, g4/evento
//   app  -> ESP : g4/cmd (ARMAR, DESARMAR, RECONHECER, DISPARAR, ISOLAR/REATIVAR + zona)
//                 -> codigo nas linhas de comando -> g4/cmd/resposta
// Quem decide o alarme e sempre o FPGA: sem Wi-Fi a casa continua protegida.
//
// Arquivos: estado_central (o que mudou / quais eventos), link_fpga (pinos e handshake),
//           protocolo.h (numeros do protocolo), secrets.h (senhas, fora do Git).
// Bibliotecas (Arduino IDE > Gerenciar bibliotecas): PubSubClient (Nick O'Leary), ArduinoJson 7 (Benoit Blanchon)

#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <PubSubClient.h>
#include <ArduinoJson.h>
#include <Preferences.h>
#include <time.h>
#include "secrets.h"
#include "protocolo.h"
#include "estado_central.h"
#include "link_fpga.h"

static const uint32_t REPUBLICA_MS = 5UL * 60 * 1000;   // republica o estado a cada 5 min

WiFiClientSecure tls;
PubSubClient mqtt(tls);
Preferences memoria;
EstadoCentral est;

// comando recebido pelo MQTT, executado no loop()
struct Pedido { bool tem = false; char cmd[16]; char id[40]; char origem[64]; int zona; } pedido;
// quem armou/desarmou por ultimo (para o campo "origem" dos eventos)
char origem_cmd[64] = "central";
uint32_t origem_ms = 0;

uint32_t ultima_tentativa = 0, ultima_republicacao = 0;

// ------------------------------------------------------------------ auxiliares
const char* topico(const char* resto) {
    static char t[64];
    snprintf(t, sizeof(t), "%s/%s", MQTT_PREFIXO, resto);
    return t;
}

// horario em ISO 8601 UTC (NTP); vazio se o relogio ainda nao sincronizou
void agora_iso(char* buf, size_t tam) {
    time_t t = time(nullptr);
    if (t < 1700000000) { buf[0] = 0; return; }
    struct tm u;
    gmtime_r(&t, &u);
    strftime(buf, tam, "%Y-%m-%dT%H:%M:%S+00:00", &u);
}

void novo_uuid(char* buf) {                       // UUID v4 aleatorio (id do evento)
    uint8_t b[16];
    for (int i = 0; i < 16; i += 4) { uint32_t r = esp_random(); memcpy(b + i, &r, 4); }
    b[6] = (b[6] & 0x0F) | 0x40;
    b[8] = (b[8] & 0x3F) | 0x80;
    sprintf(buf, "%02x%02x%02x%02x-%02x%02x-%02x%02x-%02x%02x-%02x%02x%02x%02x%02x%02x",
            b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]);
}

void publica_json(const char* resto, JsonDocument& doc, bool retido) {
    char buf[384];
    size_t n = serializeJson(doc, buf, sizeof(buf));
    mqtt.publish(topico(resto), (const uint8_t*)buf, n, retido);
}

// ------------------------------------------------------------------ publicacoes
void publica_central() {
    JsonDocument d;
    char ts[32];
    agora_iso(ts, sizeof(ts));
    d["estado"] = EstadoCentral::nome_central(est.central);
    d["atraso_s"] = est.atraso >= 0 ? ATRASO_SEGUNDOS[est.atraso & 7] : 0;
    d["ts"] = ts;
    publica_json("central/estado", d, true);
}

void publica_zona(int n) {
    JsonDocument d;
    char ts[32], resto[24];
    agora_iso(ts, sizeof(ts));
    d["estado"] = EstadoCentral::nome_zona(est.estado_zona(n));
    d["falha"]  = est.falha(n);
    d["pronta"] = est.pronta(n);
    d["s1"]     = est.s1(n) ? 1 : 0;
    d["s2"]     = est.s2(n) ? 1 : 0;
    d["cabo"]   = est.cabo_ok(n);
    d["ts"]     = ts;
    snprintf(resto, sizeof(resto), "zona/%d/estado", n);
    publica_json(resto, d, true);
}

void publica_evento(const Evento& e) {
    JsonDocument d;
    char ts[32], id[40];
    agora_iso(ts, sizeof(ts));
    novo_uuid(id);
    d["id"] = id;
    d["tipo"] = e.tipo;
    if (e.zona) d["zona"] = e.zona; else d["zona"] = nullptr;
    d["detalhe"] = e.detalhe;
    bool do_app = (!strcmp(e.tipo, "ARMADO") || !strcmp(e.tipo, "DESARMADO") || !strcmp(e.tipo, "RECONHECIDO") ||
                   !strcmp(e.tipo, "ZONA_ISOLADA") || !strcmp(e.tipo, "ZONA_ATIVA") || !strcmp(e.tipo, "ALARME"))
                  && millis() - origem_ms < 5000;
    d["origem"] = do_app ? origem_cmd : "central";
    d["ts"] = ts;
    publica_json("evento", d, false);
    Serial.printf("evento: %s zona %d %s\n", e.tipo, e.zona, e.detalhe);
}

void publica_tudo() {
    publica_central();
    for (int n = 1; n <= 4; n++) publica_zona(n);
    est.mudou_central = false;
    for (int n = 1; n <= 4; n++) est.mudou_zona[n] = false;
    ultima_republicacao = millis();
}

void publica_mudancas() {
    if (!est.varredura_completa) return;          // so publica com a "foto" completa
    if (est.mudou_central) { publica_central(); est.mudou_central = false; }
    for (int n = 1; n <= 4; n++)
        if (est.mudou_zona[n]) { publica_zona(n); est.mudou_zona[n] = false; }
    Evento e;
    while (est.pega_evento(e)) publica_evento(e);
    if (millis() - ultima_republicacao > REPUBLICA_MS) publica_tudo();
}

// ------------------------------------------------------------------ comandos
void ao_receber(char*, byte* payload, unsigned int len) {   // so existe o topico g4/cmd
    JsonDocument d;
    if (deserializeJson(d, payload, len)) { Serial.println("comando invalido"); return; }
    if (pedido.tem) return;                       // um comando por vez
    snprintf(pedido.cmd, sizeof(pedido.cmd), "%s", d["cmd"] | "");
    snprintf(pedido.id, sizeof(pedido.id), "%s", d["id"] | "");
    snprintf(pedido.origem, sizeof(pedido.origem), "%s", d["origem"] | "app");
    pedido.zona = d["zona"] | 0;
    pedido.tem = true;
}

void executa_pedido() {
    if (!pedido.tem) return;
    pedido.tem = false;
    int codigo = -1;
    int z = pedido.zona;
    bool zona_ok = z >= 1 && z <= 4;
    if (!strcasecmp(pedido.cmd, "ARMAR")) codigo = COD_ARMAR;
    else if (!strcasecmp(pedido.cmd, "DESARMAR")) codigo = COD_DESARMAR;
    else if (!strcasecmp(pedido.cmd, "RECONHECER")) codigo = COD_RECONHECER;
    else if (!strcasecmp(pedido.cmd, "DISPARAR")) codigo = COD_DISPARAR;
    else if (!strcasecmp(pedido.cmd, "ISOLAR") && zona_ok) codigo = COD_ISOLAR(z);
    else if (!strcasecmp(pedido.cmd, "REATIVAR") && zona_ok) codigo = COD_REATIVAR(z);

    char motivo[64] = "";
    bool ok = false;
    if (codigo < 0) {
        snprintf(motivo, sizeof(motivo), "comando desconhecido ou zona invalida: %s", pedido.cmd);
    } else {
        snprintf(origem_cmd, sizeof(origem_cmd), "%s", pedido.origem);
        origem_ms = millis();
        int r = link_fpga::comando((uint8_t)codigo);
        ok = (r == 1);
        if (r < 0) snprintf(motivo, sizeof(motivo), "o FPGA nao respondeu");
        else if (!ok && codigo == COD_ARMAR) est.motivo_recusa(motivo, sizeof(motivo));
        else if (!ok && codigo == COD_DISPARAR) snprintf(motivo, sizeof(motivo), "so e possivel com a central armada");
        else if (!ok) snprintf(motivo, sizeof(motivo), "so e possivel com a central desarmada");
        if (ok && codigo == COD_RECONHECER) est.novo_evento("RECONHECIDO", 0, "");
    }
    JsonDocument d;
    char ts[32];
    agora_iso(ts, sizeof(ts));
    d["id"] = pedido.id;
    d["cmd"] = pedido.cmd;
    if (pedido.zona) d["zona"] = pedido.zona;
    d["ok"] = ok;
    d["motivo"] = motivo;
    d["ts"] = ts;
    publica_json("cmd/resposta", d, false);
    Serial.printf("comando %s: %s %s\n", pedido.cmd, ok ? "aceito" : "recusado", motivo);
}

// ------------------------------------------------------------------ conexao
void conecta_mqtt() {
    char id[32];
    snprintf(id, sizeof(id), "g4-esp32-%08x", (unsigned)esp_random());
    Serial.print("MQTT... ");
    // "testamento": se a conexao cair, o broker publica offline sozinho
    if (mqtt.connect(id, MQTT_USER, MQTT_PASSWORD, topico("esp/status"), 1, true, "offline")) {
        Serial.println("conectado");
        mqtt.publish(topico("esp/status"), "online", true);
        mqtt.subscribe(topico("cmd"), 1);
        if (est.varredura_completa) publica_tudo();
    } else {
        Serial.printf("falhou (estado %d)\n", mqtt.state());
    }
}

void setup() {
    Serial.begin(115200);
    link_fpga::inicia();                          // primeiro: o FPGA ja esta mandando mensagens

    memoria.begin("g4", false);
    est.watchdog_salvo = memoria.getInt("wdt", 0);

    WiFi.mode(WIFI_STA);
    WiFi.setAutoReconnect(true);
    WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
    configTime(0, 0, "pool.ntp.org", "time.google.com");

    tls.setCACert(MQTT_CA_CERT);
    mqtt.setServer(MQTT_HOST, MQTT_PORT);
    mqtt.setBufferSize(512);
    mqtt.setKeepAlive(30);
    mqtt.setSocketTimeout(5);
    mqtt.setCallback(ao_receber);
    Serial.println("Alarme G4 - ESP32 iniciada");
}

void loop() {
    link_fpga::loop_vivo();

    // 1) mensagens do FPGA (sempre, com ou sem internet)
    uint8_t ender, valor;
    while (link_fpga::pega_mensagem(ender, valor)) {
        est.recebe(ender, valor, millis());
        if (ender == END_WATCHDOG && est.watchdog != memoria.getInt("wdt", 0))
            memoria.putInt("wdt", est.watchdog);
    }

    // 2) internet
    if (WiFi.status() == WL_CONNECTED) {
        if (!mqtt.connected()) {
            if (millis() - ultima_tentativa > 5000) { ultima_tentativa = millis(); conecta_mqtt(); }
        } else {
            mqtt.loop();
            executa_pedido();
            publica_mudancas();
        }
    }
}
