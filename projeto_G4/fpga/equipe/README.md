# Código de cada integrante (como foi entregue)

Estas pastas guardam o trabalho de cada um **exatamente como veio** dos projetos do Vivado, para a
avaliação individual. Ninguém edita aqui: a versão integrada fica em `fpga/src` (veja
`docs/fpga_integracao.md`), com cada mudança marcada com `-- G4:` e explicada em `docs/fpga_mudancas.md`.

| Pasta | Autor | Zona | Sensores | Testes que acompanham |
|---|---|---|---|---|
| `zona1_leonardo` | Leonardo | Z1 | PIR HC-SR501 + vibração SW-420 | `tb_mef_zona`, `tb_top_zona1` |
| `zona3_leonardo` | Leonardo | Z3 | toque TTP223 + barreira (laser + receptor) | `tb_mef_zona` (24 casos), `tb_top_zona3` (24 casos) |
| `zona2_rafael` | Rafael Ohara | Z2 | microfone KY-038 + reed MC-38 | — |
| `zona4_rafael` | Rafael Ohara | Z4 | FSR402 (com LM393) + ultrassom HC-SR04 | — |

Os dois testbenches do Leonardo rodam sem erro no GHDL (conferido na integração).

## O que foi aproveitado na versão integrada

- **Leonardo:** `mef_zona`, `condiciona_sensor` e `tick_1ms` entram sem nenhuma mudança e são usados pelas
  quatro zonas. `zona1` e `zona3` ganharam só duas coisas: o laço de presença do RJ45 (vira falha F) e a
  saída `pronta` (a central só arma com as zonas em repouso). O `Display` dele virou a base do
  `display_alarme` de 4 zonas.
- **Rafael:** o driver do HC-SR04 virou o bloco `ultrassom` (mesma lógica, constantes em generics).
  Os tempos e polaridades dos sensores (reed com debounce de 20 ms e pull-up, microfone esticado por
  500 ms, FSR com debounce de 20 ms) foram para `zona2` e `zona4`.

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
