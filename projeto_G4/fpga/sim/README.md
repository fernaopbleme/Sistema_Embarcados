# Simulação (testbenches)

| Testbench | O que testa | Casos |
|---|---|---|
| `tb_central_g4.vhd` | **sistema completo** (`central_g4_top`) com um modelo de ESP32 que fala o protocolo e um HC-SR04 simulado | 33 |
| `tb_mef_zona.vhd` | a `mef_zona` comum (testbench do Leonardo) | 24 |

Os testes isolados de cada integrante continuam em `fpga/equipe/*` e a primeira MEF no estilo da aula em
`fpga/referencia/`.

## No Mac (NVC + Surfer)

Instale uma vez: `brew install nvc surfer`. Depois, na pasta do repositório:

```bash
bash fpga/sim/rodar_tb_central_g4.sh   # sistema completo, termina com "FIM: 0 erro(s)"
bash fpga/sim/rodar_tb_mef_zona.sh     # MEF da zona, termina com "erros = 0"
```

No `tb_central_g4`, os tempos são encolhidos por generics: 1 ms vira 1 µs e 1 s do atraso vira 20 µs. Assim
o teste inteiro (arme, tempo de saída, violação, atraso, alarme, desarme, reconhecimento, cabo solto,
ultrassom, ESP travada) roda em 6 ms de simulação.

## No Vivado

O script `fpga/vivado/criar_projeto.tcl` já coloca os dois testbenches no projeto, com o `tb_central_g4` como
topo da simulação. Rode *Run Simulation > Run Behavioral Simulation*: o *Tcl Console* mostra as linhas
`OK` / `ERRO` de cada caso.
