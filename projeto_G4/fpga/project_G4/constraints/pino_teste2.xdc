## ==============================================================================
## Arquivo de Restricoes Unificado - Projeto Final G4 (Basys 3 - xc7a35tcpg236-1)
## ==============================================================================

## Clock Signal (100 MHz)
set_property PACKAGE_PIN W5 [get_ports sys_clock]
set_property IOSTANDARD LVCMOS33 [get_ports sys_clock]
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports sys_clock]

## Switches (SW0 - SW12)
set_property PACKAGE_PIN V17 [get_ports {en_zonas[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {en_zonas[0]}]
set_property PACKAGE_PIN V16 [get_ports {en_zonas[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {en_zonas[1]}]
set_property PACKAGE_PIN W16 [get_ports {en_zonas[2]}]
set_property IOSTANDARD LVCMOS33 [get_ports {en_zonas[2]}]
set_property PACKAGE_PIN W17 [get_ports {en_zonas[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {en_zonas[3]}]

set_property PACKAGE_PIN W15 [get_ports {zona_sel[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {zona_sel[0]}]
set_property PACKAGE_PIN V15 [get_ports {zona_sel[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {zona_sel[1]}]

set_property PACKAGE_PIN W14 [get_ports teste_in]
set_property IOSTANDARD LVCMOS33 [get_ports teste_in]
set_property PACKAGE_PIN W13 [get_ports forca_a_in]
set_property IOSTANDARD LVCMOS33 [get_ports forca_a_in]
set_property PACKAGE_PIN V2 [get_ports forca_b_in]
set_property IOSTANDARD LVCMOS33 [get_ports forca_b_in]
set_property PACKAGE_PIN T3 [get_ports falha_inj_in]
set_property IOSTANDARD LVCMOS33 [get_ports falha_inj_in]
set_property PACKAGE_PIN T2 [get_ports tcorr_sel]
set_property IOSTANDARD LVCMOS33 [get_ports tcorr_sel]

set_property PACKAGE_PIN R3 [get_ports {atraso_sel[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {atraso_sel[0]}]
set_property PACKAGE_PIN W2 [get_ports {atraso_sel[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {atraso_sel[1]}]

## Botoes (Buttons)
set_property PACKAGE_PIN U18 [get_ports btn_arm_toggle]
set_property IOSTANDARD LVCMOS33 [get_ports btn_arm_toggle]
set_property PACKAGE_PIN T18 [get_ports rst]
set_property IOSTANDARD LVCMOS33 [get_ports rst]
set_property PACKAGE_PIN W19 [get_ports btn_ack]
set_property IOSTANDARD LVCMOS33 [get_ports btn_ack]

## LEDs (LD0 - LD10)
set_property PACKAGE_PIN U16 [get_ports {led_al[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led_al[0]}]
set_property PACKAGE_PIN E19 [get_ports {led_al[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led_al[1]}]
set_property PACKAGE_PIN U19 [get_ports {led_al[2]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led_al[2]}]
set_property PACKAGE_PIN V19 [get_ports {led_al[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led_al[3]}]

set_property PACKAGE_PIN W18 [get_ports {led_deg[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led_deg[0]}]
set_property PACKAGE_PIN U15 [get_ports {led_deg[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led_deg[1]}]
set_property PACKAGE_PIN U14 [get_ports {led_deg[2]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led_deg[2]}]
set_property PACKAGE_PIN V14 [get_ports {led_deg[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led_deg[3]}]

set_property PACKAGE_PIN V13 [get_ports sirene]
set_property IOSTANDARD LVCMOS33 [get_ports sirene]
set_property PACKAGE_PIN V3 [get_ports contramedida_1]
set_property IOSTANDARD LVCMOS33 [get_ports contramedida_1]
set_property PACKAGE_PIN W3 [get_ports contramedida_2]
set_property IOSTANDARD LVCMOS33 [get_ports contramedida_2]

## Display de 7 Segmentos
set_property PACKAGE_PIN W7 [get_ports {seg7[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {seg7[0]}]
set_property PACKAGE_PIN W6 [get_ports {seg7[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {seg7[1]}]
set_property PACKAGE_PIN U8 [get_ports {seg7[2]}]
set_property IOSTANDARD LVCMOS33 [get_ports {seg7[2]}]
set_property PACKAGE_PIN V8 [get_ports {seg7[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {seg7[3]}]
set_property PACKAGE_PIN U5 [get_ports {seg7[4]}]
set_property IOSTANDARD LVCMOS33 [get_ports {seg7[4]}]
set_property PACKAGE_PIN V5 [get_ports {seg7[5]}]
set_property IOSTANDARD LVCMOS33 [get_ports {seg7[5]}]
set_property PACKAGE_PIN U7 [get_ports {seg7[6]}]
set_property IOSTANDARD LVCMOS33 [get_ports {seg7[6]}]

set_property PACKAGE_PIN V7 [get_ports dp]
set_property IOSTANDARD LVCMOS33 [get_ports dp]

set_property PACKAGE_PIN U2 [get_ports {an[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {an[0]}]
set_property PACKAGE_PIN U4 [get_ports {an[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {an[1]}]
set_property PACKAGE_PIN V4 [get_ports {an[2]}]
set_property IOSTANDARD LVCMOS33 [get_ports {an[2]}]
set_property PACKAGE_PIN W4 [get_ports {an[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {an[3]}]

## ---------------------------------------------------------------------------
## Sensores: um Pmod por zona (cada cabo de zona vai num Pmod so, com o seu VCC e GND)
##   Zona 1 -> JA (fileira de cima)      Zona 3 -> JXADC (fileira de baixo)
##   Zona 4 -> JB (junto com a ESP)      Zona 2 -> JC (junto com a ESP)
## ---------------------------------------------------------------------------
## Zona 1 (JA1, JA2)
set_property PACKAGE_PIN J1 [get_ports pir]
set_property IOSTANDARD LVCMOS33 [get_ports pir]
set_property PULLDOWN true [get_ports pir]

set_property PACKAGE_PIN L2 [get_ports vib]
set_property IOSTANDARD LVCMOS33 [get_ports vib]
set_property PULLDOWN true [get_ports vib]

## Zona 2 (JC1, JC10). O reed fecha para o GND: pull-up interno no lugar do resistor de 10k
## (porta fechada = 0, aberta ou fio solto = 1).
set_property PACKAGE_PIN K17 [get_ports mic]
set_property IOSTANDARD LVCMOS33 [get_ports mic]
set_property PULLDOWN true [get_ports mic]

set_property PACKAGE_PIN R18 [get_ports reed]
set_property IOSTANDARD LVCMOS33 [get_ports reed]
set_property PULLUP true [get_ports reed]

## Zona 3 (JXADC7, JXADC8)
set_property PACKAGE_PIN K3 [get_ports toq]
set_property IOSTANDARD LVCMOS33 [get_ports toq]
set_property PULLDOWN true [get_ports toq]

set_property PACKAGE_PIN M3 [get_ports opt]
set_property IOSTANDARD LVCMOS33 [get_ports opt]
set_property PULLDOWN true [get_ports opt]

## Zona 4 (JB1 = trig, JB4 = forca, JB8 = echo, depois do divisor 1k/2k)
set_property PACKAGE_PIN B16 [get_ports forca]
set_property IOSTANDARD LVCMOS33 [get_ports forca]
set_property PULLDOWN true [get_ports forca]

set_property PACKAGE_PIN A17 [get_ports hc_echo]
set_property IOSTANDARD LVCMOS33 [get_ports hc_echo]
set_property PULLDOWN true [get_ports hc_echo]

## PMOD Header JB (zona 4: ultrassonico trig; o resto e a interface com a ESP32)
set_property PACKAGE_PIN A14 [get_ports hc_trig]
set_property IOSTANDARD LVCMOS33 [get_ports hc_trig]

set_property PACKAGE_PIN A16 [get_ports esp_arm_req]
set_property IOSTANDARD LVCMOS33 [get_ports esp_arm_req]
set_property PULLDOWN true [get_ports esp_arm_req]

set_property PACKAGE_PIN B15 [get_ports esp_disarm_req]
set_property IOSTANDARD LVCMOS33 [get_ports esp_disarm_req]
set_property PULLDOWN true [get_ports esp_disarm_req]


set_property PACKAGE_PIN A15 [get_ports esp_ack]
set_property IOSTANDARD LVCMOS33 [get_ports esp_ack]
set_property PULLDOWN true [get_ports esp_ack]


set_property PACKAGE_PIN C15 [get_ports esp_cmd_ack]
set_property IOSTANDARD LVCMOS33 [get_ports esp_cmd_ack]

set_property PACKAGE_PIN C16 [get_ports esp_cmd_ok]
set_property IOSTANDARD LVCMOS33 [get_ports esp_cmd_ok]

## PMOD Header JC (interface com a ESP32; JC1 e JC10 sao da zona 2, acima)

set_property PACKAGE_PIN M18 [get_ports esp_req]
set_property IOSTANDARD LVCMOS33 [get_ports esp_req]

set_property PACKAGE_PIN N17 [get_ports {esp_dados[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {esp_dados[0]}]

set_property PACKAGE_PIN P18 [get_ports {esp_dados[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {esp_dados[1]}]

set_property PACKAGE_PIN L17 [get_ports {esp_dados[2]}]
set_property IOSTANDARD LVCMOS33 [get_ports {esp_dados[2]}]

set_property PACKAGE_PIN M19 [get_ports {esp_dados[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {esp_dados[3]}]

## Configuracao de Tensao e Bitstream
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
## ---------------------------------------------------------------------------
## NOVO (monitor ESP32): estado da central para a ESP32 - Pmod JC9/JC10
## esp_armada  = mef_central/seg_out (1 = ARMADA, ATRASO ou DISPARO)
## esp_disparo = mef_central/sirene  (1 = DISPARO)
## ---------------------------------------------------------------------------
set_property PACKAGE_PIN P17 [get_ports esp_armada]
set_property IOSTANDARD LVCMOS33 [get_ports esp_armada]
## esp_disparo saiu do JC10 (agora da zona 2) e foi para o JXADC4
set_property PACKAGE_PIN N2 [get_ports esp_disparo]
set_property IOSTANDARD LVCMOS33 [get_ports esp_disparo]

## Portas da ESP sem fio (ou opcionais), guardadas no JA de baixo para liberar JB4, JB8 e JC1:
## JA7 = esp_heartbeat (entrada, a ponte nao usa), JA8 = esp_rst_en (nunca ligar no EN da ESP),
## JA9 = esp_modo_deg (DEG geral, opcional: GPIO5 da ESP)
set_property PACKAGE_PIN H1 [get_ports esp_heartbeat]
set_property IOSTANDARD LVCMOS33 [get_ports esp_heartbeat]
set_property PULLDOWN true [get_ports esp_heartbeat]
set_property PACKAGE_PIN K2 [get_ports esp_rst_en]
set_property IOSTANDARD LVCMOS33 [get_ports esp_rst_en]
set_property PACKAGE_PIN H2 [get_ports esp_modo_deg]
set_property IOSTANDARD LVCMOS33 [get_ports esp_modo_deg]
## ---------------------------------------------------------------------------
## Atuadores (Pmod JXADC), todos ativos em 1 (3,3 V no disparo). O lado de 12 V fica no
## circuito de potencia. JXADC2 = rele da cerca: 1k ate a base de um NPN 2N2222 (10k da base ao
## GND, emissor no GND, coletor no IN do modulo de rele). GND comum: JXADC5.
## JXADC1 = sirene e JXADC3 = estrobo, livres (o mesmo sinal).
## ---------------------------------------------------------------------------
set_property PACKAGE_PIN J3 [get_ports sirene_en]
set_property IOSTANDARD LVCMOS33 [get_ports sirene_en]
set_property PACKAGE_PIN L3 [get_ports rele_cerca]
set_property IOSTANDARD LVCMOS33 [get_ports rele_cerca]
set_property PACKAGE_PIN M2 [get_ports estrobo_en]
set_property IOSTANDARD LVCMOS33 [get_ports estrobo_en]
