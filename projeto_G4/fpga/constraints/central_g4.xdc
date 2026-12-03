## central_g4.xdc - Grupo G4 - Basys 3 (xc7a35tcpg236-1)
## Pinagem do projeto integrado (central_g4_top). Plano de pinos: docs/fpga_integracao.md
## ATENCAO: difere dos XDC dos testes isolados de cada zona (fpga/equipe).

## Clock 100 MHz
set_property -dict { PACKAGE_PIN W5 IOSTANDARD LVCMOS33 } [get_ports {clk}]
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports clk]

## Chaves SW0..SW15
set_property -dict { PACKAGE_PIN V17 IOSTANDARD LVCMOS33 } [get_ports {sw[0]}]
set_property -dict { PACKAGE_PIN V16 IOSTANDARD LVCMOS33 } [get_ports {sw[1]}]
set_property -dict { PACKAGE_PIN W16 IOSTANDARD LVCMOS33 } [get_ports {sw[2]}]
set_property -dict { PACKAGE_PIN W17 IOSTANDARD LVCMOS33 } [get_ports {sw[3]}]
set_property -dict { PACKAGE_PIN W15 IOSTANDARD LVCMOS33 } [get_ports {sw[4]}]
set_property -dict { PACKAGE_PIN V15 IOSTANDARD LVCMOS33 } [get_ports {sw[5]}]
set_property -dict { PACKAGE_PIN W14 IOSTANDARD LVCMOS33 } [get_ports {sw[6]}]
set_property -dict { PACKAGE_PIN W13 IOSTANDARD LVCMOS33 } [get_ports {sw[7]}]
set_property -dict { PACKAGE_PIN V2 IOSTANDARD LVCMOS33 } [get_ports {sw[8]}]
set_property -dict { PACKAGE_PIN T3 IOSTANDARD LVCMOS33 } [get_ports {sw[9]}]
set_property -dict { PACKAGE_PIN T2 IOSTANDARD LVCMOS33 } [get_ports {sw[10]}]
set_property -dict { PACKAGE_PIN R3 IOSTANDARD LVCMOS33 } [get_ports {sw[11]}]
set_property -dict { PACKAGE_PIN W2 IOSTANDARD LVCMOS33 } [get_ports {sw[12]}]
set_property -dict { PACKAGE_PIN U1 IOSTANDARD LVCMOS33 } [get_ports {sw[13]}]
set_property -dict { PACKAGE_PIN T1 IOSTANDARD LVCMOS33 } [get_ports {sw[14]}]
set_property -dict { PACKAGE_PIN R2 IOSTANDARD LVCMOS33 } [get_ports {sw[15]}]

## Botoes: btnC = reset, btnU = reconhecer
set_property -dict { PACKAGE_PIN U18 IOSTANDARD LVCMOS33 } [get_ports {btnC}]
set_property -dict { PACKAGE_PIN T18 IOSTANDARD LVCMOS33 } [get_ports {btnU}]

## LEDs LD0..LD15
set_property -dict { PACKAGE_PIN U16 IOSTANDARD LVCMOS33 } [get_ports {led[0]}]
set_property -dict { PACKAGE_PIN E19 IOSTANDARD LVCMOS33 } [get_ports {led[1]}]
set_property -dict { PACKAGE_PIN U19 IOSTANDARD LVCMOS33 } [get_ports {led[2]}]
set_property -dict { PACKAGE_PIN V19 IOSTANDARD LVCMOS33 } [get_ports {led[3]}]
set_property -dict { PACKAGE_PIN W18 IOSTANDARD LVCMOS33 } [get_ports {led[4]}]
set_property -dict { PACKAGE_PIN U15 IOSTANDARD LVCMOS33 } [get_ports {led[5]}]
set_property -dict { PACKAGE_PIN U14 IOSTANDARD LVCMOS33 } [get_ports {led[6]}]
set_property -dict { PACKAGE_PIN V14 IOSTANDARD LVCMOS33 } [get_ports {led[7]}]
set_property -dict { PACKAGE_PIN V13 IOSTANDARD LVCMOS33 } [get_ports {led[8]}]
set_property -dict { PACKAGE_PIN V3 IOSTANDARD LVCMOS33 } [get_ports {led[9]}]
set_property -dict { PACKAGE_PIN W3 IOSTANDARD LVCMOS33 } [get_ports {led[10]}]
set_property -dict { PACKAGE_PIN U3 IOSTANDARD LVCMOS33 } [get_ports {led[11]}]
set_property -dict { PACKAGE_PIN P3 IOSTANDARD LVCMOS33 } [get_ports {led[12]}]
set_property -dict { PACKAGE_PIN N3 IOSTANDARD LVCMOS33 } [get_ports {led[13]}]
set_property -dict { PACKAGE_PIN P1 IOSTANDARD LVCMOS33 } [get_ports {led[14]}]
set_property -dict { PACKAGE_PIN L1 IOSTANDARD LVCMOS33 } [get_ports {led[15]}]

