/*
 * Projeto Final de Sistemas Embarcados - Grupo G4
 * ESP32 DevKit V1 - PONTE entre a Basys 3 (project_G4, block design) e a NUVEM
 *
 *   FPGA -> ESP32 -> MQTT (EMQX):  g4/central/estado, g4/zona/1..4/estado, g4/evento, g4/esp/status
 *   app/voz/IA -> MQTT g4/cmd -> ESP32 -> FPGA (JB2 arma / JB3 desarma) -> g4/cmd/resposta
 *
 * Os topicos e o JSON sao IGUAIS aos do firmware do repositorio
 * (github.com/fernaopbleme/Sistema_Embarcados, docs/topicos_mqtt.md), entao o app, o
 * Supabase, o Telegram/ntfy e a IA funcionam sem mudar nada. O que muda e o lado da FPGA:
 * aqui a ESP32 fala o protocolo que JA FOI TESTADO na placa (30/30):
 *
 *   Barramento REQ/ACK: DADOS[3:2] = zona, DADOS[1] = AL, DADOS[0] = DEG (uma zona a cada ~200 ms)
 *   JB8  esp_modo_deg = OU dos DEG
 *   JC9  esp_armada   = central ARMADA / ATRASO / DISPARO
 *   JC10 esp_disparo  = DISPARO (sirene + contramedidas)
 *   JB2  arme remoto, JB3 desarme remoto, JB9 CMD_ACK, JB10 CMD_OK
 *
 * Quem decide o alarme e sempre a FPGA: sem Wi-Fi a casa continua protegida.
 *
 * Bibliotecas (Arduino IDE > Gerenciar bibliotecas):
 *   PubSubClient (Nick O'Leary)  e  ArduinoJson versao 7 (Benoit Blanchon)
 * Placa: "ESP32 Dev Module". Monitor serial: 115200.
 *
 * ATENCAO NA GRAVACAO: o GPIO15 (CMD_OK, vem do JB10) e pino de boot. Se o upload falhar com
 * "Failed to communicate with the flash chip", desligue a Basys (ou tire o fio do GPIO15),
 * grave, e ligue de novo.
 *
 * Botao BOOT da ESP32 (GPIO0): imprime o painel com o estado atual no Monitor Serial.
 *
 * Revisao no repositorio (esp32/ponte_nuvem_g4), compilada no CI com a placa esp32 atual e a 2.0.17:
 *   - FPGA_V2: com a mef_central v2 (fpga/project_G4/src) a ponte manda DISPARAR (JB2 + JB3
 *     juntos: panico por voz e contramedida da IA) e RECONHECER (desarme com a central ja
 *     desarmada). Com a mef_central antiga, ponha false.
 *   - Comandos sobem as duas linhas no mesmo instante (registrador), como a v2 espera.
 *   - Evento guarda a hora em que aconteceu (nao a hora em que saiu da fila) e so e publicado
 *     com o relogio acertado (a nuvem descarta evento sem "ts").
 *   - Panico com a central desarmada: so o evento ALARME (sem um ARMADO junto).
 *   - ZONA_VIOLADA espera o Tcorr (TCORR_MS) para separar "2 sensores" de "so 1 sensor": no
 *     barramento, CONFIRMA e AL_NORMAL chegam iguais (AL=1, DEG=0).
 *   - Fios dos sensores e do ECHO desligados por padrao: pino solto le lixo.
 */
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <PubSubClient.h>
#include <ArduinoJson.h>
#include <time.h>
#include "soc/soc.h"
#include "soc/gpio_reg.h"

// ============================================================================
// 1) CREDENCIAIS
//    Se existir um secrets.h nesta pasta (o mesmo que o gerar_secrets.py do repositorio cria),
//    ele e usado. Senao, valem as constantes abaixo: preencha aqui.
// ============================================================================
#if __has_include("secrets.h")
  #include "secrets.h"
#else
  #define WIFI_SSID      "nome_da_rede_2_4GHz"      // roteador do celular serve
  #define WIFI_PASSWORD  "senha_da_rede"
  #define MQTT_HOST      "xxxxxxxx.ala.us-east-1.emqxsl.com"   // EMQX > Overview > Address
  #define MQTT_PORT      8883
  #define MQTT_USER      "g4-esp32"                  // EMQX > Access Control > Authentication
  #define MQTT_PASSWORD  "senha_do_g4-esp32"
  #define MQTT_PREFIXO   "g4"
  // EMQX > Overview > CA Certificate (download). Cole o conteudo do .crt aqui.
  // Se deixar "cole aqui", a ESP conecta sem conferir o certificado (serve para teste).
  static const char MQTT_CA_CERT[] = R"PEM(
-----BEGIN CERTIFICATE-----
cole aqui
-----END CERTIFICATE-----
)PEM";
#endif

