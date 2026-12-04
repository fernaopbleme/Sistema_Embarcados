# Nuvem sem servidor (EMQX + Supabase + GitHub Pages) — responsável: Fernão

A ponte (`backend/ponte/ponte.py`) precisa de um computador ligado o tempo todo. Esta versão faz o
mesmo trabalho **sem servidor nenhum**, só com serviços gratuitos que não pedem cartão:

```
ESP32 ──MQTT──> EMQX Serverless ──regra HTTP──> Edge Function mqtt-entrada ──> tabelas do Supabase ──Realtime──> app
                      ^                                                         │      └──> ntfy (push)
                      └──── API REST /publish <── Edge Function enviar-comando <─┘ (webhook no INSERT em comandos)
```

| Peça | Onde roda | Limite grátis |
|---|---|---|
| `functions/mqtt-entrada` | Supabase Edge Functions | 500 mil chamadas/mês |
| `functions/enviar-comando` | Supabase Edge Functions | (mesmo limite) |
| `functions/voz-comando`, `functions/ia-risco` | Supabase Edge Functions (IA, `docs/ia.md`) | (mesmo limite) |
| Transcrição e interpretação da voz | Gemini (Google AI Studio) | plano gratuito, sem cartão |
| Regra MQTT → HTTP | EMQX Serverless, Data Integration | 1 milhão de ações/mês |
| App web | GitHub Pages (`.github/workflows/app-web.yml`) | repositório público |

As funções repetem a lógica da ponte: mesmos textos de aviso, dedup de eventos repetidos (QoS 1),
comando com mais de 60 s descartado. Uma melhora: se a ESP32 está offline, o EMQX avisa que ninguém
assina `g4/cmd` e o comando já volta para o app como **"recusado: central sem conexão"**.

> **Use a ponte OU as funções, nunca as duas juntas**: cada aviso chegaria duas vezes.
> A ponte continua útil para testar no Mac sem mexer na nuvem.

---

## 1. Gerar o segredo compartilhado

No Terminal do Mac: `openssl rand -hex 24`. Guarde o resultado: ele vai em 3 lugares (segredo das
funções, cabeçalho no EMQX e cabeçalho no webhook). Não coloque no GitHub nem no chat.

## 2. Chave da API do EMQX

EMQX Cloud > seu deployment > **Overview** > **Deployment API Key** > **+ New API Key**.
Copie o **App ID** e o **App Secret** (o secret só aparece uma vez). Na mesma página está o endereço
da API, algo como `https://xxxx.ala.us-east-1.emqxsl.com:8443/api/v5`.

## 3. Criar as duas funções no Supabase

Supabase > **Edge Functions** > **Deploy a new function** > **Via Editor**:

1. Nome `mqtt-entrada`; apague o exemplo e cole `functions/mqtt-entrada/index.ts` inteiro; **Deploy**.
2. Repita com o nome `enviar-comando` e o arquivo `functions/enviar-comando/index.ts`.
3. Em cada função > **Details/Settings**: desligue **Enforce JWT verification** (ou "Verify JWT")
   e salve. Quem protege é o cabeçalho `x-g4-segredo`, porque o EMQX não tem login do Supabase.

## 4. Segredos das funções

Supabase > **Edge Functions** > **Secrets** > adicione:

| Nome | Valor |
|---|---|
| `G4_SEGREDO` | o texto do passo 1 |
| `NTFY_TOPICO` | o mesmo do `.env` |
| `NTFY_TOKEN` | token de uma conta grátis do ntfy.sh (ver abaixo) |
| `EMQX_API` | endereço da API do passo 2 (termina em `/api/v5`) |
| `EMQX_APP_ID` | App ID do passo 2 |
| `EMQX_APP_SECRET` | App Secret do passo 2 |

`SUPABASE_URL` e `SUPABASE_SERVICE_ROLE_KEY` o Supabase já entrega às funções sozinho.

**Por que o `NTFY_TOKEN`:** sem login, o ntfy.sh conta o limite diário de mensagens por IP. As Edge
Functions saem por IPs divididos com muitos outros projetos, então o limite já chega estourado (erro
`429 daily message quota reached` no log). Com uma conta grátis o limite passa a ser só seu:
ntfy.sh > **Sign up** (sem cartão) > **Account** > **Access tokens** > **Create access token**.

## 5. Regra no EMQX (MQTT → mqtt-entrada)

EMQX Cloud > deployment > **Data Integration**:

1. **HTTP Server** > novo conector:
   - URL: `https://ID-DO-PROJETO.supabase.co/functions/v1/mqtt-entrada`
   - Method: `POST`
   - Headers: `content-type: application/json` e `x-g4-segredo: <texto do passo 1>`
