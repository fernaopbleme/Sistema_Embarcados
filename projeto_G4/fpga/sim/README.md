# Simulação (testbenches)

## No Mac (NVC + Surfer)

1. Instale uma vez: `brew install nvc surfer`
2. Na pasta do repositório: `bash fpga/sim/rodar_tb_mef_zona.sh`
3. O console mostra `ok` ou `FALHOU` para cada um dos 16 casos e termina com `FIM: todos os 16 casos passaram`.
4. O Surfer abre as ondas: arraste `s1`, `s2`, `f`, `armada`, `al`, `deg` e `eao` para a tela.

## No Vivado (laboratório ou Windows)

1. *Add Sources > Add or create design sources*: `fpga/src/atrasador.vhd` e `fpga/src/mef_zona.vhd` (desmarque "Copy sources into project").
2. *Add Sources > Add or create simulation sources*: `fpga/sim/tb_mef_zona.vhd`.
3. Em *Simulation Sources*, clique com o botão direito em `tb_mef_zona` > *Set as Top*.
4. *Run Simulation > Run Behavioral Simulation*, depois `run 6 ms` no console Tcl.
5. A aba *Tcl Console* mostra as mesmas mensagens `ok` / `FALHOU`.

O testbench usa Tcorr = 50 ciclos de clk2 (400 µs) para simular rápido. Na placa, a `mef_zona` usa o padrão 12500 (0,1 s).

`fpga/src/atrasador.vhd` é a cópia do arquivo do professor com uma única mudança: `cont` vai até 51 em vez de 50, porque o simulador para com erro de limite quando `cont + 1` chega a 51.