## Display de 7 segmentos (seg7(0) = a ... seg7(6) = g)
set_property -dict { PACKAGE_PIN W7 IOSTANDARD LVCMOS33 } [get_ports {seg7[0]}]
set_property -dict { PACKAGE_PIN W6 IOSTANDARD LVCMOS33 } [get_ports {seg7[1]}]
set_property -dict { PACKAGE_PIN U8 IOSTANDARD LVCMOS33 } [get_ports {seg7[2]}]
set_property -dict { PACKAGE_PIN V8 IOSTANDARD LVCMOS33 } [get_ports {seg7[3]}]
set_property -dict { PACKAGE_PIN U5 IOSTANDARD LVCMOS33 } [get_ports {seg7[4]}]
set_property -dict { PACKAGE_PIN V5 IOSTANDARD LVCMOS33 } [get_ports {seg7[5]}]
set_property -dict { PACKAGE_PIN U7 IOSTANDARD LVCMOS33 } [get_ports {seg7[6]}]
set_property -dict { PACKAGE_PIN V7 IOSTANDARD LVCMOS33 } [get_ports {dp}]
set_property -dict { PACKAGE_PIN U2 IOSTANDARD LVCMOS33 } [get_ports {an[0]}]
set_property -dict { PACKAGE_PIN U4 IOSTANDARD LVCMOS33 } [get_ports {an[1]}]
set_property -dict { PACKAGE_PIN V4 IOSTANDARD LVCMOS33 } [get_ports {an[2]}]
set_property -dict { PACKAGE_PIN W4 IOSTANDARD LVCMOS33 } [get_ports {an[3]}]

## Pmod JA: Zona 1 e Zona 2 (+ inicio da Zona 3)
set_property -dict { PACKAGE_PIN J1 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports {z1_pir}]   ;# JA1  PIR HC-SR501
set_property -dict { PACKAGE_PIN L2 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports {z1_vib}]   ;# JA2  SW-420
set_property -dict { PACKAGE_PIN J2 IOSTANDARD LVCMOS33 PULLUP true } [get_ports {z1_pres}]    ;# JA3  laco de presenca Z1 (0 = cabo ligado)
set_property -dict { PACKAGE_PIN G2 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports {z2_mic}]   ;# JA4  KY-038 DO
set_property -dict { PACKAGE_PIN H1 IOSTANDARD LVCMOS33 PULLUP true } [get_ports {z2_reed}]    ;# JA7  reed MC-38 (1 = aberto)
set_property -dict { PACKAGE_PIN K2 IOSTANDARD LVCMOS33 PULLUP true } [get_ports {z2_pres}]    ;# JA8  laco de presenca Z2
set_property -dict { PACKAGE_PIN H2 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports {z3_toq}]   ;# JA9  TTP223
set_property -dict { PACKAGE_PIN G3 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports {z3_opt}]   ;# JA10 receptor da barreira (1 = feixe recebido)