2. **Nova regra** usando esse conector, com o SQL:
   ```sql
   SELECT topic, payload
   FROM "g4/esp/status", "g4/central/estado", "g4/zona/+/estado", "g4/evento", "g4/cmd/resposta"
   ```
3. Na ação: Method `POST`, Body `${.}` (manda `{"topic": ..., "payload": ...}`). Salve.

## 6. Gatilho no banco (comandos → enviar-comando)

O painel novo do Supabase nem sempre mostra "Database Webhooks", então o gatilho é feito em SQL
(`backend/sql/003_webhook_comandos.sql`). No **SQL Editor**:

1. Guarde o segredo no Vault (uma vez; não salve no GitHub):
   `select vault.create_secret('COLE-AQUI-O-G4_SEGREDO', 'g4_segredo');`
2. Cole e rode o arquivo `003_webhook_comandos.sql` inteiro.

As chamadas aparecem em `select * from net._http_response order by created desc limit 5;`.

## 7. Testar (sem hardware)

1. **Pare a ponte** no Mac (Ctrl+C).
2. Rode o simulador: `python3 backend/simulador/central_falsa.py`.
3. Teclas `a` e `3`: a tabela `estado_atual` muda no Supabase e o celular recebe "Zona 3 violada" pelo ntfy.
4. No app, toque em **Desarmar**: o simulador mostra o comando chegando e o app mostra "aceito".
5. Feche o simulador e toque em **Armar** de novo: o app deve mostrar "recusado: central sem conexão".

Onde olhar se algo falhar: Supabase > Edge Functions > (função) > **Logs**; EMQX > Data Integration >
(regra) > métricas de sucesso e falha. `401 segredo inválido` = cabeçalho diferente do `G4_SEGREDO`.

## 8. App web no GitHub Pages

1. GitHub > repositório > **Settings > Pages** > Source: **GitHub Actions**.
2. **Settings > Secrets and variables > Actions** > *New repository secret*: `SUPABASE_URL` e
   `SUPABASE_ANON_KEY` (os mesmos do `app/config.json`).
3. Aba **Actions** > *App web (GitHub Pages)* > **Run workflow**. Depois disso, ele roda sozinho a cada
   mudança em `projeto_G4/app` na main.

Endereço: **https://fernaopbleme.github.io/Sistema_Embarcados/**. A chave `anon` fica visível no site,
como em todo app Supabase. Ela é pública de propósito: sem login, o RLS não deixa ler nem gravar nada.

## 9. IA: voz e risco de invasão (`docs/ia.md`)

1. **Banco**: SQL Editor > rode `backend/sql/004_ia.sql` inteiro. Pode rodar de novo sem erro.
2. **Chave do Gemini**: em aistudio.google.com, entre com a conta Google e clique em **Get API key** >
   **Create API key**. Não pede cartão. Guarde a chave no `.env` como `GEMINI_API_KEY=...`.
3. **Segredos**: em Edge Functions > Secrets, adicione `GEMINI_API_KEY`. O `GEMINI_MODELO` é opcional
   (opcional: um ou mais modelos separados por vírgula; sem ele a função usa os flash-lite e depois os flash).
4. **Funções novas**, pelo mesmo caminho das outras (Via Editor, nome exato, JWT desligado):
   `voz-comando` e `ia-risco`. As duas conferem o login do morador sozinhas.
5. **Atualize** o código da `mqtt-entrada` (agora calcula o risco) e da `enviar-comando` (manda zona e origem).
6. **Teste** com o simulador ligado:
   - no app, "Falar um comando" > "desligar a zona 1" > Confirmar: o simulador mostra `ISOLAR zona 1`;
   - arme, tecle `3` no simulador de madrugada (ou baixe o limiar para 60%): o celular recebe
     "IA: …% de chance de invasão, alarme antecipado" e a central vai direto para ALARME;
   - no Histórico, marque violações e toque em "Treinar a IA".

## Testes locais das funções

`deno run -A teste/teste_funcoes.ts` (desta pasta) sobe servidores falsos (`teste/falso.py`) e testa as
4 funções, inclusive a IA. Os mesmos testes rodam no GitHub a cada pull request (`.github/workflows/ci.yml`).


`deno check functions/*/index.ts` confere os tipos. As duas funções foram testadas com um PostgREST,
EMQX e ntfy falsos. Cenários de `mqtt-entrada`:
- estado e evento gravados;
- evento repetido não avisa de novo;
- ESP offline/online avisa só quando muda;
- mensagem malformada é ignorada com 200, para o EMQX não repetir;
- segredo errado dá 401.

Cenários de `enviar-comando`:
- comando publicado e `enviado_em` marcado;
- ESP offline é recusado;
- broker com erro é recusado;
- comando com mais de 60 s expira;
- UPDATE é ignorado;
- segredo errado dá 401.
