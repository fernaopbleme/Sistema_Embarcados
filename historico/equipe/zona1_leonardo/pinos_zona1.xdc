## pinos_zona1.xdc - Basys 3 (xc7a35tcpg236-1) - Zona 1 do Grupo G4

## Clock 100 MHz
set_property PACKAGE_PIN W5 [get_ports clk]
set_property IOSTANDARD LVCMOS33 [get_ports clk]
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports clk]

## Chaves
set_property PACKAGE_PIN V17 [get_ports {seg}]
set_property IOSTANDARD LVCMOS33 [get_ports {seg}]
set_property PACKAGE_PIN W17 [get_ports {en_z1}]
set_property IOSTANDARD LVCMOS33 [get_ports {en_z1}]
set_property PACKAGE_PIN W15 [get_ports {teste}]
set_property IOSTANDARD LVCMOS33 [get_ports {teste}]
set_property PACKAGE_PIN V15 [get_ports {forca_pir}]
set_property IOSTANDARD LVCMOS33 [get_ports {forca_pir}]
set_property PACKAGE_PIN W14 [get_ports {forca_vib}]
set_property IOSTANDARD LVCMOS33 [get_ports {forca_vib}]
set_property PACKAGE_PIN W13 [get_ports {falha_inj}]
set_property IOSTANDARD LVCMOS33 [get_ports {falha_inj}]
set_property PACKAGE_PIN V2 [get_ports {tcorr_sel[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {tcorr_sel[0]}]
set_property PACKAGE_PIN T3 [get_ports {tcorr_sel[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {tcorr_sel[1]}]

## Botoes
set_property PACKAGE_PIN U18 [get_ports btnC]
set_property IOSTANDARD LVCMOS33 [get_ports btnC]
set_property PACKAGE_PIN T18 [get_ports btnU]
set_property IOSTANDARD LVCMOS33 [get_ports btnU]

## LEDs 1..14
set_property PACKAGE_PIN E19 [get_ports {led[1]}]
set_property PACKAGE_PIN U19 [get_ports {led[2]}]
set_property PACKAGE_PIN V19 [get_ports {led[3]}]
set_property PACKAGE_PIN W18 [get_ports {led[4]}]
set_property PACKAGE_PIN U15 [get_ports {led[5]}]
set_property PACKAGE_PIN U14 [get_ports {led[6]}]
set_property PACKAGE_PIN V14 [get_ports {led[7]}]
set_property PACKAGE_PIN V13 [get_ports {led[8]}]
set_property PACKAGE_PIN V3  [get_ports {led[9]}]
set_property PACKAGE_PIN W3  [get_ports {led[10]}]
set_property PACKAGE_PIN U3  [get_ports {led[11]}]
set_property PACKAGE_PIN P3  [get_ports {led[12]}]
set_property PACKAGE_PIN N3  [get_ports {led[13]}]
set_property PACKAGE_PIN P1  [get_ports {led[14]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[*]}]

## Display de 7 segmentos
set_property PACKAGE_PIN W7 [get_ports {seg7[0]}]
set_property PACKAGE_PIN W6 [get_ports {seg7[1]}]
set_property PACKAGE_PIN U8 [get_ports {seg7[2]}]
set_property PACKAGE_PIN V8 [get_ports {seg7[3]}]
set_property PACKAGE_PIN U5 [get_ports {seg7[4]}]
set_property PACKAGE_PIN V5 [get_ports {seg7[5]}]
set_property PACKAGE_PIN U7 [get_ports {seg7[6]}]
set_property PACKAGE_PIN V7 [get_ports dp]
set_property PACKAGE_PIN U2 [get_ports {an[0]}]
set_property PACKAGE_PIN U4 [get_ports {an[1]}]
set_property PACKAGE_PIN V4 [get_ports {an[2]}]
set_property PACKAGE_PIN W4 [get_ports {an[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {seg7[*]}]
set_property IOSTANDARD LVCMOS33 [get_ports {an[*]}]
set_property IOSTANDARD LVCMOS33 [get_ports dp]

## Pmod JA (fileira de baixo)
set_property PACKAGE_PIN H1 [get_ports {pir}]
set_property IOSTANDARD LVCMOS33 [get_ports {pir}]
set_property PULLDOWN true [get_ports {pir}]
set_property PACKAGE_PIN K2 [get_ports {vib}]
set_property IOSTANDARD LVCMOS33 [get_ports {vib}]
set_property PULLDOWN true [get_ports {vib}]
set_property PACKAGE_PIN H2 [get_ports {al_z1}]
set_property IOSTANDARD LVCMOS33 [get_ports {al_z1}]
set_property PACKAGE_PIN G3 [get_ports {deg_z1}]
set_property IOSTANDARD LVCMOS33 [get_ports {deg_z1}]

## Entradas assincronas
set_false_path -from [get_ports {seg en_z1 teste forca_pir forca_vib falha_inj tcorr_sel[*] btnC btnU pir vib}]

set_property CONFIG_VOLTAGE 3.3 [current_design]
set_property CFGBVS VCCO [current_design]