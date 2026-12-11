// Teste do HC-SR04 sozinho no ESP32 (G4, Zona 4)
// Mostra no Serial Monitor (115200) o pulso do ECHO, a distancia
// e se a Basys detectaria (a zona 4 aceita eco de 120 a 580 us = ~2 a 10 cm).
//
// Ligacao:
//   HC-SR04 VCC  -> 5 V (VIN do ESP32)
//   HC-SR04 GND  -> GND do ESP32
//   HC-SR04 TRIG -> GPIO 25 do ESP32 (direto)
//   HC-SR04 ECHO -> R1 1k -> ponto do divisor -> GPIO 26 do ESP32
//                   ponto do divisor -> R2 1k -> R3 1k -> GND
//
// Depois do teste, grave de novo o ponte_nuvem_g4.ino (com o secrets.h).

const int PINO_TRIG = 25;
const int PINO_ECHO = 26;

// Janela da Basys: C_MIN_ECHO 12_000 e C_LIMITE_ECHO 58_000 ciclos de 100 MHz
const unsigned long FPGA_MIN_US = 120;
const unsigned long FPGA_MAX_US = 580;

int leituras = 0, semEco = 0;

void setup() {
  Serial.begin(115200);
  pinMode(PINO_TRIG, OUTPUT);
  pinMode(PINO_ECHO, INPUT);
  digitalWrite(PINO_TRIG, LOW);
  delay(500);
  Serial.println();
  Serial.println("=== Teste HC-SR04 (G4 Zona 4) ===");
  Serial.print("ECHO em repouso (deve ser 0): ");
  Serial.println(digitalRead(PINO_ECHO));
  Serial.println("Coloque um livro a ~5 cm do sensor.");
  Serial.println();
}

void loop() {
  // Pulso de 10 us no TRIG, igual ao da Basys
  digitalWrite(PINO_TRIG, LOW);
  delayMicroseconds(4);
  digitalWrite(PINO_TRIG, HIGH);
  delayMicroseconds(10);
  digitalWrite(PINO_TRIG, LOW);

  // Espera o ECHO por ate 40 ms
  unsigned long us = pulseIn(PINO_ECHO, HIGH, 40000UL);
  leituras++;

  if (us == 0) {
    semEco++;
    Serial.print("SEM ECO");
    if (digitalRead(PINO_ECHO) == HIGH) {
      Serial.print("  (ECHO preso em 1: sensor ou GND com problema)");
    } else {
      Serial.print("  (confira VCC 5 V, GND, TRIG no GPIO 25 e ECHO no GPIO 26)");
    }
  } else {
    float cm = us / 58.0;
    Serial.print("eco = ");
    Serial.print(us);
    Serial.print(" us   distancia = ");
    Serial.print(cm, 1);
    Serial.print(" cm   Basys detectaria: ");
    Serial.print((us > FPGA_MIN_US && us < FPGA_MAX_US) ? "SIM" : "nao (fora de 2 a 10 cm)");
  }
  Serial.print("   [sem eco: ");
  Serial.print(semEco);
  Serial.print(" de ");
  Serial.print(leituras);
  Serial.println("]");

  delay(200);  // a Basys dispara a cada 60 ms; aqui mais devagar para ler
}