// ============================================================================
// 2) CONFIGURACAO DA BANCADA
// ============================================================================
// Atraso de entrada que esta nas chaves SW12..SW11 da Basys (00 = 0 s, 01 = 5 s, 10 = 15 s,
// 11 = 120 s). A FPGA nao manda esse valor; ele so aparece no app ("Atraso: X s").
const int  ATRASO_S          = 15;     // 15 s (SW12..11 = 10): da tempo de ver a IA antecipar o alarme
// A Basys esta com a mef_central v2 (fpga/project_G4/src/mef_central.vhd)?
//   true  = DISPARAR (panico por voz e contramedida da IA) e RECONHECER funcionam pelo app
//   false = mef_central antiga (so armar e desarmar)
const bool FPGA_V2           = true;
// Fios dos sensores em paralelo com o Pmod JA ligados na ESP32 (os mesmos dos roteiros de teste).
// Servem para o app mostrar s1/s2 e para os eventos SENSOR (historico da IA). So ponha true com os
// fios ligados: pino solto le lixo e enche o historico de eventos falsos.
const bool TEM_FIOS_SENSORES = false;
// ECHO do HC-SR04 (depois do divisor) no GPIO27: vira o s2 da zona 4. Sem o fio: false.
const bool TEM_FIO_ECO       = false;
const int  ECO_LIMITE_CM     = 10;     // mais perto que isso = "sensor 2 da zona 4 ativo"
const bool LOG_BARRAMENTO    = false;  // true = imprime cada nibble recebido (bom para depurar)
// Tcorr da chave SW10 (0 = 100 ms, 1 = 3000 ms). O barramento nao separa CONFIRMA (1 sensor, ainda
// esperando o 2o) de AL_NORMAL: os dois chegam como AL=1 DEG=0. A ponte espera o Tcorr + uma volta
// da varredura antes de dizer "2 sensores"; se o DEG subir nesse meio tempo, foi "so 1 sensor".
const int  TCORR_MS          = 3000;   // SW10 = 1 (3 s): da tempo de subir os 2 sensores do modo teste a mao

// ============================================================================
// 3) PINOS (iguais aos dos roteiros que passaram na placa)
//    Desenhos: esp32_log/img/ligacoes_protoboard_esp32_basys.png e ligacoes_passo9_comando_remoto.png
// ============================================================================
const int PIN_REQ        = 4;   // <- M18 (JC2)  esp_req
const int PIN_MODO_DEG   = 5;   // <- A17 (JB8)  esp_modo_deg (OU dos DEG)
const int PIN_DADO_0     = 18;  // <- N17 (JC3)  DEG
const int PIN_DADO_1     = 19;  // <- P18 (JC4)  AL
const int PIN_DADO_2     = 21;  // <- L17 (JC7)  zona bit 0
const int PIN_DADO_3     = 22;  // <- M19 (JC8)  zona bit 1
const int PIN_ACK        = 23;  // -> A15 (JB7)  esp_ack
const int PIN_ARMADA     = 13;  // <- P17 (JC9)  esp_armada
const int PIN_DISPARO    = 14;  // <- R18 (JC10) esp_disparo
const int PIN_ARM_REQ    = 16;  // -> A16 (JB2)  esp_arm_req
const int PIN_DISARM_REQ = 17;  // -> B15 (JB3)  esp_disarm_req
const int PIN_CMD_ACK    = 36;  // <- C15 (JB9)  esp_cmd_ack (VP, so entrada)
const int PIN_CMD_OK     = 15;  // <- C16 (JB10) esp_cmd_ok  (pino de boot!)
const int PIN_ECO        = 27;  // <- ECHO do HC-SR04 depois do divisor (mesmo no do JA10)
const int PIN_LED        = 2;   // LED azul: pisca = armada, aceso = DISPARO, apagado = desarmada
const int PIN_BOOT       = 0;   // botao BOOT (aperta = 0)

struct Sensor { int pino; int zona; int idx; bool invertido; const char *nome; };
// idx 1 = s1, 2 = s2 da zona (mesma ordem do docs/topicos_mqtt.md: s1 e s2)
const Sensor SENSORES[] = {
  { 26, 1, 1, false, "PIR (JA1)" },
  { 25, 1, 2, false, "vibracao (JA2)" },
  { 33, 2, 1, false, "microfone (JA3)" },
  { 32, 2, 2, false, "reed (JA4)" },
  { 35, 3, 1, false, "toque (JA7)" },
  { 34, 3, 2, true,  "laser (JA8)" },     // nivel baixo = feixe cortado
  { 39, 4, 1, false, "forca (JA9)" },     // pino VN
};
const int N_SENSORES = sizeof(SENSORES) / sizeof(SENSORES[0]);

// ============================================================================
// Estado
// ============================================================================
enum { C_DESARMADO = 0, C_TEMPO_SAIDA, C_ARMADO, C_ATRASO, C_ALARME };
const char *NOME_CENTRAL[] = { "DESARMADO", "TEMPO_SAIDA", "ARMADO", "ATRASO", "ALARME" };

bool zAL[5], zDEG[5], zRecebida[5];          // indice 1..4
bool zConfirma[5];                           // AL=1 DEG=0 ha pouco: ainda pode virar AL_DEG
uint32_t zAlSubiuMs[5];
bool sNivel[5][3];                           // [zona][1..2] sensor ativo (ja com debounce)
bool armada = false, disparo = false, modoDeg = false;
int  central = -1;                           // ultimo estado calculado (-1 = ainda nao)
bool fotoCompleta = false;                   // ja recebeu as 4 zonas pelo barramento