## Pmod JB: Zona 3 (laco), Zona 4 e atuadores
set_property -dict { PACKAGE_PIN A14 IOSTANDARD LVCMOS33 PULLUP true } [get_ports {z3_pres}]   ;# JB1  laco de presenca Z3
set_property -dict { PACKAGE_PIN A16 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports {z4_fsr}]  ;# JB2  FSR402 via comparador LM393
set_property -dict { PACKAGE_PIN B15 IOSTANDARD LVCMOS33 } [get_ports {z4_trig}]                 ;# JB3  HC-SR04 TRIG
set_property -dict { PACKAGE_PIN B16 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports {z4_echo}] ;# JB4  HC-SR04 ECHO (5 V -> divisor 1k/2k!)
set_property -dict { PACKAGE_PIN A15 IOSTANDARD LVCMOS33 PULLUP true } [get_ports {z4_pres}]   ;# JB7  laco de presenca Z4
set_property -dict { PACKAGE_PIN A17 IOSTANDARD LVCMOS33 } [get_ports {buzzer}]                  ;# JB8  buzzer (via transistor)
set_property -dict { PACKAGE_PIN C15 IOSTANDARD LVCMOS33 } [get_ports {estrobo_en}]              ;# JB9  estrobo (MOSFET/optoacoplador)
set_property -dict { PACKAGE_PIN C16 IOSTANDARD LVCMOS33 } [get_ports {cerca_en}]                ;# JB10 cerca (rele/optoacoplador)

## Pmod JC: FPGA -> ESP32 (docs/protocolo_fpga_esp.md)
set_property -dict { PACKAGE_PIN K17 IOSTANDARD LVCMOS33 } [get_ports {esp_dados[0]}]   ;# JC1
set_property -dict { PACKAGE_PIN M18 IOSTANDARD LVCMOS33 } [get_ports {esp_dados[1]}]   ;# JC2
set_property -dict { PACKAGE_PIN N17 IOSTANDARD LVCMOS33 } [get_ports {esp_dados[2]}]   ;# JC3
set_property -dict { PACKAGE_PIN P18 IOSTANDARD LVCMOS33 } [get_ports {esp_dados[3]}]   ;# JC4
set_property -dict { PACKAGE_PIN L17 IOSTANDARD LVCMOS33 } [get_ports {esp_req}]      ;# JC7
set_property -dict { PACKAGE_PIN M19 IOSTANDARD LVCMOS33 } [get_ports {esp_modo_deg}] ;# JC8
set_property -dict { PACKAGE_PIN P17 IOSTANDARD LVCMOS33 } [get_ports {esp_cmd_ack}]  ;# JC9
set_property -dict { PACKAGE_PIN R18 IOSTANDARD LVCMOS33 } [get_ports {esp_cmd_ok}]   ;# JC10

## Pmod JXADC: ESP32 -> FPGA (pull-down: sem ESP ligada, tudo le 0)
set_property -dict { PACKAGE_PIN J3 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports {esp_ack}]        ;# JXADC1
set_property -dict { PACKAGE_PIN L3 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports {esp_arm_req}]    ;# JXADC2
set_property -dict { PACKAGE_PIN M2 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports {esp_disarm_req}] ;# JXADC3
set_property -dict { PACKAGE_PIN N2 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports {esp_heartbeat}]  ;# JXADC4
set_property -dict { PACKAGE_PIN K3 IOSTANDARD LVCMOS33 } [get_ports {esp_reset}]                      ;# JXADC7 -> EN da ESP32 (so puxa para 0)
set_property -dict { PACKAGE_PIN M3 IOSTANDARD LVCMOS33 } [get_ports {esp_inicio}]                     ;# JXADC8
set_property -dict { PACKAGE_PIN M1 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports {esp_rec_req}]    ;# JXADC9
set_property -dict { PACKAGE_PIN N1 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports {esp_ext_req}]    ;# JXADC10: 4o bit do codigo de comando (ISOLAR/REATIVAR/DISPARAR)

set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
