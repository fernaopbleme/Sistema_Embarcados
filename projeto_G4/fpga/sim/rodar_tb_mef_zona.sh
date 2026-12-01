#!/bin/bash
# Roda o testbench da mef_zona no Mac (NVC) e abre as formas de onda (Surfer).
# Instalar uma vez:  brew install nvc surfer
# Rodar:            bash fpga/sim/rodar_tb_mef_zona.sh
cd "$(dirname "$0")"
nvc --std=1993 -a ../src/atrasador.vhd ../src/mef_zona.vhd tb_mef_zona.vhd \
    -e tb_mef_zona \
    -r --stop-time=6ms --wave=tb_mef_zona.fst
surfer tb_mef_zona.fst &