bool mudouCentral = false, mudouZona[5];
uint32_t ultimoSensorEvt[5];                 // limite de 1 evento SENSOR por zona a cada 10 s

// fila de eventos (fica guardada se a internet cair)
struct Evento { const char *tipo; int zona; char detalhe[48]; char origem[48]; time_t quando; };
const int FILA_EVT = 16;
Evento filaEvt[FILA_EVT];
int evtIni = 0, evtQtd = 0;

// barramento (interrupcao no REQ)
QueueHandle_t filaNibble;
volatile uint32_t nibblesRecebidos = 0;
volatile uint32_t ultimoReqMs = 0;
bool barramentoParado = false;

// eco do ultrassonico
volatile uint32_t ecoSubiuUs = 0, ecoLarguraUs = 0, ecoQuandoMs = 0;

// MQTT
WiFiClientSecure tls;
PubSubClient mqtt(tls);
struct Pedido { bool tem = false; char cmd[16]; char id[40]; char origem[64]; int zona; } pedido;
char origemCmd[64] = "central";
uint32_t origemMs = 0;
uint32_t ultimaTentativa = 0, ultimaRepublicacao = 0, ultimoStatusSerial = 0;
const uint32_t REPUBLICA_MS = 5UL * 60 * 1000;

// ============================================================================
// Auxiliares
// ============================================================================
void carimbo() { Serial.printf("[%8.2fs] ", millis() / 1000.0); }

const char *topico(const char *resto) {
  static char t[64];
  snprintf(t, sizeof(t), "%s/%s", MQTT_PREFIXO, resto);
  return t;
}

bool relogioOk() { return time(nullptr) >= 1700000000; }

void isoDe(time_t t, char *buf, size_t tam) {     // ISO 8601 UTC (NTP); vazio se sem relogio
  if (t < 1700000000) { buf[0] = 0; return; }
  struct tm u;
  gmtime_r(&t, &u);
  strftime(buf, tam, "%Y-%m-%dT%H:%M:%S+00:00", &u);
}

void agoraIso(char *buf, size_t tam) { isoDe(time(nullptr), buf, tam); }

void novoUuid(char *buf) {                         // UUID v4 (id do evento)
  uint8_t b[16];
  for (int i = 0; i < 16; i += 4) { uint32_t r = esp_random(); memcpy(b + i, &r, 4); }
  b[6] = (b[6] & 0x0F) | 0x40;
  b[8] = (b[8] & 0x3F) | 0x80;
  sprintf(buf, "%02x%02x%02x%02x-%02x%02x-%02x%02x-%02x%02x-%02x%02x%02x%02x%02x%02x",
          b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]);
}

bool algumAL()  { for (int n = 1; n <= 4; n++) if (zAL[n])  return true; return false; }
bool algumDEG() { for (int n = 1; n <= 4; n++) if (zDEG[n]) return true; return false; }

// Estado da central a partir dos 2 fios diretos + AL das zonas
int calculaCentral() {
  if (disparo) return C_ALARME;
  if (armada)  return algumAL() ? C_ATRASO : C_ARMADO;
  return C_DESARMADO;
}

// Estado da zona no formato da mef_zona (docs/topicos_mqtt.md)
const char *nomeZona(int n) {
  if (zAL[n] && zDEG[n]) return "AL_DEG";
  if (zAL[n])            return zConfirma[n] ? "CONFIRMA" : "AL_NORMAL";
  return armada ? "VIGIA" : "MONITORA";
}

void novoEvento(const char *tipo, int zona, const char *detalhe) {
  if (evtQtd == FILA_EVT) { evtIni = (evtIni + 1) % FILA_EVT; evtQtd--; }   // descarta o mais antigo
  Evento &e = filaEvt[(evtIni + evtQtd) % FILA_EVT];
  e.tipo = tipo;
  e.zona = zona;
  e.quando = time(nullptr);                       // antes do NTP fica invalido: usa a hora do envio
  snprintf(e.detalhe, sizeof(e.detalhe), "%s", detalhe ? detalhe : "");
  // armar/desarmar/alarme ate 5 s depois de um comando remoto: credita a quem mandou
  bool doApp = (!strcmp(tipo, "ARMADO") || !strcmp(tipo, "DESARMADO") || !strcmp(tipo, "ALARME")) &&
               millis() - origemMs < 5000;
  snprintf(e.origem, sizeof(e.origem), "%s", doApp ? origemCmd : "central");
  evtQtd++;
  carimbo();
  if (zona) Serial.printf("EVENTO %s zona %d %s\n", tipo, zona, e.detalhe);
  else      Serial.printf("EVENTO %s %s\n", tipo, e.detalhe);
}

