# Central de alarme de 4 zonas — Grupo G4

Projeto Final de Sistemas Embarcados (Mackenzie, prof. Newton Licciardi).
Casa com 4 zonas, central determinística em FPGA (Basys 3), ESP32 com MQTT/TLS, nuvem, app e agente.

## Integrantes e responsabilidades

| Pessoa | Nome | Foco |
|---|---|---|
| A | _(preencher)_ | MEFs, Block Design, XDC, testbenches |
| B | _(preencher)_ | Sensores, placa de interface, potência, maquete |
| C | Fernão | Firmware da ESP32, nuvem (EMQX), banco, backend e webapp |

Todos precisam dominar o sistema inteiro para a arguição.

## Sensores do G4 (pares reservados)

| Zona | Cômodo | Sensor 1 | Sensor 2 |
|---|---|---|---|
| Z1 | noroeste | PIR HC-SR501 | Vibração SW-420 |
| Z2 | nordeste | Microfone KY-038 | Reed + ímã |
| Z3 | sudoeste | Capacitivo TTP223 | Barreira óptica (emissor + receptor) |
| Z4 | sudeste | Força FSR402 | Ultrassom HC-SR04 |

Contramedidas: buzzer, estrobo de 10 W (555) e cerca (interface isolada, baixa tensão).

## Estrutura

```
fpga/          VHDL, testbenches, XDC e Block Design exportado em Tcl
  src/           fontes VHDL do grupo
  sim/           testbenches
  base_professor/ arquivos originais da aula (não editar)
  constraints/   arquivos .xdc
  bd/            Block Design exportado (write_bd_tcl)
esp32/         firmware (segredos em secrets.h, fora do Git)
backend/       coletor MQTT -> Supabase, SQL do banco, estatísticas
app/           webapp (painel, comandos, agente)
maquete/       modelo OpenSCAD, STLs e guia de montagem
docs/          relatório, figuras, Canvas, lista de compras
testes/        roteiros e medições dos ensaios
```

## Como trabalhar com o Vivado sem sujar o repositório

O projeto do Vivado (`.xpr` e pastas geradas) fica **fora** deste repositório, ou é ignorado pelo `.gitignore`.
No repositório entram só os fontes e o Block Design exportado:

- No Vivado, adicione os arquivos de `fpga/src` com *Add Sources* (desmarque "Copy sources into project").
- Depois de mexer no Block Design: `File > Export > Export Block Design...` e salve em `fpga/bd/`.

## Links

- Plano do projeto: https://claude.ai/artifact/DRxhg2Hnudwm2HR9bAmNE5
- Guia de impressão e montagem da maquete: https://claude.ai/artifact/XXU6q4dRyTbRtHwe1Mezp7
- Vídeo no YouTube: _(adicionar no fim)_
