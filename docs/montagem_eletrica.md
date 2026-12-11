# Montagem elétrica

Como cada fio foi ligado na maquete apresentada em 10/12/2026. Os pinos batem com o
`fpga/constraints/pinos_g4.xdc`.

## 1. Regras de alimentação

1. **3,3 V do Pmod** para todo módulo cuja saída entra na FPGA: as entradas da Basys aceitam no máximo
   3,3 V.
2. **5 V do VIN da ESP32** para quem precisa de mais tensão ou corrente e não devolve sinal à FPGA: PIR,
   HC-SR04, emissor do laser e módulo de relé. O ECHO do HC-SR04 sai com 5 V e passa por um divisor.
3. **Um GND comum** entre Basys, ESP32, protoboard da cerca e fonte de 12 V.

Cada zona usa um Pmod só, com o 3,3 V e o GND desse mesmo conector: um cabo com problema afeta só a sua
zona, e a conferência na bancada é feita conector por conector.

**Numeração do Pmod:** fileira de cima 1, 2, 3, 4, GND (5), VCC (6), contando a partir da ponta oposta ao
GND; fileira de baixo 7, 8, 9, 10, GND (11), VCC (12).

## 2. Sensores, zona por zona

Os rótulos 1a, 1b… são as etiquetas dos fios na maquete.

| Fio | O que é | Liga em | Pino FPGA |
|---|---|---|---|
| 1d | sinal do PIR | JA1 | J1 |
| 1c | D0 da vibração | JA2 | L2 |
| 1a / 1b | VCC / GND da vibração | JA6 (3,3 V) / JA5 | — |
| 1e / 1f | VCC / GND do PIR | 5 V (VIN da ESP32) / JA11 | — |
| 2d | D0 do microfone | JC1 | K17 |
| 2e | reed (fecha para o GND; pull-up interno, sem resistor) | JC10 | R18 |
| 2a / 2b / 2c | VCC do microfone / GND do microfone / GND do reed | JC6 / JC5 / JC11 | — |
| 3b | sinal do toque (TTP223) | JXADC7 | K3 |
| 3d | saída do receptor do laser | JXADC8 | M3 |
| 3c / 3a | VCC (toque e receptor) / GND | JXADC12 / JXADC11 | — |
| — | VCC do emissor do laser | 5 V (VIN da ESP32) | — |
| 4b | TRIG do HC-SR04 | JB1 | A14 |
| 4g | D0 da força | JB4 | B16 |
| 4c | ECHO do HC-SR04 | divisor, depois JB8 | A17 |
| 4f / 4a | VCC da força / VCC do HC-SR04 | JB6 (3,3 V) / 5 V (VIN) | — |
| 4d / 4e | GND do HC-SR04 / GND da força | GND comum (JB11) | — |

Na zona 3, o VCC e o GND são divididos entre os dois módulos por uma emenda em Y.

**Divisor do ECHO.** O ECHO passa por R1 = 1 kΩ até o ponto que vai ao JB8; desse ponto, dois resistores
de 1 kΩ em série (2 kΩ) descem ao GND. 5 V × 2k / 3k = 3,3 V.

```
ECHO (5 V) ──[ 1 kΩ ]──┬──> JB8 (3,3 V)
                       │
                    [ 1 kΩ ]
                    [ 1 kΩ ]
                       │
                      GND
```

**Polaridade.** Medida na bancada, no pino da Basys, em repouso e ativo. Dois módulos eram o contrário do
esperado e são invertidos no `top_g4.vhd`: o receptor do laser não é invertido (`G_INVERTE_OPT = false`:
0 V com o laser chegando) e o módulo de força é (`G_INVERTE_F = true`: 3,1 V solto, 0,9 V apertado).
Os 0,9 V ficam acima do máximo garantido para nível 0 no LVCMOS33 (0,8 V); funcionou, mas se falhar, ajuste
o trimpot do módulo.

## 3. ESP32

