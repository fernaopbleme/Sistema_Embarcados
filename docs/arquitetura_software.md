# Arquitetura do software (responsável: Fernão)

```
ESP32 ──MQTT/TLS──> EMQX Cloud ──regra HTTP──> Edge Function mqtt-entrada ──> Supabase (PostgreSQL + Auth + Realtime)
                        ▲                              └──> ntfy (push)            │            ▲
                        └── API /publish <── Edge Function enviar-comando <─webhook┘            │ login + tempo real
                                                                              app Flutter (GitHub Pages + Android)
```

Sem servidor próprio: tudo grátis e sem cartão (passo a passo em `backend/supabase/README.md`).

| Parte | Tecnologia | O que faz |
|---|---|---|
| Broker | EMQX Cloud Serverless | Entrega as mensagens MQTT (tópicos em `docs/topicos_mqtt.md`) |
| Backend | Supabase Edge Functions (TypeScript) | `mqtt-entrada` grava estado, eventos e respostas e manda os avisos; `enviar-comando` publica em `g4/cmd` cada comando novo da tabela `comandos`; `voz-comando` e `ia-risco` (IA) |
| Testes sem hardware | Python (`backend/simulador/`) | Central falsa e escuta, nos mesmos tópicos da ESP32 |
| Banco | Supabase | Histórico, estado atual, comandos, usuários (`backend/sql/001_esquema.sql`) |
| App | Flutter | Login, estado das 4 zonas em tempo real, histórico, armar/desarmar |
| 2º canal | ntfy (push) | "Zona 3 violada" no celular, mesmo com o app fechado. O bot do Telegram continua no código como opcional |

**Por que o app não fala direto com o broker:** tudo que roda no navegador pode ser lido. Se o app tivesse a senha
do MQTT, qualquer pessoa poderia armar e desarmar a casa. O app só tem a chave pública do Supabase (`anon`), e o
banco, com RLS, só deixa usuário logado ler e criar comandos. A chave da API do EMQX e a chave `service_role` ficam
só no backend (segredos das Edge Functions).

**Por que comandos passam pelo banco:** cada comando fica registrado com quem pediu, quando, e a resposta
da central (`ok`/`motivo`). Isso é o histórico de auditoria que aparece no app.

## Como chegamos aqui
1. Supabase: projeto, SQL e usuários.
2. Uma ponte em Python no computador (MQTT ↔ Supabase), para validar o caminho dos dados.
3. App Flutter: login, painel das zonas, histórico e botões.
4. Avisos no celular pelo ntfy (o Telegram ficou opcional: a criação de conta por SMS não funcionou).
5. Backend na nuvem: Edge Functions + regra do EMQX + app no GitHub Pages. A ponte em Python foi
   aposentada (a Azure for Students ficou sem crédito e o computador não precisa mais ficar ligado).
6. IA: comando por voz (Gemini) e risco de invasão com contramedida automática (regressão logística).
   Detalhes em `docs/ia.md`.