// ============================================================================
// Barramento REQ/ACK por interrupcao: le os DADOS e responde ACK na hora,
// mesmo que o loop() esteja ocupado com o Wi-Fi/TLS.
// ============================================================================
void IRAM_ATTR isrReq() {
  uint32_t in = REG_READ(GPIO_IN_REG);             // GPIOs 0..31
  if (in & (1UL << PIN_REQ)) {                     // REQ subiu: dado valido
    uint8_t d = 0;
    if (in & (1UL << PIN_DADO_0)) d |= 1;
    if (in & (1UL << PIN_DADO_1)) d |= 2;
    if (in & (1UL << PIN_DADO_2)) d |= 4;
    if (in & (1UL << PIN_DADO_3)) d |= 8;
    BaseType_t acordou = pdFALSE;
    xQueueSendFromISR(filaNibble, &d, &acordou);
    REG_WRITE(GPIO_OUT_W1TS_REG, 1UL << PIN_ACK);  // ACK = 1
    nibblesRecebidos++;
    ultimoReqMs = millis();
    if (acordou) portYIELD_FROM_ISR();
  } else {                                         // REQ desceu: ACK = 0
    REG_WRITE(GPIO_OUT_W1TC_REG, 1UL << PIN_ACK);
  }
}

void IRAM_ATTR isrEco() {
  uint32_t t = micros();
  if (REG_READ(GPIO_IN_REG) & (1UL << PIN_ECO)) ecoSubiuUs = t;
  else if (ecoSubiuUs) { ecoLarguraUs = t - ecoSubiuUs; ecoQuandoMs = millis(); }
}

// Uma zona chegou pelo barramento
void recebeZona(uint8_t d) {
  int n = ((d >> 2) & 3) + 1;
  bool al = (d >> 1) & 1, dg = d & 1;
  if (LOG_BARRAMENTO) { carimbo(); Serial.printf("nibble 0x%X: zona %d AL=%d DEG=%d\n", d, n, al, dg); }

  if (zRecebida[n] && al == zAL[n] && dg == zDEG[n]) return;
  bool primeira = !zRecebida[n];
  bool alAnt = zAL[n], dgAnt = zDEG[n];
  zRecebida[n] = true;
  zAL[n] = al;
  zDEG[n] = dg;
  mudouZona[n] = true;
  if (primeira) {
    carimbo(); Serial.printf("Zona %d: AL=%d DEG=%d (primeira leitura)\n", n, al, dg);
    return;
  }
  carimbo(); Serial.printf("Zona %d: AL %d->%d  DEG %d->%d\n", n, alAnt, al, dgAnt, dg);

  // "Zona violada" sai uma vez por invasao. Mesmos textos do firmware do repositorio:
  // a IA usa "degradado" no detalhe para saber que foi so 1 sensor.
  // Com DEG = 1 ja e AL_DEG; com DEG = 0 pode ser CONFIRMA: espera o Tcorr (confirmaZonas).
  if (al && !alAnt) {
    if (dg) novoEvento("ZONA_VIOLADA", n, "so 1 sensor (degradado)");
    else    { zConfirma[n] = true; zAlSubiuMs[n] = millis(); }
  }
  if (zConfirma[n] && al && dg) {            // CONFIRMA -> AL_DEG: o 2o sensor nao veio
    zConfirma[n] = false;
    novoEvento("ZONA_VIOLADA", n, "so 1 sensor (degradado)");
  }
  if (zConfirma[n] && !al) {                 // desarmada antes do fim do Tcorr
    zConfirma[n] = false;
    novoEvento("ZONA_VIOLADA", n, "2 sensores");
  }
  if (!al && dg && !dgAnt) novoEvento("FALHA", n, "zona degradada (sensor travado, isolada ou falha)");
  if (!dg && dgAnt)        novoEvento("FALHA_RESOLVIDA", n, "DEG limpo (BTNL ou sensor voltou)");
}

// Passou o Tcorr + uma volta da varredura com AL=1 e DEG=0: os 2 sensores confirmaram
void confirmaZonas() {
  for (int n = 1; n <= 4; n++) {
    if (zConfirma[n] && millis() - zAlSubiuMs[n] > (uint32_t)TCORR_MS + 1000) {
      zConfirma[n] = false;
      mudouZona[n] = true;                   // CONFIRMA -> AL_NORMAL no app
      novoEvento("ZONA_VIOLADA", n, "2 sensores");
    }
  }
}

// ============================================================================
// Leitura dos fios diretos (armada, disparo, DEG geral) e dos sensores
// ============================================================================
void leFiosCentral() {
  bool a = digitalRead(PIN_ARMADA), d = digitalRead(PIN_DISPARO), md = digitalRead(PIN_MODO_DEG);
  if (md != modoDeg) { modoDeg = md; carimbo(); Serial.printf("DEG geral (JB8) -> %d\n", md); }
  if (a != armada) {
    armada = a;
    for (int n = 1; n <= 4; n++) mudouZona[n] = true;      // MONITORA <-> VIGIA
    carimbo(); Serial.println(a ? "CENTRAL ARMADA (JC9=1)" : "CENTRAL DESARMADA (JC9=0)");
    bool panico = a && d && !disparo;                     // DISPARAR com a central desarmada
    if (fotoCompleta && !panico) novoEvento(a ? "ARMADO" : "DESARMADO", 0, "");
  }
  if (d != disparo) {
    disparo = d;
    carimbo(); Serial.println(d ? "*** DISPARO (JC10=1): sirene + estrobo + cerca ***" : "disparo encerrado (JC10=0)");
    if (d && fotoCompleta) {
      char txt[48] = "zonas";
      for (int n = 1; n <= 4; n++) if (zAL[n]) { char z[4]; snprintf(z, sizeof(z), " %d", n); strncat(txt, z, sizeof(txt) - strlen(txt) - 1); }
      if (!algumAL()) snprintf(txt, sizeof(txt), "disparo remoto (panico ou IA)");
      novoEvento("ALARME", 0, txt);
    }
  }
  int c = calculaCentral();
  if (c != central) { central = c; mudouCentral = true; }
}

