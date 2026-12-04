# project_G4: a FPGA que está na placa

É o block design do Léo e do Rafael (Vivado 2018.2), que passou 30/30 na Basys. A ESP32 fala com ele pela
ponte `esp32/ponte_nuvem_g4`. O `fpga/src` (central_g4_top) é a outra versão, que não está em uso.

| Pasta | O que tem |
|---|---|
| `src/` | as fontes dos módulos do block design: `tick_1ms`, `condiciona_sensor`, `mef_zona`, `zona1..4`, `Display` (iguais aos do projeto) e a **`mef_central` v2** |
| `constraints/pino_teste2.xdc` | pinos em uso, com os sensores no JA e a ESP no JB/JC |
| `vivado/add_fios_esp.tcl` | cria as portas `esp_armada` (JC9) e `esp_disparo` (JC10) no block design |
| `sim/` | cópia do block design para simulação (`top_sim`) e uma ESP de mentira (`tb_ponte`) |

## O que a mef_central v2 muda

Mesmas portas da versão anterior. Só o lado dos comandos da ESP32 mudou:

| JB2 | JB3 | Comando |
|---|---|---|
| 1 | 0 | ARMAR: aceito se nenhuma zona **habilitada** estiver com DEG (zona desligada na chave não bloqueia mais) |
| 0 | 1 | DESARMAR; com a central já desarmada, vale como RECONHECER (limpa o DEG retido) |
| 1 | 1 | DISPARAR (pânico por voz e contramedida da IA): vai direto para DISPARO |

A FPGA espera de 2 a 3 ms as linhas assentarem antes de ler. ARMAR com a central já armada responde OK e não
mexe no estado. O ACK do barramento de zonas passou por um sincronizador.

## Trocar no Vivado

1. No block design, veja se existem as portas `esp_armada` e `esp_disparo`. Se não existirem, rode
   `source .../add_fios_esp.tcl` no Tcl Console.
2. Abra `mef_central.vhd` (aba Sources), apague tudo e cole o conteúdo de `src/mef_central.vhd`. Salve.
3. Na faixa amarela do block design, clique em **Refresh Changed Modules**. Depois, **Generate Bitstream**.

## Simulação

```bash
for f in src/tick_1ms.vhd src/condiciona_sensor.vhd src/mef_zona.vhd src/zona1.vhd src/zona2.vhd \
         src/zona3.vhd src/zona4.vhd src/mef_central.vhd src/Display.vhd sim/top_sim.vhd sim/tb_ponte.vhd; do
  ghdl -a --std=93c $f
done
ghdl -e --std=93c tb_ponte && ghdl -r --std=93c tb_ponte --stop-time=100ms
```

Deve terminar com `FIM: 0 erro(s)`. O CI roda isso em todo pull request.
