-- 001_esquema.sql — G4
-- Banco do sistema de alarme no Supabase (PostgreSQL).
-- Como usar: Supabase > SQL Editor > New query > cole este arquivo inteiro > Run.
--
-- Quem escreve o quê:
--   backend (chave service_role, ignora RLS) -> estado_atual, eventos, respostas dos comandos
--   app Flutter (usuário logado, RLS)         -> só lê, e só pode CRIAR comandos

-- ------------------------------------------------------------------ perfis
-- Um perfil por usuário do Supabase Auth (morador da casa).
create table public.perfis (
  id               uuid primary key references auth.users(id) on delete cascade,
  nome             text not null,
  telegram_chat_id bigint,                 -- preenchido quando o morador liga o bot do Telegram
  criado_em        timestamptz not null default now()
);

-- Cria o perfil automaticamente quando um usuário é criado no Auth.
create function public.novo_usuario() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.perfis (id, nome)
  values (new.id, coalesce(new.raw_user_meta_data->>'nome', split_part(new.email, '@', 1)));
  return new;
end $$;

create trigger ao_criar_usuario
  after insert on auth.users
  for each row execute function public.novo_usuario();

-- ------------------------------------------------------------------ estado_atual
-- Última foto de cada tópico retido do MQTT. O app lê isto ao abrir.
-- chave: 'central', 'zona/1' .. 'zona/4', 'esp'
create table public.estado_atual (
  chave         text primary key,
  dados         jsonb not null,
  ts            timestamptz not null,       -- horário que veio na mensagem
  atualizado_em timestamptz not null default now()
);

-- ------------------------------------------------------------------ eventos
-- Histórico (tópico g4/evento). O id é o mesmo do MQTT: com QoS 1 a mesma
-- mensagem pode chegar duas vezes, e a chave primária impede duplicar.
create table public.eventos (
  id          uuid primary key,
  tipo        text not null,
  zona        smallint check (zona between 1 and 4),
  detalhe     text not null default '',
  origem      text not null default 'central',
  ts          timestamptz not null,
  recebido_em timestamptz not null default now(),
  ia_classe   text check (ia_classe in ('real', 'provavel_falso')),   -- preenchido pela IA
  ia_score    real
);
create index eventos_ts_idx   on public.eventos (ts desc);
create index eventos_zona_idx on public.eventos (zona, ts desc);

-- ------------------------------------------------------------------ comandos
-- O app insere uma linha; o backend publica em g4/cmd e grava a resposta.
create table public.comandos (
  id            uuid primary key default gen_random_uuid(),
  cmd           text not null check (cmd in ('ARMAR', 'DESARMAR', 'RECONHECER')),
  usuario       uuid not null default auth.uid() references auth.users(id),
  criado_em     timestamptz not null default now(),
  enviado_em    timestamptz,               -- quando o backend publicou no MQTT
  ok            boolean,                   -- resposta da central
  motivo        text,
  respondido_em timestamptz
);
create index comandos_pendentes_idx on public.comandos (criado_em) where enviado_em is null;

-- ------------------------------------------------------------------ segurança (RLS)
-- Sem política = proibido. Usuário logado só lê; o único INSERT permitido é
-- um comando novo, em nome dele mesmo, sem resposta preenchida.
alter table public.perfis       enable row level security;
alter table public.estado_atual enable row level security;
alter table public.eventos      enable row level security;
alter table public.comandos     enable row level security;

create policy "moradores leem perfis"   on public.perfis       for select to authenticated using (true);
create policy "morador edita o seu"     on public.perfis       for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());
create policy "moradores leem estado"   on public.estado_atual for select to authenticated using (true);
create policy "moradores leem eventos"  on public.eventos      for select to authenticated using (true);
create policy "moradores leem comandos" on public.comandos     for select to authenticated using (true);
create policy "morador cria comando"    on public.comandos     for insert to authenticated
  with check (usuario = auth.uid() and enviado_em is null and ok is null
              and motivo is null and respondido_em is null);

-- ------------------------------------------------------------------ tempo real
-- O app Flutter recebe mudanças destas tabelas na hora (Supabase Realtime).
alter publication supabase_realtime add table public.estado_atual, public.eventos, public.comandos;
