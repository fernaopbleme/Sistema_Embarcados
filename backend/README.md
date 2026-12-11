# Backend — a nuvem do alarme

Não há servidor próprio: tudo roda em serviços gratuitos que não pedem cartão.

```mermaid
flowchart LR
    ESP["ESP32"] <-->|MQTT/TLS| EMQX["EMQX Serverless"]
    EMQX -->|regra HTTP| IN["mqtt-entrada<br/>grava, avisa, IA de risco"]
    IN --> DB[("Supabase<br/>PostgreSQL")]
    IN --> NTFY["ntfy (push)"]
    DB -->|tempo real| APP["app"]
    APP -->|insere comando| DB
    DB -->|webhook| OUT["enviar-comando"]
    OUT -->|API /publish| EMQX
    APP -->|áudio| VOZ["voz-comando<br/>(Gemini)"]
    APP -->|treinar| IA["ia-risco"]
```

| Pasta | O que tem |
|---|---|
| `supabase/functions/mqtt-entrada` | recebe cada mensagem MQTT (regra do EMQX): grava estado, eventos e respostas; manda o push pelo ntfy; calcula o risco da IA e, se alto, cria um DISPARAR |
| `supabase/functions/enviar-comando` | chamada pelo webhook a cada comando novo: publica em `g4/cmd`; recusa se a ESP32 está offline ou o pedido tem mais de 60 s |
| `supabase/functions/voz-comando` | áudio do app → Gemini → comando validado (`{transcricao, acao, zona, confianca}`) |
| `supabase/functions/ia-risco` | treina a regressão logística com o histórico e grava os pesos em `ia_config` |
| `supabase/teste/` | testes das 4 funções com servidores falsos (`deno run -A teste/teste_funcoes.ts`) |
| `sql/` | esquema do banco, em ordem: `001_esquema`, `002_telegram`, `003_webhook_comandos`, `004_ia` |
| `simulador/` | central falsa e escuta: testam a nuvem e o app sem hardware |

Passo a passo para montar a nuvem do zero: [`supabase/README.md`](supabase/README.md).
Arquitetura e segurança: [`docs/arquitetura_software.md`](../docs/arquitetura_software.md). IA:
[`docs/ia.md`](../docs/ia.md).

## Testar sem hardware

`simulador/central_falsa.py` publica nos mesmos tópicos da ESP32 (`docs/topicos_mqtt.md`).

```bash
python3 -m venv .venv && source .venv/bin/activate     # só na primeira vez
pip install -r backend/simulador/requirements.txt
cp .env.example .env                                    # preencha MQTT_HOST, MQTT_USUARIO, MQTT_SENHA
python3 backend/simulador/central_falsa.py
```

Teclas: `a` arma, `d` desarma, `3` viola a zona 3, `3d` viola só com 1 sensor (degradado), `f2` liga ou
desliga uma falha na zona 2, `i4` isola a zona 4, `r` reconhece, `s` mostra o estado, `q` sai.

Num segundo terminal, a escuta mostra tudo que passa no broker ou manda um comando como o app:

```bash
python3 backend/simulador/escuta.py                  # tudo em g4/#
python3 backend/simulador/escuta.py --cmd DESARMAR   # manda um comando e mostra a resposta
```

## Onde olhar quando algo falha

| Sintoma | Onde olhar |
|---|---|
| site não atualiza | Supabase > Edge Functions > `mqtt-entrada` > Logs; EMQX > Data Integration > métricas da regra |
| comando não chega | Logs da `enviar-comando`; Monitor Serial da ESP32 |
| push não chega | Logs da `mqtt-entrada`: `ntfy recusou: 429` = cota diária do ntfy.sh; configure o segredo `NTFY_TOKEN` (conta grátis) |
| `401 segredo inválido` | o cabeçalho da regra do EMQX diferente do segredo `G4_SEGREDO` |