| Sinal | ESP32 | Basys 3 | Sentido |
|---|---|---|---|
| GND comum | GND | JB5 | — |
| REQ | GPIO4 | JC2 | FPGA → ESP |
| DADOS0 a 3 | GPIO18, 19, 21, 22 | JC3, JC4, JC7, JC8 | FPGA → ESP |
| ACK | GPIO23, por 330 Ω | JB7 | ESP → FPGA |
| Central armada | GPIO13 | JC9 | FPGA → ESP |
| Disparo | GPIO14 | JXADC4 | FPGA → ESP |
| DEG geral | GPIO5 | JA9 | FPGA → ESP |
| ARM | GPIO16, por 330 Ω | JB2 | ESP → FPGA |
| DISARM | GPIO17, por 330 Ω | JB3 | ESP → FPGA |
| CMD_ACK | GPIO36 (VP, só entrada) | JB9 | FPGA → ESP |
| CMD_OK | GPIO15 (pino de boot) | JB10 | FPGA → ESP |

Ficam sem fio o JA7 e o JA8 da Basys (o JA8 **nunca** vai no EN da ESP32). O protocolo está em [`protocolo_fpga_esp.md`](protocolo_fpga_esp.md).

## 4. Atuadores: relé, cerca, LED e buzzer

No disparo, a FPGA põe 3,3 V em três saídas do JXADC (e acende LD8 a LD10, o que permite conferir o
disparo sem nenhuma carga ligada). Na montagem final só o JXADC2 é usado: um relé liga de uma vez a cerca,
o LED e o buzzer.

| Saída | Pino | Uso na montagem final |
|---|---|---|
| `sirene_en` | JXADC1 (J3) | livre |
| `rele_cerca` | JXADC2 (L3) | relé: cerca, LED e buzzer |
| `estrobo_en` | JXADC3 (M2) | livre |

```mermaid
flowchart LR
    F["JXADC2<br/>3,3 V no disparo"] -->|1 kΩ| Q["NPN 2N2222<br/>10 kΩ base-GND"]
    Q -->|coletor puxa IN para 0 V| R["módulo de relé<br/>5 V do VIN"]
    R -->|"COM = +12 V, NO = trilho"| P["trilho de 12 V<br/>da cerca"]
    P --> T["NE555 astable<br/>≈ 1 pulso/s"]
    T -->|1 kΩ| D["TIP122<br/>chaveia a carga"]
    D --> C["cerca, LED, buzzer"]
```

Cada estágio resolve um problema:

1. **NPN 2N2222 (3,3 V → relé).** O módulo de relé é acionado em nível baixo e precisa de 5 V, que os
   Pmods não têm. O JXADC2 passa por 1 kΩ até a base; o coletor puxa o IN do módulo para 0 V. Um resistor
   de 10 kΩ da base ao GND mantém o relé solto enquanto a FPGA não foi programada: o padrão seguro é a
   cerca desligada.
2. **Relé (isolação).** O módulo é alimentado pelos 5 V do VIN da ESP32, com GND comum. O COM recebe o
   +12 V da fonte e o NO alimenta o trilho de 12 V da cerca. O 12 V nunca encosta na FPGA.
3. **NE555 + TIP122 (pulsos).** O 555 em modo astável gera cerca de 1 pulso por segundo, como uma cerca
   elétrica de verdade. A saída (pino 3) passa por 1 kΩ até a base do TIP122 (Darlington), que chaveia a
   carga pelo coletor.

| Componente do 555 | Valor | Função |
|---|---|---|
| R1 | 1 kΩ | carga do capacitor (pinos 7 e 8) |
| R2 | 33 kΩ | carga e descarga (pinos 6/2 e 7) |
| C1 | 22 µF | define o período |
| C2 | 100 nF | estabiliza o pino 5 |
| pino 4 (reset) | no +12 V | 555 sempre habilitado; quem liga e desliga é o relé |
| pino 1 | GND | sem ele, o LED fica aceso direto |

Frequência do astável: f = 1,44 / ((R1 + 2·R2) · C1) = 1,44 / (67 kΩ · 22 µF) ≈ 1 Hz.

## 5. Conferir antes de ligar

1. **Pinagem:** no Vivado, Open Implemented Design > I/O Ports mostra o pino físico de cada porta. Compare
   com as tabelas acima.
2. **Continuidade:** com tudo desligado, multímetro no bip do pino do sensor ao pino da Basys, fio a fio,
   mexendo no cabo para achar mau contato.
3. **Tensão:** com tudo ligado, meça o trilho de 3,3 V de cada Pmod. Se cair (foi a 2,6 V com PIR e
   HC-SR04 no 3,3 V), passe os módulos de 5 V para o VIN.

O roteiro de teste na placa está em [`operacao_e_testes.md`](operacao_e_testes.md).
