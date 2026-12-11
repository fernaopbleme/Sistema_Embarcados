# FPGA — a central de alarme (Basys 3)

A FPGA é quem decide o alarme. Ela lê os 8 sensores, confirma cada invasão com 2 sensores, conta o atraso
de entrada, aciona os atuadores e conversa com a ESP32 por fios. Tudo em VHDL-93 (Vivado 2018.2 ou mais
novo), num top em VHDL, sem block design.

| Pasta | O que tem |
|---|---|
| `src/` | os 10 módulos VHDL (tabela abaixo), todos comentados |
| `sim/tb_ponte.vhd` | testbench: uma ESP32 de mentira conversando com o `top_g4` (`FIM: 0 erro(s)`) |
| `constraints/pinos_g4.xdc` | pinos da placa: um Pmod por zona, atuadores no JXADC, ESP32 no JB/JC |
| `vivado/criar_projeto_g4.tcl` | cria o projeto do Vivado e gera o `.bit` e o `.bin` |

## Blocos

```mermaid
flowchart LR
    SW["chaves e botões"] --> SYNC["sincronizador<br/>(top_g4)"]
    SYNC --> C
    T["tick_1ms"] -.-> Z1 & Z2 & Z3 & Z4 & C
    SEN["sensores"] --> Z1["zona1<br/>PIR + vibração"] & Z2["zona2<br/>microfone + reed"] & Z3["zona3<br/>toque + laser"] & Z4["zona4<br/>força + ultrassom"]
    Z1 & Z2 & Z3 & Z4 -->|AL, DEG| C["mef_central"]
    C -->|armada, reconhecer| Z1 & Z2 & Z3 & Z4
    C --> D["Display"]
    C --> ACT["LEDs, sirene,<br/>estrobo, relé"]
    C <-->|REQ/ACK, comandos| ESP["ESP32"]
```

| Arquivo | O que faz |
|---|---|
| `top_g4.vhd` | liga os blocos aos pinos; sincroniza chaves e reset; define os parâmetros de cada zona (filtros, tempos, polaridade) |
| `tick_1ms.vhd` | pulso de 1 ms (100 MHz ÷ 100 000), base de todos os tempos |
| `condiciona_sensor.vhd` | por sensor: sincronizador de 2 flip-flops, inversão opcional, filtro, estiramento e detector de sensor travado |
| `mef_zona.vhd` | máquina de 6 estados de uma zona: ISOLADA, MONITORA, VIGIA, CONFIRMA, AL_NORMAL, AL_DEG |
| `zona1.vhd` … `zona4.vhd` | 2 condicionadores + 1 `mef_zona`; a `zona4` também gera o TRIG e mede o ECHO do HC-SR04 |
| `mef_central.vhd` | máquina de 4 estados (DESARMADA, ARMADA, ATRASO, DISPARO), comandos da ESP32, varredura das zonas |
| `Display.vhd` | 4 dígitos multiplexados: central (d/A/U), teste (t), zona, estado e ponto de falha |

O funcionamento de cada máquina e de cada chave está em [`docs/operacao_e_testes.md`](../docs/operacao_e_testes.md);
a conversa com a ESP32, em [`docs/protocolo_fpga_esp.md`](../docs/protocolo_fpga_esp.md).

## Gerar o bitstream

1. Baixe o repositório (Code > Download ZIP) e extraia num caminho curto, sem espaço nem acento
   (por exemplo `C:\g4`).
2. Vivado > **Tools > Run Tcl Script…** > `fpga/vivado/criar_projeto_g4.tcl`.
3. Espere "Bitstream Generation successfully completed" (5 a 15 min). O projeto fica em
   `<pasta do repositório>/vivado_g4`, fora do Git, e usa os arquivos de `fpga/src` sem copiar.

Os arquivos gerados ficam em `vivado_g4/g4_completo.runs/impl_1/`: `top_g4.bit` (gravar pelo cabo) e
`top_g4.bin` (gravar na flash).

## Gravar na placa

**Pelo cabo (some ao desligar):** Open Hardware Manager > Open Target > Auto Connect > Program Device >
`top_g4.bit`. O LED DONE acende e o display mostra **d**.

**Na flash (liga sozinha, sem computador):**

1. No Hardware Manager, botão direito em **xc7a35t_0** > **Add Configuration Memory Device**.
2. Escolha a flash da sua placa: **`mx25l3233f-spi-x1_x2_x4`** (Macronix) ou **`s25fl032p-spi-x1_x2_x4`**
   (Spansion). Se escolher a errada, o Vivado avisa qual detectou.
3. Programe com o **`top_g4.bin`** (Erase, Program e Verify marcados).
4. Passe o jumper **JP1** para **QSPI** e ligue a placa de novo (ou aperte PROG).

Depois de mudar o VHDL, grave a flash de novo: senão a placa liga com a versão antiga.

## Mudar a polaridade de um sensor

Cada zona tem um `G_INVERTE_*` no `top_g4.vhd`. Os valores atuais foram medidos na bancada:

| Sensor | Parâmetro | Valor | Por quê |
|---|---|---|---|
| Laser (Z3) | `G_INVERTE_OPT` | `false` | o módulo LDR dá 0 V com o laser chegando e 3,3 V com o feixe cortado |
| Força (Z4) | `G_INVERTE_F` | `true` | o D0 dá 3,1 V solto e 0,9 V apertado |
| Demais | `G_INVERTE_*` | `false` | saída em 1 = sensor ativo |

Para conferir um sensor: meça o pino da Basys com o multímetro em repouso e ativo. O código espera
**0 V em repouso e 3,3 V ativo**, depois da inversão.

## Pinos

| Zona | Pmod | Sinais | Alimentação |
|---|---|---|---|
| 1 | JA | JA1 = PIR, JA2 = vibração | JA6 = 3,3 V, JA5 e JA11 = GND (PIR no 5 V do VIN da ESP32) |
| 2 | JC | JC1 = microfone, JC10 = reed (pull-up interno, fecha para o GND) | JC6 = 3,3 V, JC5 e JC11 = GND |
| 3 | JXADC | JXADC7 = toque, JXADC8 = receptor do laser | JXADC12 = 3,3 V, JXADC11 = GND (emissor do laser no 5 V) |
| 4 | JB | JB1 = TRIG, JB4 = força, JB8 = ECHO (pelo divisor 1k/2k) | JB6 = 3,3 V, JB11 = GND (HC-SR04 no 5 V) |
| Atuadores | JXADC | JXADC2 = relé (cerca, LED e buzzer); JXADC1 = sirene e JXADC3 = estrobo, livres na montagem final | 3,3 V só em DISPARO; GND comum no JXADC5 |

Os pinos da ESP32 estão em [`docs/montagem_eletrica.md`](../docs/montagem_eletrica.md).

## Simulação

```bash
cd fpga
for f in src/tick_1ms.vhd src/condiciona_sensor.vhd src/mef_zona.vhd src/zona1.vhd src/zona2.vhd \
         src/zona3.vhd src/zona4.vhd src/mef_central.vhd src/Display.vhd src/top_g4.vhd sim/tb_ponte.vhd; do
  ghdl -a --std=93c $f
done
ghdl -e --std=93c tb_ponte && ghdl -r --std=93c tb_ponte --stop-time=100ms
```

Deve terminar com `FIM: 0 erro(s)`. No Vivado: Run Simulation > Run Behavioral Simulation. O CI roda a
mesma simulação em todo pull request. Com `G_SIMULACAO = true` (só no testbench), os tempos das zonas
ficam em milissegundos.