bool sBruto[N_SENSORES], sEstavel[N_SENSORES];
uint8_t sConta[N_SENSORES];
void mudaSensor(int z, int idx, bool ativo, const char *nome);
uint32_t ultimaAmostra = 0;

void leSensores() {
  if (millis() - ultimaAmostra < 10) return;       // amostra a cada 10 ms, 3 iguais = estavel
  ultimaAmostra = millis();

  if (TEM_FIOS_SENSORES) {
    for (int i = 0; i < N_SENSORES; i++) {
      bool v = digitalRead(SENSORES[i].pino);
      if (SENSORES[i].invertido) v = !v;
      if (v != sBruto[i]) { sBruto[i] = v; sConta[i] = 0; continue; }
      if (sConta[i] < 3 && ++sConta[i] == 3 && v != sEstavel[i]) {
        sEstavel[i] = v;
        const Sensor &s = SENSORES[i];
        mudaSensor(s.zona, s.idx, v, s.nome);
      }
    }
  }
  if (TEM_FIO_ECO) {
    bool perto = false;
    if (millis() - ecoQuandoMs < 1000) perto = (ecoLarguraUs / 58) < (uint32_t)ECO_LIMITE_CM;
    if (perto != sNivel[4][2]) mudaSensor(4, 2, perto, "ultrassonico (ECHO)");
  }
}

void mudaSensor(int z, int idx, bool ativo, const char *nome) {
  bool antes = sNivel[z][1] || sNivel[z][2];
  sNivel[z][idx] = ativo;
  mudouZona[z] = true;
  carimbo(); Serial.printf("Sensor Z%d %s -> %s\n", z, nome, ativo ? "ATIVO" : "repouso");
  // sensor disparou com a central desarmada: vai para o historico (dados para a IA), 1 a cada 10 s
  if (ativo && !antes && !armada && fotoCompleta &&
      (ultimoSensorEvt[z] == 0 || millis() - ultimoSensorEvt[z] >= 10000)) {
    ultimoSensorEvt[z] = millis() ? millis() : 1;
    novoEvento("SENSOR", z, idx == 1 ? "sensor A, central desarmada" : "sensor B, central desarmada");
  }
}

// ============================================================================
// Publicacoes MQTT (mesmo formato do firmware do repositorio)
// ============================================================================
void publicaJson(const char *resto, JsonDocument &doc, bool retido) {
  char buf[384];
  size_t n = serializeJson(doc, buf, sizeof(buf));
  mqtt.publish(topico(resto), (const uint8_t *)buf, n, retido);
}

void publicaCentral() {
  JsonDocument d;
  char ts[32];
  agoraIso(ts, sizeof(ts));
  d["estado"] = NOME_CENTRAL[central < 0 ? 0 : central];
  d["atraso_s"] = ATRASO_S;
  d["modo_deg"] = modoDeg;
  d["ts"] = ts;
  publicaJson("central/estado", d, true);
}

void publicaZona(int n) {
  JsonDocument d;
  char ts[32], resto[24];
  agoraIso(ts, sizeof(ts));
  d["estado"] = nomeZona(n);
  d["falha"]  = zDEG[n] && !zAL[n];          // DEG sem alarme: travado, isolada ou falha
  d["pronta"] = !zDEG[n];                    // a FPGA recusa o arme se houver qualquer DEG
  d["s1"]     = sNivel[n][1] ? 1 : 0;
  d["s2"]     = sNivel[n][2] ? 1 : 0;
  d["al"]     = zAL[n];
  d["deg"]    = zDEG[n];
  d["ts"]     = ts;
  snprintf(resto, sizeof(resto), "zona/%d/estado", n);
  publicaJson(resto, d, true);
}

void publicaEvento(const Evento &e) {
  JsonDocument d;
  char ts[32], id[40];
  isoDe(e.quando >= 1700000000 ? e.quando : time(nullptr), ts, sizeof(ts));
  novoUuid(id);
  d["id"] = id;
  d["tipo"] = e.tipo;
  if (e.zona) d["zona"] = e.zona; else d["zona"] = nullptr;
  d["detalhe"] = e.detalhe;
  d["origem"] = e.origem;
  d["ts"] = ts;
  publicaJson("evento", d, false);
}

void publicaTudo() {
  publicaCentral();
  for (int n = 1; n <= 4; n++) publicaZona(n);
  mudouCentral = false;
  for (int n = 1; n <= 4; n++) mudouZona[n] = false;
  ultimaRepublicacao = millis();
}

void publicaMudancas() {
  if (!fotoCompleta) return;                 // so publica depois de ver as 4 zonas
  if (mudouCentral) { publicaCentral(); mudouCentral = false; }
  for (int n = 1; n <= 4; n++) if (mudouZona[n]) { publicaZona(n); mudouZona[n] = false; }
  while (evtQtd > 0 && relogioOk()) {             // sem hora a nuvem descarta o evento: espera o NTP
    publicaEvento(filaEvt[evtIni]);
    evtIni = (evtIni + 1) % FILA_EVT;
    evtQtd--;
  }
  if (millis() - ultimaRepublicacao > REPUBLICA_MS) publicaTudo();
}

