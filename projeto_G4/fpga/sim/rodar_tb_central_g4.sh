#!/bin/bash
# Teste do sistema completo no Mac (NVC + Surfer). Rodar da pasta do projeto:
#   bash fpga/sim/rodar_tb_central_g4.sh
cd "$(dirname "$0")"
S=../src
nvc --std=2008 -a $S/atrasador.vhd $S/unidade_controle.vhd $S/temporizador.vhd \
    $S/tick_1ms.vhd $S/condiciona_sensor.vhd $S/mef_zona.vhd $S/ultrassom.vhd \
    $S/zona1.vhd $S/zona2.vhd $S/zona3.vhd $S/zona4.vhd \
    $S/display_alarme.vhd $S/interface_esp.vhd $S/supervisor_esp.vhd $S/saidas.vhd \
    $S/central_g4_top.vhd tb_central_g4.vhd \
  -e tb_central_g4 -r --stop-time=40ms --wave=tb_central_g4.fst
surfer tb_central_g4.fst &
