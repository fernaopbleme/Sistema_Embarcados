# Código de cada integrante (como foi entregue)

Estas pastas guardam o trabalho de cada um **exatamente como veio** dos projetos do Vivado, para a
avaliação individual. Ninguém edita aqui: o código que roda na placa fica em [`fpga/src`](../../fpga/src).

| Pasta | Autor | Zona | Sensores | Testes que acompanham |
|---|---|---|---|---|
| `zona1_leonardo` | Leonardo | Z1 | PIR HC-SR501 + vibração SW-420 | `tb_mef_zona`, `tb_top_zona1` |
| `zona3_leonardo` | Leonardo | Z3 | toque TTP223 + barreira (laser + receptor) | `tb_mef_zona` (24 casos), `tb_top_zona3` (24 casos) |
| `zona2_rafael` | Rafael Ohara | Z2 | microfone KY-038 + reed MC-38 | — |
| `zona4_rafael` | Rafael Ohara | Z4 | FSR402 (com LM393) + ultrassom HC-SR04 | — |

Os dois testbenches do Leonardo rodam sem erro no GHDL (conferido na integração).

## O que foi aproveitado na versão final (`fpga/src`)

- **Leonardo:** `mef_zona`, `condiciona_sensor`, `tick_1ms` e `Display` são a base das quatro zonas e do
  display. A `zona1` e a `zona3` dele viraram as da versão final, com os tempos e a polaridade medidos na
  bancada (`G_INVERTE_*` no `top_g4.vhd`).
- **Rafael:** o driver do HC-SR04 (pulso de TRIG e medição do ECHO) foi para dentro da `zona4`. Os tempos e
  polaridades dos sensores dele (reed com filtro de 20 ms e pull-up, microfone esticado por 500 ms, força
  com filtro de 20 ms) foram para a `zona2` e a `zona4`.

Na primeira integração houve também um laço de presença no RJ45 e uma saída `pronta`; os dois saíram da
versão final. Os documentos daquela fase (`docs/fpga_integracao.md` e `docs/fpga_mudancas.md`) estão na
tag [`apresentacao-2026-12-10`](https://github.com/fernaopbleme/Sistema_Embarcados/tree/apresentacao-2026-12-10).

## Por que a Z2 e a Z4 usam a `mef_zona` comum

As MEFs `mef_zona2`/`mef_zona4` funcionam, mas diferem do enunciado em pontos que a banca vai conferir:

| Enunciado (e `mef_zona`) | `mef_zona2` / `mef_zona4` |
|---|---|
| AL = 1 já na primeira evidência (CONFIRMA) | AL só depois dos 2 sensores |
| Tcorr de 0,1 s (selecionável) | janela fixa de 1 s |
| estados ISOLADA e MONITORA separados, com diagnóstico | um estado DESARMADA para os dois casos |
| falha F (sensor travado, cabo solto) leva a AL_DEG | não há entrada de falha |
| DEG fica retido até o reconhecimento | DEG some ao desarmar |

Usar a mesma MEF nas 4 zonas também deixa a central uniforme: o mesmo teste vale para todas.