// ============================================================================
// Comandos (g4/cmd -> FPGA -> g4/cmd/resposta)
// ============================================================================
void aoReceber(char *, byte *payload, unsigned int len) {
  JsonDocument d;
  if (deserializeJson(d, payload, len)) { Serial.println("comando com JSON invalido"); return; }
  if (pedido.tem) return;                    // um comando por vez
  snprintf(pedido.cmd, sizeof(pedido.cmd), "%s", d["cmd"] | "");
  snprintf(pedido.id, sizeof(pedido.id), "%s", d["id"] | "");
  snprintf(pedido.origem, sizeof(pedido.origem), "%s", d["origem"] | "app");
  pedido.zona = d["zona"] | 0;
  pedido.tem = true;
}

bool espera(int pino, int nivel, uint32_t ms) {
  uint32_t t0 = millis();
  while (digitalRead(pino) != nivel) { if (millis() - t0 > ms) return false; delay(1); }
  return true;
}

// Mesmo handshake do passo 12 do roteiro: sobe o pedido, espera CMD_ACK (JB9), le CMD_OK (JB10),
// desce o pedido, CMD_ACK volta a 0. Retorna 1 aceito, 0 recusado, -1 FPGA nao respondeu.
// JB2 sozinho = ARMAR, JB3 sozinho = DESARMAR, os dois juntos = DISPARAR (so na mef_central v2,
// que espera ~2 ms as linhas assentarem antes de ler).
int comandoFpga(bool arma, bool desarma) {
  uint32_t mascara = (arma ? (1UL << PIN_ARM_REQ) : 0) | (desarma ? (1UL << PIN_DISARM_REQ) : 0);
  espera(PIN_CMD_ACK, LOW, 100);             // termina um comando anterior, se houver
  REG_WRITE(GPIO_OUT_W1TS_REG, mascara);     // sobe as linhas no mesmo instante
  bool respondeu = espera(PIN_CMD_ACK, HIGH, 100);
  delay(1);
  int ok = digitalRead(PIN_CMD_OK);
  REG_WRITE(GPIO_OUT_W1TC_REG, mascara);
  if (!respondeu) return -1;
  espera(PIN_CMD_ACK, LOW, 100);
  return ok ? 1 : 0;
}

void executaPedido() {
  if (!pedido.tem) return;
  pedido.tem = false;
  char motivo[96] = "";
  bool ok = false;
  const char *c = pedido.cmd;
  carimbo(); Serial.printf("COMANDO %s (origem %s)\n", c, pedido.origem);

  snprintf(origemCmd, sizeof(origemCmd), "%s", pedido.origem);
  origemMs = millis();

  if (!strcasecmp(c, "ARMAR")) {
    if (armada) {
      // a FPGA aceitaria e voltaria para ARMADA (sairia do ATRASO/DISPARO): a ESP nao deixa
      snprintf(motivo, sizeof(motivo), "a central ja esta armada");
    } else {
      int r = comandoFpga(true, false);
      ok = (r == 1);
      if (r < 0) snprintf(motivo, sizeof(motivo), "a FPGA nao respondeu (fio JB9 -> GPIO36?)");
      else if (!ok) {
        char lista[16] = "";
        for (int n = 1; n <= 4; n++) if (zDEG[n]) { char z[4]; snprintf(z, sizeof(z), lista[0] ? ", %d" : "%d", n); strncat(lista, z, sizeof(lista) - strlen(lista) - 1); }
        if (lista[0]) snprintf(motivo, sizeof(motivo), "zona(s) com DEG: %s (falha ou DEG retido: BTNL ou RECONHECER)", lista);
        else          snprintf(motivo, sizeof(motivo), "recusado pela central");
      }
    }
  } else if (!strcasecmp(c, "DESARMAR")) {
    int r = comandoFpga(false, true);
    ok = (r == 1);
    if (r < 0) snprintf(motivo, sizeof(motivo), "a FPGA nao respondeu (fio JB9 -> GPIO36?)");
    else if (!ok) snprintf(motivo, sizeof(motivo), "recusado pela central");
  } else if (!strcasecmp(c, "RECONHECER")) {
    if (!FPGA_V2) {
      snprintf(motivo, sizeof(motivo), "nesta FPGA o reconhecimento e local: aperte BTNL na Basys");
    } else if (armada) {
      snprintf(motivo, sizeof(motivo), "desarme a central antes de reconhecer");
    } else {
      int r = comandoFpga(false, true);      // v2: desarmar com a central desarmada = reconhecer
      ok = (r == 1);
      if (r < 0) snprintf(motivo, sizeof(motivo), "a FPGA nao respondeu (fio JB9 -> GPIO36?)");
    }
  } else if (!strcasecmp(c, "DISPARAR") && FPGA_V2) {
    int r = comandoFpga(true, true);         // v2: JB2 + JB3 = panico, vai direto para DISPARO
    ok = (r == 1);
    if (r < 0) snprintf(motivo, sizeof(motivo), "a FPGA nao respondeu (fio JB9 -> GPIO36?)");
    else if (!ok) snprintf(motivo, sizeof(motivo), "recusado pela central");
  } else if (!strcasecmp(c, "DISPARAR")) {
    snprintf(motivo, sizeof(motivo), "DISPARAR precisa da mef_central v2 na FPGA");
  } else if (!strcasecmp(c, "ISOLAR") || !strcasecmp(c, "REATIVAR")) {
    snprintf(motivo, sizeof(motivo), "nesta FPGA a zona liga e desliga pela chave SW0..SW3");
  } else {
    snprintf(motivo, sizeof(motivo), "comando desconhecido: %s", c);
  }

  JsonDocument d;
  char ts[32];
  agoraIso(ts, sizeof(ts));
  d["id"] = pedido.id;
  d["cmd"] = pedido.cmd;
  if (pedido.zona) d["zona"] = pedido.zona;
  d["ok"] = ok;
  d["motivo"] = motivo;
  d["ts"] = ts;
  publicaJson("cmd/resposta", d, false);
  carimbo(); Serial.printf("  -> %s %s\n", ok ? "ACEITO" : "RECUSADO", motivo);
}

