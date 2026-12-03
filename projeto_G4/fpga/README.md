# FPGA (Basys 3)

**Projeto integrado:** topo `src/central_g4_top.vhd`, pinos `constraints/central_g4.xdc`.
Explicação completa (diagrama, autores, chaves, LEDs, pinos): `docs/fpga_integracao.md`.
Mudanças em relação aos arquivos da aula e da equipe: `docs/fpga_mudancas.md`.

| Pasta | Conteúdo |
|---|---|
| `src/` | fontes do projeto integrado (o que vai para o Vivado) |
| `sim/` | `tb_central_g4` (sistema completo, 48 casos) e `tb_mef_zona` (24 casos) |
| `constraints/` | `central_g4.xdc` (integrado) e `pinos_basys3_base.xdc` (do professor) |
| `vivado/criar_projeto.tcl` | cria o projeto do Vivado apontando para estes arquivos |
| `equipe/` | código de cada integrante, como foi entregue (avaliação individual) |
| `base_professor/` | arquivos originais da aula (não editar) |
| `referencia/` | primeira `mef_zona` no estilo da aula (estudo; fora do projeto) |

## Situação

| Bloco | Status |
|---|---|
| Zonas 1 a 4 (`zona1..4`, `mef_zona`, `condiciona_sensor`, `ultrassom`) | integrado, simulado |
| Central (`unidade_controle`, `temporizador`) | integrado, simulado |
| `display_alarme` | integrado, simulado |
| `interface_esp`, `supervisor_esp` | integrado, simulado com modelo da ESP32 |
| `saidas`: buzzer | pronto |
| `saidas`: estrobo e cerca | provisório: Leonardo e Rafael vão substituir |
| Síntese no Vivado e teste na placa | a fazer no laboratório |

## Como abrir no Vivado (2018.2)

1. *Tools > Run Tcl Script...* e escolha `fpga/vivado/criar_projeto.tcl`.
2. O projeto é criado em `vivado_central_g4/`, ao lado da pasta `projeto_G4`, fora do Git.
3. *Run Synthesis > Run Implementation > Generate Bitstream > Open Hardware Manager > Program Device*.

`src/atrasador.vhd` é o do professor com `cont` até 51 (no original, o simulador para com erro de limite).
