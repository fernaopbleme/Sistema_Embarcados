# Arquitetura do software — G4 (responsável: Fernão)

```
ESP32 ──MQTT/TLS──> EMQX Cloud <──MQTT/TLS── backend (Python, Azure) ──> Supabase (PostgreSQL + Auth + Realtime)
                                                   │                          ▲
                                                   └──> ntfy (push no celular) │ login + tempo real
                                                                         app Flutter (web + Android)
```

| Parte | Tecnologia | O que faz |
|---|---|---|
| Broker | EMQX Cloud Serverless | Entrega as mensagens MQTT (tópicos em `docs/topicos_mqtt.md`) |
| Backend ("ponte") | Python na Azure for Students | Assina `g4/#` e grava em `estado_atual` e `eventos`; lê comandos novos da tabela `comandos` e publica em `g4/cmd`; avisa pelo Telegram; roda a IA |
| Banco | Supabase | Histórico, estado atual, comandos, usuários (`backend/sql/001_esquema.sql`) |
| App | Flutter | Login, estado das 4 zonas em tempo real, histórico, armar/desarmar |
| 2º canal | ntfy (push) | "Zona 3 violada" no celular, mesmo com o app fechado. Sem conta nem telefone. O bot do Telegram continua no código como opcional |

**Por que o app não fala direto com o broker:** tudo que roda no navegador pode ser lido. Se o app tivesse a senha
do MQTT, qualquer pessoa poderia armar e desarmar a casa. O app só tem a chave pública do Supabase (`anon`), e o
banco, com RLS, só deixa usuário logado ler e criar comandos. A senha do MQTT e a chave `service_role` ficam
só no backend.

**Por que comandos passam pelo banco:** cada comando fica registrado com quem pediu, quando, e a resposta
da central (`ok`/`motivo`). Isso é o histórico de auditoria que aparece no app.

## Ordem dos passos
1. Supabase: criar projeto, rodar o SQL, criar os usuários. ← agora
2. Backend local (no Mac): MQTT → Supabase e comandos Supabase → MQTT.
3. App Flutter: login, painel das zonas, histórico e botões.
4. Avisos no celular pelo ntfy (o Telegram ficou opcional: a criação de conta por SMS não funcionou).
5. Backend na Azure.
6. IA de redução de falso positivo.
