# FPGA — o que veio da aula e o que o G4 mudou

Regra do grupo: sempre partir dos arquivos de aula (`fpga/base_professor/`, que não se edita),
copiar para `fpga/src/` e marcar cada alteração no código com `-- G4:`.
Este arquivo resume essas alterações e o motivo de cada uma, para a apresentação.

## 1. atrasador.vhd — cópia do professor, 1 mudança

| Original | G4 | Por quê |
|---|---|---|
| `signal cont: integer range 0 to 50` | `range 0 to 51` | `cont + 1` chega a 51 antes de voltar; no simulador isso para com erro de limite. Na placa não muda nada. |

Função (igual à aula): divide 100 MHz e gera três clocks defasados `clk1`, `clk2`, `clk3`
(125 kHz, período 8 µs) e o `spulso`. clk1 lê entradas, clk2 calcula o próximo estado, clk3 atualiza saídas.

## 2. mef_zona.vhd — arquivo novo, no estilo da unidade_controle

Não existe na aula, mas segue o mesmo molde da `unidade_controle.vhd`:
estado em `ea`, um processo por clock defasado, `if (ea = "...")` sequenciais, estado inválido volta para o inicial.
O contador `t` (Tcorr) usa o mesmo padrão `if t >= N` dos contadores vistos em aula.

Implementa a MEF de zona do PDF: ISOLADA, MONITORA, VIGIA, CONFIRMA, AL_NORMAL, AL_DEG.
Testada por `fpga/sim/tb_mef_zona.vhd` (16 casos).

## 3. unidade_controle.vhd — cópia do professor, 6 mudanças

A estrutura (estados 0000 a 1000, atrasador interno, `dtemp`/`stemp` com o temporizador) foi mantida.

| # | Original | G4 | Por quê |
|---|---|---|---|
| 1 | `z1..z4` eram os próprios sensores | `z1..z4` passam a ser as saídas `al` das 4 `mef_zona` | A decisão de alarme por zona (confirmação, degradado) agora está na `mef_zona`; a central só reage a "zona em alarme". |
| 2 | Só `z1` passava pelo atraso; `z2..z4` disparavam direto | Qualquer zona inicia o atraso | PDF: "O primeiro AL_Z inicia o atraso de 0 a 120 s. Ao vencer, aciona o som e as contramedidas." |
| 3 | Armava sempre que `seg = 1` | Só arma se as 4 zonas estão prontas (`pronta1..4`) | Não deixar armar com porta aberta, sensor em falha ou zona degradada não reconhecida. |
| 4 | Não existia | Entrada `sem_atraso`: com atraso 0 pula o tempo de saída e o atraso de entrada | PDF: "Com zero, atua no limite de ciclos definido." Medido em simulação: zona → alarme em menos de 1 período de clk2 (≈ 7 µs). |
| 5 | Saída `eao` comentada; sem saída de "armada" | `eao` descomentada e nova saída `armada` | `armada` alimenta as `mef_zona` (MONITORA ↔ VIGIA); `eao` vai para display e ESP32. |
| 6 | Em 0010/0011/0110 só saía pelo temporizador | `seg = 0` volta para 0000 em qualquer estado de espera | Desarmar durante o tempo de saída ou de entrada cancela tudo (só o desarme cancela o atraso). |

Tabela de estados (G4):

| ea | Nome | armada | dtemp | alarme |
|---|---|---|---|---|
| 0000 | DESARMADO | 0 | 0 | 0 |
| 0001 | dispara tempo de saída | 0 | 1 | 0 |
| 0010 | espera stemp subir | 0 | 0 | 0 |
| 0011 | tempo de saída correndo | 0 | 0 | 0 |
| 0100 | ARMADO | 1 | 0 | 0 |
| 0101 | dispara atraso de entrada | 1 | 1 | 0 |
| 0110 | espera stemp subir | 1 | 0 | 0 |
| 0111 | atraso correndo | 1 | 0 | 0 |
| 1000 | ALARME | 1 | 0 | 1 |

Verificação (GHDL, temporizador comportamental): 10 casos ok — arme recusado com zona não pronta,
tempo de saída, armado, atraso contando, disparo após atraso, desarme, novo arme,
desarme cancela atraso com 2 zonas, atraso zero arma direto, atraso zero dispara direto.

## 4. Integração com o código da equipe (02/12)

O código de cada integrante está intacto em `fpga/equipe/`. A versão integrada (`fpga/src`) muda só o
necessário, sempre com `-- G4:` no código. O resumo de cada bloco está em `docs/fpga_integracao.md`.

| Arquivo | Origem | Mudança | Por quê |
|---|---|---|---|
| `mef_zona.vhd` | Leonardo | nenhuma | segue o enunciado e passa nos 24 casos dele; substitui a primeira versão no estilo da aula (guardada em `fpga/referencia/`) |
| `condiciona_sensor.vhd`, `tick_1ms.vhd` | Leonardo | nenhuma | usados pelas 4 zonas e pelo botão |
| `zona1.vhd`, `zona3.vhd` | Leonardo | + entrada `pres`, + saídas `pronta` e `pres_ok` | laço de presença do RJ45 vira falha F; a central só arma com as zonas em repouso |
| `zona2.vhd`, `zona4.vhd` | Rafael + Leonardo | novos, no molde da `zona1`/`zona3` | mesma MEF nas 4 zonas (veja a tabela em `fpga/equipe/README.md`), mantendo os tempos e polaridades dos sensores do Rafael |
| `ultrassom.vhd` | Rafael | driver do HC-SR04 tirado da `mef_zona4`; constantes viraram generics | reuso na Z4 e teste com tempos menores |
| `temporizador.vhd` | professor | 0 a 120 s em 3 chaves, saída `sem_atraso`, contagem regressiva num só clock | enunciado pede 0 a 120 s; o original estourava `timer2` e usava dois clocks no mesmo processo |
| `display_alarme.vhd` | `Display` do Leonardo | 4 zonas em rodízio de 1 s (só as violadas, se houver), A/d/U da central | mostrar quais zonas foram violadas |
| `interface_esp.vhd`, `supervisor_esp.vhd`, `saidas.vhd`, `central_g4_top.vhd` | novos | — | protocolo com a ESP32, watchdog, contramedidas e topo |