// ============================================================================
// Conexao
// ============================================================================
void conectaMqtt() {
  char id[32];
  snprintf(id, sizeof(id), "g4-esp32-%08x", (unsigned)esp_random());
  carimbo(); Serial.print("MQTT... ");
  // testamento: se a ESP cair sem avisar, o broker publica "offline" sozinho
  if (mqtt.connect(id, MQTT_USER, MQTT_PASSWORD, topico("esp/status"), 1, true, "offline")) {
    Serial.println("conectado");
    mqtt.publish(topico("esp/status"), "online", true);
    mqtt.subscribe(topico("cmd"), 1);
    if (fotoCompleta) publicaTudo();
  } else {
    Serial.printf("falhou (estado %d)%s\n", mqtt.state(),
                  mqtt.state() == 5 ? " -> usuario/senha do MQTT" :
                  mqtt.state() == -2 ? " -> endereco, porta 8883 bloqueada ou certificado" : "");
  }
}

void imprimePainel() {
  Serial.println();
  Serial.printf("================ PONTE G4 @ %.1f s ================\n", millis() / 1000.0);
  Serial.printf("Wi-Fi : %s  | MQTT: %s\n", WiFi.status() == WL_CONNECTED ? WiFi.localIP().toString().c_str() : "desconectado",
                mqtt.connected() ? "conectado" : "desconectado");
  Serial.printf("FPGA  : %s, %lu nibbles recebidos%s\n", fotoCompleta ? "ok" : "aguardando as 4 zonas",
                (unsigned long)nibblesRecebidos, barramentoParado ? "  (BARRAMENTO PARADO!)" : "");
  Serial.printf("Central: %s   (JC9 armada=%d, JC10 disparo=%d, JB8 DEG geral=%d)\n",
                NOME_CENTRAL[central < 0 ? 0 : central], armada, disparo, modoDeg);
  for (int n = 1; n <= 4; n++) {
    if (!zRecebida[n]) { Serial.printf("  Z%d: (aguardando)\n", n); continue; }
    Serial.printf("  Z%d: %-9s AL=%d DEG=%d s1=%d s2=%d%s\n", n, nomeZona(n), zAL[n], zDEG[n],
                  sNivel[n][1], sNivel[n][2], zDEG[n] && !zAL[n] ? "  (nao pronta: BTNL)" : "");
  }
  Serial.printf("Eventos na fila (sem internet): %d\n", evtQtd);
  Serial.println("===================================================");
}

// ============================================================================
void setup() {
  Serial.begin(115200);
  delay(200);
  Serial.println();
  Serial.println("Ponte G4 (Basys project_G4 <-> nuvem) iniciada");
  Serial.printf("FPGA_V2=%s  ATRASO_S=%d  sensores=%s  eco=%s\n", FPGA_V2 ? "sim" : "nao", ATRASO_S,
                TEM_FIOS_SENSORES ? "sim" : "nao", TEM_FIO_ECO ? "sim" : "nao");

  // FPGA -> ESP
  const int entradas[] = { PIN_REQ, PIN_MODO_DEG, PIN_DADO_0, PIN_DADO_1, PIN_DADO_2, PIN_DADO_3, PIN_CMD_ACK };
  for (int p : entradas) pinMode(p, INPUT);
  pinMode(PIN_ARMADA, INPUT_PULLDOWN);
  pinMode(PIN_DISPARO, INPUT_PULLDOWN);
  pinMode(PIN_CMD_OK, INPUT_PULLDOWN);
  // ESP -> FPGA
  pinMode(PIN_ACK, OUTPUT);        digitalWrite(PIN_ACK, LOW);
  pinMode(PIN_ARM_REQ, OUTPUT);    digitalWrite(PIN_ARM_REQ, LOW);
  pinMode(PIN_DISARM_REQ, OUTPUT); digitalWrite(PIN_DISARM_REQ, LOW);
  pinMode(PIN_LED, OUTPUT);
  pinMode(PIN_BOOT, INPUT_PULLUP);
  if (TEM_FIOS_SENSORES) for (int i = 0; i < N_SENSORES; i++) pinMode(SENSORES[i].pino, INPUT);
  if (TEM_FIO_ECO) { pinMode(PIN_ECO, INPUT); attachInterrupt(digitalPinToInterrupt(PIN_ECO), isrEco, CHANGE); }

  filaNibble = xQueueCreate(64, sizeof(uint8_t));
  attachInterrupt(digitalPinToInterrupt(PIN_REQ), isrReq, CHANGE);
  ultimoReqMs = millis();
  leFiosCentral();

  // Wi-Fi + relogio + MQTT
  WiFi.mode(WIFI_STA);
  WiFi.setAutoReconnect(true);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  configTime(0, 0, "pool.ntp.org", "time.google.com");
  if (strstr(MQTT_CA_CERT, "cole aqui")) {
    Serial.println("AVISO: sem certificado do EMQX -> TLS sem conferir o servidor (ok para teste).");
    tls.setInsecure();
  } else {
    tls.setCACert(MQTT_CA_CERT);
  }
  mqtt.setServer(MQTT_HOST, MQTT_PORT);
  mqtt.setBufferSize(512);
  mqtt.setKeepAlive(30);
  mqtt.setSocketTimeout(5);
  mqtt.setCallback(aoReceber);
  carimbo(); Serial.printf("Wi-Fi: conectando em \"%s\"...\n", WIFI_SSID);
}

