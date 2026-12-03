-- 004_ia.sql — G4
-- IA do alarme: comandos novos (ISOLAR/REATIVAR zona, DISPARAR), comando por voz,
-- rótulo dos alarmes (invasão ou falso) e o modelo de risco.
-- Como usar: Supabase > SQL Editor > New query > cole este arquivo inteiro > Run.
-- Pode rodar de novo sem erro.

-- ------------------------------------------------------------------ comandos
-- zona: para ISOLAR e REATIVAR. origem: quem pediu (app = botão, voz = microfone, ia = modelo de risco).
alter table public.comandos add column if not exists zona   smallint check (zona between 1 and 4);
alter table public.comandos add column if not exists origem text not null default 'app';
alter table public.comandos add column if not exists detalhe text;          -- ex.: "risco 91%" ou a frase falada
alter table public.comandos alter column usuario drop not null;             -- a IA não é um usuário

alter table public.comandos drop constraint if exists comandos_cmd_check;
alter table public.comandos drop constraint if exists comandos_cmd_valido;
alter table public.comandos add constraint comandos_cmd_valido check (
  cmd in ('ARMAR', 'DESARMAR', 'RECONHECER', 'DISPARAR')
  or (cmd in ('ISOLAR', 'REATIVAR') and zona is not null));
alter table public.comandos drop constraint if exists comandos_origem_valida;
alter table public.comandos add constraint comandos_origem_valida check (origem in ('app', 'voz', 'ia'));

-- o app (usuário logado) cria comandos só em nome dele, pelo botão ou pela voz
drop policy if exists "morador cria comando" on public.comandos;
create policy "morador cria comando" on public.comandos for insert to authenticated
  with check (usuario = auth.uid() and origem in ('app', 'voz') and enviado_em is null
              and ok is null and motivo is null and respondido_em is null);

-- ------------------------------------------------------------------ rótulos dos alarmes
-- O morador marca no histórico se uma violação foi invasão de verdade ou alarme falso.
-- É com esses rótulos que o modelo de risco aprende.
alter table public.eventos add column if not exists rotulo       text check (rotulo in ('invasao', 'falso'));
alter table public.eventos add column if not exists rotulado_por uuid references auth.users(id);
alter table public.eventos add column if not exists rotulado_em  timestamptz;
alter table public.eventos add column if not exists ia_atributos jsonb;   -- o que o modelo viu (para treinar depois)

-- o app só pode mexer nessas três colunas, e só em violações
revoke update on public.eventos from authenticated;
grant update (rotulo, rotulado_por, rotulado_em) on public.eventos to authenticated;
drop policy if exists "morador rotula violacao" on public.eventos;
create policy "morador rotula violacao" on public.eventos for update to authenticated
  using (tipo = 'ZONA_VIOLADA')
  with check (tipo = 'ZONA_VIOLADA' and rotulado_por = auth.uid());

-- ------------------------------------------------------------------ configuração da IA
-- Uma linha só (id = 1). O app liga/desliga e ajusta o limiar; a função ia-risco grava o modelo.
create table if not exists public.ia_config (
  id          smallint primary key default 1 check (id = 1),
  ativa       boolean not null default true,     -- false: só calcula e mostra, não dispara
  limiar      real    not null default 0.8 check (limiar between 0.5 and 0.99),
  modelo      jsonb,                             -- pesos da regressão logística
  treinado_em timestamptz,
  metricas    jsonb                              -- amostras, acurácia, etc.
);
insert into public.ia_config (id) values (1) on conflict (id) do nothing;

alter table public.ia_config enable row level security;
drop policy if exists "moradores leem ia" on public.ia_config;
create policy "moradores leem ia" on public.ia_config for select to authenticated using (true);
revoke update on public.ia_config from authenticated;
grant update (ativa, limiar) on public.ia_config to authenticated;
drop policy if exists "moradores ajustam ia" on public.ia_config;
create policy "moradores ajustam ia" on public.ia_config for update to authenticated using (true) with check (true);

-- tempo real: o app vê o modelo novo e a chave liga/desliga na hora
do $$ begin
  alter publication supabase_realtime add table public.ia_config;
exception when duplicate_object then null; end $$;
