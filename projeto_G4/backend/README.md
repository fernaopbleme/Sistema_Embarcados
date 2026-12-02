# Backend — responsável: Fernão

## Central falsa (simulador da ESP32 + FPGA)

Publica nos mesmos tópicos da ESP32 real (`docs/topicos_mqtt.md`), para testar a nuvem, o banco e o app sem hardware.

```bash
cd ~/Downloads/EMBARCADOS/projeto_G4
python3 -m venv .venv                 # só na primeira vez
source .venv/bin/activate
pip install -r backend/simulador/requirements.txt
cp .env.example .env                  # só na primeira vez; depois edite o .env
python3 backend/simulador/central_falsa.py
```

Comandos: `a` arma, `d` desarma, `3` viola a zona 3, `3d` viola só com 1 sensor (degradado),
`f2` liga ou desliga uma falha na zona 2, `i4` isola a zona 4, `r` reconhece, `s` mostra o estado, `q` sai.

## Escuta (ver as mensagens e mandar comandos como o app)

Num segundo Terminal (com `source .venv/bin/activate`):

```bash
python3 backend/simulador/escuta.py                  # mostra tudo que passa em g4/#
python3 backend/simulador/escuta.py --cmd DESARMAR   # manda um comando e mostra a resposta
```

## Na nuvem: `supabase/` (sem servidor)

O backend de produção são duas Edge Functions do Supabase ligadas a uma regra do EMQX.
Passo a passo em [`supabase/README.md`](supabase/README.md). Enquanto elas estiverem ligadas,
**não rode a ponte**, senão os avisos chegam em dobro.

## Ponte MQTT <-> Supabase (`ponte/ponte.py`) — versão local

Mesma lógica das funções, rodando no Mac (útil para testar sem mexer na nuvem): grava estado e eventos no Supabase e leva os comandos do app até a central.
Precisa de `SUPABASE_URL` e `SUPABASE_SERVICE_KEY` no `.env`.

```bash
pip install -r backend/ponte/requirements.txt   # só na primeira vez
python3 backend/ponte/ponte.py
```

Comandos com mais de 60 s sem envio (backend fora do ar) são descartados como "expirado", para a casa
não armar ou desarmar horas depois do pedido.

## Bot do Telegram (`ponte/telegram.py`)

Roda dentro da ponte quando `TELEGRAM_TOKEN` está no `.env`. Avisa todos os moradores ligados quando há
zona violada, alarme, falha ou a central fica sem internet. `/status` mostra o estado da casa.
O morador liga o Telegram pelo botão do app (link de uso único; `backend/sql/002_telegram.sql`).

## Avisos no celular pelo ntfy (`ponte/ntfy.py`)

2º canal de aviso, sem conta e sem telefone. Liga quando `NTFY_TOPICO` está no `.env`.
Cada morador instala o app **ntfy** (Play Store / App Store), toca em **+** e assina o mesmo nome de tópico
do `.env`. Zona violada e alarme chegam com prioridade máxima (toca mesmo no modo silencioso, se o
celular permitir); falha e "central sem internet" com prioridade alta.
O nome do tópico funciona como senha: longo, aleatório e só no `.env`.