void loop() {
  // 1) FPGA (sempre, com ou sem internet)
  uint8_t d;
  while (xQueueReceive(filaNibble, &d, 0) == pdTRUE) recebeZona(d);
  if (!fotoCompleta && zRecebida[1] && zRecebida[2] && zRecebida[3] && zRecebida[4]) {
    fotoCompleta = true;
    carimbo(); Serial.println("Barramento ok: as 4 zonas chegaram.");
    mudouCentral = true;
  }
  // Seguranca (borda perdida, ex.: o REQ ja estava alto quando a ESP ligou; a FPGA espera o
  // ACK para sempre): REQ alto e ACK baixo por mais de 5 ms -> le e responde por aqui.
  static uint32_t reqSemAck = 0;
  bool reqAlto = digitalRead(PIN_REQ);
  bool ackAlto = (REG_READ(GPIO_OUT_REG) >> PIN_ACK) & 1;   // o que a ESP esta mandando no ACK
  if (reqAlto && !ackAlto) {
    if (!reqSemAck) reqSemAck = millis();
    else if (millis() - reqSemAck > 5) {
      uint32_t in = REG_READ(GPIO_IN_REG);
      uint8_t n = ((in >> PIN_DADO_0) & 1) | (((in >> PIN_DADO_1) & 1) << 1) |
                  (((in >> PIN_DADO_2) & 1) << 2) | (((in >> PIN_DADO_3) & 1) << 3);
      digitalWrite(PIN_ACK, HIGH);
      ultimoReqMs = millis();
      nibblesRecebidos++;
      recebeZona(n);
      reqSemAck = 0;
    }
  } else {
    reqSemAck = 0;
    if (ackAlto && !reqAlto) digitalWrite(PIN_ACK, LOW);   // REQ ja desceu: solta o ACK
  }
  if (!barramentoParado && millis() - ultimoReqMs > 3000) {
    barramentoParado = true;
    carimbo(); Serial.println("Sem REQ da FPGA ha 3 s: bitstream gravado? GND comum? fio JC2 -> GPIO4?");
  } else if (barramentoParado && millis() - ultimoReqMs < 1000) {
    barramentoParado = false;
    carimbo(); Serial.println("Barramento voltou.");
  }
  leFiosCentral();
  confirmaZonas();
  leSensores();

  // LED azul: aceso = disparo, pisca = armada
  digitalWrite(PIN_LED, disparo ? HIGH : (armada ? ((millis() / 500) & 1) : LOW));

  // BOOT = painel
  static bool bootAnt = true;
  bool boot = digitalRead(PIN_BOOT);
  if (!boot && bootAnt) imprimePainel();
  bootAnt = boot;

  // 2) Internet
  static bool wifiAnt = false;
  bool wifiOk = WiFi.status() == WL_CONNECTED;
  if (wifiOk != wifiAnt) {
    wifiAnt = wifiOk;
    carimbo();
    if (wifiOk) Serial.printf("Wi-Fi conectado, IP %s\n", WiFi.localIP().toString().c_str());
    else        Serial.println("Wi-Fi desconectado (a central segue funcionando)");
  }
  if (wifiOk) {
    if (!mqtt.connected()) {
      if (millis() - ultimaTentativa > 5000) { ultimaTentativa = millis(); conectaMqtt(); }
    } else {
      mqtt.loop();
      executaPedido();
      publicaMudancas();
    }
  }

  // linha de status a cada 30 s
  if (millis() - ultimoStatusSerial > 30000) {
    ultimoStatusSerial = millis();
    carimbo();
    Serial.printf("status: central %s | Wi-Fi %s | MQTT %s | nibbles %lu\n",
                  NOME_CENTRAL[central < 0 ? 0 : central], wifiOk ? "ok" : "--",
                  mqtt.connected() ? "ok" : "--", (unsigned long)nibblesRecebidos);
  }
}
