## =====================================================================
## pinos_zona3.xdc  -  Basys 3 (xc7a35tcpg236-1) - Zona 3 do Grupo G4
## Mesmo formato do pinos.xdc do professor (Basys3 Master XDC).
## Usado com top_zona3.vhd como Top. Sensores no Pmod JC (fileira de baixo).
## Mesmas chaves/LEDs do pinos_zona1.xdc (teste isolado de cada zona).
## =====================================================================

## Clock 100 MHz
set_property PACKAGE_PIN W5 [get_ports clk]
	set_property IOSTANDARD LVCMOS33 [get_ports clk]
	create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports clk]

## ---------------- Chaves ----------------
## SW0: seg (arme da central) - mesmo pino/nome do projeto do professor
set_property PACKAGE_PIN V17 [get_ports {seg}]
	set_property IOSTANDARD LVCMOS33 [get_ports {seg}]
## SW1, SW2 (V16, W16): reservadas para 'ajuste' do temporizador do professor
## SW3: habilita a zona 3 (0 = ISOLADA)
set_property PACKAGE_PIN W17 [get_ports {en_z3}]
	set_property IOSTANDARD LVCMOS33 [get_ports {en_z3}]
## SW4: modo TESTE
set_property PACKAGE_PIN W15 [get_ports {teste}]
	set_property IOSTANDARD LVCMOS33 [get_ports {teste}]
## SW5: forca TOQUE (so no modo TESTE)
set_property PACKAGE_PIN V15 [get_ports {forca_toq}]
	set_property IOSTANDARD LVCMOS33 [get_ports {forca_toq}]
## SW6: forca FEIXE CORTADO (so no modo TESTE)
set_property PACKAGE_PIN W14 [get_ports {forca_opt}]
	set_property IOSTANDARD LVCMOS33 [get_ports {forca_opt}]
## SW7: falha injetada (F)
set_property PACKAGE_PIN W13 [get_ports {falha_inj}]
	set_property IOSTANDARD LVCMOS33 [get_ports {falha_inj}]
## SW8, SW9: selecao de Tcorr (00=100ms 01=1s 10=3s 11=5s)
set_property PACKAGE_PIN V2 [get_ports {tcorr_sel[0]}]
	set_property IOSTANDARD LVCMOS33 [get_ports {tcorr_sel[0]}]
set_property PACKAGE_PIN T3 [get_ports {tcorr_sel[1]}]
	set_property IOSTANDARD LVCMOS33 [get_ports {tcorr_sel[1]}]
## SW12..SW15 (W2, U1, T1, R2): reservadas para z1..z4 do projeto do professor

## ---------------- Botoes ----------------
set_property PACKAGE_PIN U18 [get_ports btnC]
	set_property IOSTANDARD LVCMOS33 [get_ports btnC]
set_property PACKAGE_PIN T18 [get_ports btnU]
	set_property IOSTANDARD LVCMOS33 [get_ports btnU]

## ---------------- LEDs ----------------
## LD0 (U16) e LD15 (L1): reservados para 'alarme' e 'stemp' do professor
set_property PACKAGE_PIN E19 [get_ports {led[1]}]
	set_property IOSTANDARD LVCMOS33 [get_ports {led[1]}]
set_property PACKAGE_PIN U19 [get_ports {led[2]}]
	set_property IOSTANDARD LVCMOS33 [get_ports {led[2]}]
set_property PACKAGE_PIN V19 [get_ports {led[3]}]
	set_property IOSTANDARD LVCMOS33 [get_ports {led[3]}]
set_property PACKAGE_PIN W18 [get_ports {led[4]}]
	set_property IOSTANDARD LVCMOS33 [get_ports {led[4]}]
set_property PACKAGE_PIN U15 [get_ports {led[5]}]
	set_property IOSTANDARD LVCMOS33 [get_ports {led[5]}]
set_property PACKAGE_PIN U14 [get_ports {led[6]}]
	set_property IOSTANDARD LVCMOS33 [get_ports {led[6]}]
set_property PACKAGE_PIN V14 [get_ports {led[7]}]
	set_property IOSTANDARD LVCMOS33 [get_ports {led[7]}]
set_property PACKAGE_PIN V13 [get_ports {led[8]}]
	set_property IOSTANDARD LVCMOS33 [get_ports {led[8]}]
set_property PACKAGE_PIN V3 [get_ports {led[9]}]
	set_property IOSTANDARD LVCMOS33 [get_ports {led[9]}]
set_property PACKAGE_PIN W3 [get_ports {led[10]}]
	set_property IOSTANDARD LVCMOS33 [get_ports {led[10]}]
set_property PACKAGE_PIN U3 [get_ports {led[11]}]
	set_property IOSTANDARD LVCMOS33 [get_ports {led[11]}]
set_property PACKAGE_PIN P3 [get_ports {led[12]}]
	set_property IOSTANDARD LVCMOS33 [get_ports {led[12]}]
set_property PACKAGE_PIN N3 [get_ports {led[13]}]
	set_property IOSTANDARD LVCMOS33 [get_ports {led[13]}]
set_property PACKAGE_PIN P1 [get_ports {led[14]}]
	set_property IOSTANDARD LVCMOS33 [get_ports {led[14]}]

## ---------------- Display de 7 segmentos ----------------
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

## ---------------- Pmod JA ----------------
## JA inteiro fica livre: fileira de cima = disparo/dtemp do professor,
## fileira de baixo = Zona 1 (pinos_zona1.xdc).

## ---------------- Pmod JC (Zona 3) ----------------
## Basys 3 Master XDC: JC1 K17, JC2 M18, JC3 N17, JC4 P18,
##                     JC7 L17, JC8 M19, JC9 P17, JC10 R18.
## Fileira de cima (JC1..JC4) livre. Pinos 5/11 = GND, 6/12 = 3,3 V.
## Fileira de baixo: mesmo "conector de zona" da Zona 1 (sensor A, sensor B,
## AL, DEG, GND, 3,3 V). Todos os sinais em 3,3 V.
## JC7: OUT (I/O) do TTP223 (toque). PULLDOWN: fio solto le '0' (sem toque).
set_property PACKAGE_PIN L17 [get_ports {toq}]
	set_property IOSTANDARD LVCMOS33 [get_ports {toq}]
	set_property PULLDOWN true [get_ports {toq}]
## JC8: OUT do receptor optico. PULLDOWN: fio solto le '0' = feixe cortado
## permanente -> F apos G_TRAV_OPT_MS (desconexao supervisionada).
set_property PACKAGE_PIN M19 [get_ports {opt}]
	set_property IOSTANDARD LVCMOS33 [get_ports {opt}]
	set_property PULLDOWN true [get_ports {opt}]
## JC9: AL_Z3 para a ESP32
set_property PACKAGE_PIN P17 [get_ports {al_z3}]
	set_property IOSTANDARD LVCMOS33 [get_ports {al_z3}]
## JC10: DEG_Z3 para a ESP32
set_property PACKAGE_PIN R18 [get_ports {deg_z3}]
	set_property IOSTANDARD LVCMOS33 [get_ports {deg_z3}]

## Entradas assincronas (chaves, botoes, sensores): sem relacao de timing
set_false_path -from [get_ports {seg en_z3 teste forca_toq forca_opt falha_inj tcorr_sel[*] btnC btnU toq opt}]

## Configuracao (igual ao projeto do professor)
set_property CONFIG_VOLTAGE 3.3 [current_design]
set_property CFGBVS VCCO [current_design]