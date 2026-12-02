#!/bin/bash
# Testbench do Leonardo para a mef_zona comum (24 casos). Rodar da pasta do projeto:
#   bash fpga/sim/rodar_tb_mef_zona.sh
cd "$(dirname "$0")"
nvc --std=2008 -a ../src/mef_zona.vhd tb_mef_zona.vhd -e tb_mef_zona -r --stop-time=1ms --wave=tb_mef_zona.fst
surfer tb_mef_zona.fst &
