# FPGA — projeto integrado da central G4

Topo: `fpga/src/central_g4_top.vhd`. Pinos: `fpga/constraints/central_g4.xdc`.
Projeto do Vivado: `fpga/vivado/criar_projeto.tcl`. Teste do sistema: `fpga/sim/tb_central_g4.vhd` (48 casos, 0 erros).

## Diagrama de blocos

```
 sensores Z1..Z4 ──► zona1..zona4 ──AL, pronta──► unidade_controle ◄──► temporizador
 (Pmod JA/JB)        (condiciona_sensor            (professor, G4)       (professor, G4)
  + laço RJ45         + mef_zona)                      │ armada, alarme, estado
                         ▲ armada (seg)                ├──► saidas ──► buzzer, estrobo, cerca (JB)
                         └─────────────────────────────┤
                                                        ├──► display_alarme ──► 7 segmentos
 ESP32 (JC/JXADC) ◄──► interface_esp ──seg (arme)──────┘
                  ◄──  supervisor_esp (heartbeat, reset da ESP)
```

No Vivado, *Open Elaborated Design > Schematic* desenha esse mesmo diagrama a partir do topo.

## Quem fez cada bloco

| Bloco | Origem | Autor |
|---|---|---|
| `atrasador`, `unidade_controle`, `temporizador` | arquivos da aula, adaptados | professor + Fernão |
| `mef_zona`, `condiciona_sensor`, `tick_1ms` | sem mudança | Leonardo |
| `zona1`, `zona3` | + laço de presença e saída `pronta` | Leonardo + integração |
| `zona2`, `zona4` | sensores e tempos do Rafael, estrutura do Leonardo | Rafael + Leonardo + integração |
| `ultrassom` | driver do HC-SR04 tirado da `mef_zona4` | Rafael |
| `display_alarme` | a partir do `Display` do Leonardo | Leonardo + integração |
| `interface_esp`, `supervisor_esp`, `saidas` | novos | Fernão (com Claude) |
| `saidas`: estrobo e cerca | **versão provisória** | Leonardo e Rafael vão substituir |
| `central_g4_top`, XDC, testbench do sistema | novos | Fernão (com Claude) |

## Como a central funciona

1. Cada zona condiciona os 2 sensores (filtro, persistência, sensor travado), lê o laço de presença do cabo e
   roda a `mef_zona` (ISOLADA, MONITORA, VIGIA, CONFIRMA, AL_NORMAL, AL_DEG). Ela entrega AL, DEG e `pronta`.
2. O arme (chave SW0 ou comando do app) só é aceito com a central desarmada e as 4 zonas prontas.
3. A `unidade_controle` conta o tempo de saída e avisa as zonas (`armada`), que passam a VIGIA.
4. A primeira zona em AL inicia o atraso de entrada (0 a 120 s). Ao vencer, vem o ALARME: buzzer, estrobo e
   cerca. Com atraso 0, o alarme é imediato.
5. Só o desarme cancela o atraso e o alarme. DEG fica retido até o reconhecimento (btnU ou app), com a
   central desarmada e os sensores em repouso.
6. O `interface_esp` manda à ESP32 tudo que muda (e uma varredura a cada 1 s). O `supervisor_esp`
   reinicia a ESP se ela travar. A central funciona sem ESP.

## Chaves, botões e LEDs

| Entrada | Função |
|---|---|
| SW0 | armar (borda de subida arma, de descida desarma) |
| SW1..SW4 | habilita Z1..Z4 (0 = zona isolada) |
| SW5 | modo TESTE na zona alvo |
| SW6 / SW7 | força o sensor A / B da zona alvo (no modo TESTE) |
| SW9..SW8 | zona alvo do teste e da falha (00 = Z1, 01 = Z2, 10 = Z3, 11 = Z4) |
| SW10 | falha injetada na zona alvo |
| SW12..SW11 | Tcorr: 00 = 100 ms, 01 = 1 s, 10 = 3 s, 11 = 5 s |
| SW15..SW13 | atraso: 000 = 0 s, 001 = 10, 010 = 20, 011 = 30, 100 = 45, 101 = 60, 110 = 90, 111 = 120 s |
| btnC / btnU | reset / reconhecer DEG retido |

| Saída | Significado |
|---|---|
| LD0..LD3 | AL da Z1..Z4 |
| LD4..LD7 | DEG da Z1..Z4 |
| LD8..LD11 | Z1..Z4 pronta para armar |
| LD12 / LD13 | central armada / ALARME |
| LD14 / LD15 | ESP em falha (modo degradado) / estrobo |
| Display | dígito 3: **A** armada, **d** desarmada, **U** disparo · dígito 2: **t** no modo TESTE · dígitos 1 e 0: número e estado de uma zona por vez (só as violadas, se houver), ponto = DEG |

Estados no dígito 0: 0 ISOLADA, 1 MONITORA, 2 VIGIA, 3 CONFIRMA, 4 AL_NORMAL, 5 AL_DEG.

## Pinos dos Pmods

| Pmod | 1 | 2 | 3 | 4 | 7 | 8 | 9 | 10 |
|---|---|---|---|---|---|---|---|---|
| JA | Z1 PIR | Z1 SW-420 | Z1 laço | Z2 KY-038 | Z2 reed | Z2 laço | Z3 TTP223 | Z3 receptor |
| JB | Z3 laço | Z4 FSR (LM393) | Z4 TRIG | Z4 ECHO (divisor!) | Z4 laço | buzzer | estrobo | cerca |
| JC | DADOS0 | DADOS1 | DADOS2 | DADOS3 | REQ | MODO_DEG | CMD_ACK | CMD_OK |
| JXADC | ACK | ARM_REQ | DISARM_REQ | HEARTBEAT | ESP_RESET (EN) | INICIO | RECONHECE_REQ | EXT_REQ |

Os laços de presença e o reed têm pull-up no XDC: cabo solto lê 1. Sensores e linhas vindas da ESP têm
pull-down: sem nada ligado, leem 0. **Os pinos dos testes isolados de cada zona (`fpga/equipe`) são outros**:
para a placa integrada, vale esta tabela.

## O que o teste do sistema confere (`tb_central_g4`, 48 casos)

Partida com as 4 zonas prontas e a ESP recebendo o estado · arme pelo app e tempo de saída · toque na Z3
gera AL na hora e AL_DEG sem confirmação até Tcorr · atraso de entrada e ALARME com buzzer, estrobo e cerca
· desarme pelo app · DEG retido bloqueia o arme até o reconhecimento · cabo solto (laço) gera F e recusa o
arme · arme pela SW0 com atraso 0 e alarme imediato pelo ultrassom · ESP travada: reset pelo FPGA, modo
degradado e contador de resets · comandos novos (voz e IA): ISOLAR a zona 1 (fica ISOLADA, continua pronta
e não gera AL com PIR + vibração), DISPARAR com a central armada leva ao ALARME na hora, DISPARAR desarmada
(pânico por voz) também leva ao ALARME na hora, código inválido é recusado, REATIVAR devolve a zona a MONITORA.

## Falta

- Estrobo e cerca definitivos (Leonardo e Rafael), dentro do bloco `saidas`.
- Sintetizar no Vivado 2018 do laboratório e testar na placa com os sensores.
- Conferir no hardware a polaridade do FSR (`G_INVERTE_FSR`) e do receptor da barreira (`G_INVERTE_OPT`).
