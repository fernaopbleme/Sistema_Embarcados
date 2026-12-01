# FPGA (Basys 3) — responsável: Pessoa A (com B e C nos módulos deles)

Ordem dos fontes (um de cada vez). `src/atrasador.vhd` é a cópia do professor com o range de `cont` corrigido para simulação.

| # | Arquivo | Responsável | Status |
|---|---|---|---|
| 1 | src/mef_zona.vhd | A | feito, simulado |
| 2 | sim/tb_mef_zona.vhd | A | feito, 16 casos passando |
| 3 | src/unidade_controle.vhd (adaptada do professor) | A | feito, simulado (ver docs/fpga_mudancas.md) |
| 4 | src/temporizador.vhd (atraso 0 a 120 s) | A | a fazer |
| 5 | src/filtro_sensor.vhd | B | a fazer |
| 6 | src/ultrassom.vhd | B | a fazer |
| 7 | src/diagnostico_zona.vhd | B | a fazer |
| 8 | src/injecao_falhas.vhd | A | a fazer |
| 9 | src/saidas.vhd | B | a fazer |
| 10 | src/display_alarme.vhd | C | a fazer |
| 11 | src/interface_esp.vhd | C | a fazer |
| 12 | src/supervisor_esp.vhd | C | a fazer |
| 13 | bd/ + constraints/pinos.xdc | A | a fazer |

`base_professor/` guarda os arquivos originais da aula (atrasador, temporizador, unidade_controle, Display, pinos.xdc). Não edite: copie para `src/` antes de adaptar.
