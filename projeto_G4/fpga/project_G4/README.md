# project_G4: a FPGA que está na placa

É o block design do Léo e do Rafael (Vivado 2018.2), que passou 30/30 na Basys. A ESP32 fala com ele pela
ponte `esp32/ponte_nuvem_g4`. O `fpga/src` (central_g4_top) é a outra versão, que não está em uso.

| Pasta | O que tem |
|---|---|
| `src/` | os módulos do block design (`tick_1ms`, `condiciona_sensor`, `mef_zona`, `zona1..4`, `Display`, iguais aos do projeto), a **`mef_central` v2** e o **`top_g4`**, o block design escrito em VHDL |
| `constraints/pino_teste2.xdc` | pinos em uso: um Pmod por zona (tabela abaixo) e a ESP no JB/JC |
| `vivado/criar_projeto_g4.tcl` | **cria o projeto completo e gera o bitstream**, sem block design |
| `vivado/add_fios_esp.tcl` | só para quem continuar no project_G4 antigo: cria as portas `esp_armada` (JC9) e `esp_disparo` (JC10) |
| JXADC2 (L3) | relé da cerca (`rele_cerca`, = LD10): 1 kΩ até a base de um NPN 2N2222 (10 kΩ da base ao GND, emissor no GND, coletor no IN do módulo de relé). 3,3 V no disparo: o relé liga os 12 V da protoboard do 555, e a cerca, o LED e o buzzer pulsam juntos |
| JXADC1 (J3), JXADC3 (M2) | sirene (`sirene_en`, = LD8) e estrobo (`estrobo_en`, = LD9), livres: também 3,3 V no disparo |
| JXADC5 | GND comum com o negativo da fonte de 12 V (os 12 V nunca vão para a Basys) |
| `sim/tb_ponte.vhd` | uma ESP de mentira conversando com o `top_g4` (19 verificações) |

## Projeto completo (recomendado)

Vivado > **Tools > Run Tcl Script…** > `vivado/criar_projeto_g4.tcl`. O script cria o projeto em
`Sistema_Embarcados-main/vivado_g4` e já manda gerar o bitstream. No fim: **Open Hardware Manager > Program
Device**.

O `top_g4` liga os módulos como o block design: `al_z`/`deg_z` com a zona 1 no bit 0, `esp_armada = seg_out`,
`esp_disparo = sirene` e `esp_modo_deg` = OU dos DEG. Ele traz duas coisas a mais: um sincronizador nas chaves
e outro no reset. Os parâmetros das zonas são os padrões dos módulos. Se no block design algum bloco teve
parâmetro trocado (duplo clique no bloco), troque o mesmo generic no `top_g4`.

## O que a mef_central v2 muda

Mesmas portas da versão anterior. Só o lado dos comandos da ESP32 mudou:

| JB2 | JB3 | Comando |
|---|---|---|
| 1 | 0 | ARMAR: aceito se nenhuma zona **habilitada** estiver com DEG (zona desligada na chave não bloqueia mais) |
| 0 | 1 | DESARMAR; com a central já desarmada, vale como RECONHECER (limpa o DEG retido) |
| 1 | 1 | DISPARAR (pânico por voz e contramedida da IA): vai direto para DISPARO |

A FPGA espera de 2 a 3 ms as linhas assentarem antes de ler. ARMAR com a central já armada responde OK e não
mexe no estado. O ACK do barramento de zonas passou por um sincronizador.

## Alternativa: trocar só a mef_central no project_G4 antigo

1. No block design, veja se existem as portas `esp_armada` e `esp_disparo`. Se não existirem, rode
   `source .../add_fios_esp.tcl` no Tcl Console.
2. Abra `mef_central.vhd` (aba Sources), apague tudo e cole o conteúdo de `src/mef_central.vhd`. Salve.
3. Na faixa amarela do block design, clique em **Refresh Changed Modules**. Depois, **Generate Bitstream**.

## Simulação

```bash
for f in src/tick_1ms.vhd src/condiciona_sensor.vhd src/mef_zona.vhd src/zona1.vhd src/zona2.vhd \
         src/zona3.vhd src/zona4.vhd src/mef_central.vhd src/Display.vhd src/top_g4.vhd sim/tb_ponte.vhd; do
  ghdl -a --std=93c $f
done
ghdl -e --std=93c tb_ponte && ghdl -r --std=93c tb_ponte --stop-time=100ms
```

Deve terminar com `FIM: 0 erro(s)`. O CI roda isso em todo pull request.

## Sensores: um Pmod por zona

Cada cabo de zona vai num Pmod só e usa o VCC (3,3 V) e o GND desse Pmod. PIR e HC-SR04 vão no 5 V (VIN da ESP).

| Zona | Pmod | Sinais | Alimentação |
|---|---|---|---|
| 1 | JA (fileira de cima) | JA1 = PIR, JA2 = vibração | JA6 = 3,3 V, JA5 e JA11 = GND |
| 2 | JC | JC1 = microfone, JC10 = reed (pull-up interno, fecha para o GND) | JC6 = 3,3 V, JC5 e JC11 = GND |
| 3 | JXADC (fileira de baixo) | JXADC7 = toque, JXADC8 = receptor do laser | JXADC12 = 3,3 V, JXADC11 = GND |
| 4 | JB | JB1 = trig, JB4 = força, JB8 = echo (com divisor 1k/2k) | JB6 = 3,3 V, JB11 = GND |

Mudanças na interface com a ESP: o disparo (GPIO14) saiu do JC10 para o JXADC4. O DEG geral (GPIO5, opcional) saiu do JB8 para o JA9. `esp_heartbeat` (JA7) e `esp_rst_en` (JA8) continuam sem fio.

