## Clock de 100 MHz
set_property -dict { PACKAGE_PIN W5   IOSTANDARD LVCMOS33 } [get_ports clk]
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports clk]

## Chaves (Switches)
set_property -dict { PACKAGE_PIN V17  IOSTANDARD LVCMOS33 } [get_ports armada]      ;# SW0
set_property -dict { PACKAGE_PIN V16  IOSTANDARD LVCMOS33 } [get_ports en_zona]     ;# SW1
set_property -dict { PACKAGE_PIN W16  IOSTANDARD LVCMOS33 } [get_ports seg]         ;# SW2
set_property -dict { PACKAGE_PIN W17  IOSTANDARD LVCMOS33 } [get_ports {ajuste[0]}] ;# SW3
set_property -dict { PACKAGE_PIN W15  IOSTANDARD LVCMOS33 } [get_ports {ajuste[1]}] ;# SW4

## Botao Central (BTNC) como Reset
set_property -dict { PACKAGE_PIN U18  IOSTANDARD LVCMOS33 } [get_ports reset]

## LEDs de Depuracao
set_property -dict { PACKAGE_PIN U16  IOSTANDARD LVCMOS33 } [get_ports AL_out]      ;# LD0
set_property -dict { PACKAGE_PIN E19  IOSTANDARD LVCMOS33 } [get_ports DEG_out]     ;# LD1
set_property -dict { PACKAGE_PIN U19  IOSTANDARD LVCMOS33 } [get_ports F_tratado]   ;# LD2 (FSR402)
set_property -dict { PACKAGE_PIN V19  IOSTANDARD LVCMOS33 } [get_ports U_tratado]   ;# LD3 (Ultrassonico < 15 cm)
set_property -dict { PACKAGE_PIN L1   IOSTANDARD LVCMOS33 } [get_ports alarme]      ;# LD15

## Sensores da Zona 4 no Conector Pmod JA
set_property -dict { PACKAGE_PIN J1   IOSTANDARD LVCMOS33 } [get_ports sensor_F]    ;# JA1: FSR402 (D0 do comparador 3.3V)
set_property -dict { PACKAGE_PIN L2   IOSTANDARD LVCMOS33 } [get_ports hc_trig]     ;# JA2: HC-SR04 TRIG
set_property -dict { PACKAGE_PIN J2   IOSTANDARD LVCMOS33 } [get_ports hc_echo]     ;# JA3: HC-SR04 ECHO (COM DIVISOR 1k/2k!)

## Saida para o ESP32 no Conector Pmod JB
set_property -dict { PACKAGE_PIN A14  IOSTANDARD LVCMOS33 } [get_ports esp32]       ;# JB1

## Anodos do Display de 7 Segmentos
set_property -dict { PACKAGE_PIN U2   IOSTANDARD LVCMOS33 } [get_ports {an[0]}]
set_property -dict { PACKAGE_PIN U4   IOSTANDARD LVCMOS33 } [get_ports {an[1]}]
set_property -dict { PACKAGE_PIN V4   IOSTANDARD LVCMOS33 } [get_ports {an[2]}]
set_property -dict { PACKAGE_PIN W4   IOSTANDARD LVCMOS33 } [get_ports {an[3]}]