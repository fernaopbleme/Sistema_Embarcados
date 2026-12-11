# Central de alarme de 4 zonas — Grupo G4

Projeto Final de Sistemas Embarcados (Mackenzie, prof. Newton Licciardi), apresentado em 10/12/2026.

Uma casa em maquete, dividida em 4 zonas com 2 sensores cada. **A FPGA (Basys 3) decide o alarme sozinha**,
sem depender de internet. Uma ESP32 leva o estado para a nuvem e traz os comandos; o site permite armar,
desarmar e acompanhar a casa em tempo real, por botão ou por voz, e uma IA estima o risco de cada invasão.

Site do app: **https://fernaopbleme.github.io/Sistema_Embarcados/**

## Como funciona

```mermaid
flowchart LR
    subgraph casa["Na casa (funciona sem internet)"]
        S["8 sensores<br/>4 zonas"] --> F["Basys 3 (FPGA)<br/>confirma, conta o atraso, dispara"]
        F --> A["Relé: cerca pulsada<br/>(555), LED e buzzer"]
        F <-->|fios 3,3 V| E["ESP32<br/>ponte"]
    end
    subgraph nuvem["Na nuvem (ver e operar de longe)"]
        E <-->|MQTT com TLS| M["EMQX<br/>broker"]
        M <--> SB["Supabase<br/>banco, funções, IA"]
        SB <--> APP["Site / app<br/>Flutter"]
        SB --> N["ntfy<br/>push no celular"]
        SB <--> G["Gemini<br/>voz → comando"]
    end
```

1. Um sensor muda; a zona espera o segundo sensor confirmar (2 sensores = alarme normal, 1 = degradado).
2. Com a central armada, a FPGA conta o atraso de entrada (0, 5, 15 ou 120 s) e dispara.
3. No disparo, liga o relé da cerca (com LED e buzzer) e as saídas de sirene e estrobo; o display mostra **U**.
4. A ESP32 lê as 4 zonas pelos fios e publica na nuvem; o site atualiza e o celular recebe o aviso.
5. O comando volta pelo caminho inverso: site → banco → broker → ESP32 → FPGA.

## Zonas e sensores

| Zona | Cômodo | Sensor A | Sensor B | Pmod |
|---|---|---|---|---|
| Z1 | noroeste | PIR HC-SR501 | Vibração SW-420 | JA |
| Z2 | nordeste | Microfone KY-038 | Reed + ímã | JC |
| Z3 | sudoeste | Toque capacitivo TTP223 | Barreira óptica (laser + LDR) | JXADC |
| Z4 | sudeste | Força FSR402 | Ultrassom HC-SR04 | JB |

## Estrutura do repositório

| Pasta | O que tem |
|---|---|
| [`fpga/`](fpga/) | VHDL da central (`top_g4` e blocos), testbench, pinos (`.xdc`) e o script que cria o projeto do Vivado |
| [`esp32/`](esp32/) | Firmware da ponte FPGA ↔ nuvem, scripts para gerar o `secrets.h` e o `.bin`, sketch de teste |
| [`backend/`](backend/) | Edge Functions do Supabase (entrada MQTT, comandos, voz, IA), SQL do banco e simulador da casa |
| [`app/`](app/) | App Flutter (web e Android): painel das zonas, comandos, voz, histórico |
| [`maquete/`](maquete/) | Modelo OpenSCAD paramétrico, STLs e guia de impressão e montagem |
| [`docs/`](docs/) | Arquitetura, protocolo FPGA ↔ ESP32, tópicos MQTT, IA, montagem elétrica, operação e testes |
| [`historico/`](historico/) | Trabalho individual de cada integrante e arquivos de aula (referência, não entram no projeto) |
| `.github/workflows/` | Testes automáticos (FPGA, ESP32, funções, app) e publicação do site |

## Começo rápido

| Quero… | Faça | Detalhes |
|---|---|---|
| Gravar a FPGA | Vivado > Tools > Run Tcl Script > `fpga/vivado/criar_projeto_g4.tcl`, depois Program Device | [`fpga/README.md`](fpga/README.md) |
| Gravar a ESP32 | `cp .env.example .env`, preencha, `python3 esp32/gerar_secrets.py`, abra `esp32/ponte_nuvem_g4/ponte_nuvem_g4.ino` no Arduino IDE | [`esp32/README.md`](esp32/README.md) |
| Montar a nuvem | Supabase + EMQX + segredos, passo a passo | [`backend/supabase/README.md`](backend/supabase/README.md) |
| Testar sem hardware | `python3 backend/simulador/central_falsa.py` | [`backend/README.md`](backend/README.md) |
| Ligar os fios | Tabela por zona, ESP32 e cerca | [`docs/montagem_eletrica.md`](docs/montagem_eletrica.md) |
| Operar e testar a placa | Chaves, botões, display e roteiro de teste | [`docs/operacao_e_testes.md`](docs/operacao_e_testes.md) |
| Imprimir a maquete | Lista de peças e montagem | [`maquete/README.md`](maquete/README.md) |

Segredos (senhas de Wi-Fi e MQTT, chaves do Supabase, do Gemini e do ntfy) **nunca** vão para o Git:
ficam no `.env`, no `secrets.h` e nos Secrets do Supabase e do GitHub. O `.gitignore` já cobre esses arquivos.

## Equipe

| Integrante | Responsável por |
|---|---|
| Leonardo | Zonas 1 e 3 na FPGA (`mef_zona`, `condiciona_sensor`, `Display`) |
| Rafael Ohara | Zonas 2 e 4 na FPGA (ultrassom, reed, força) |
| Leonardo e Rafael | Integração das zonas no block design, cerca e estrobo |
| Fernão | Firmware da ESP32, `mef_central` v2 (comandos da ESP32), nuvem (EMQX, Supabase), app, IA e maquete 3D |

## Versões

A versão exatamente como foi apresentada (com as pastas antigas e as versões descartadas) está na tag
[`apresentacao-2026-12-10`](https://github.com/fernaopbleme/Sistema_Embarcados/tree/apresentacao-2026-12-10).
A `main` guarda só o que roda hoje.
