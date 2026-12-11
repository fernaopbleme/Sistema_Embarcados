-- 002_telegram.sql — G4
-- Vínculo seguro entre um morador e o chat do Telegram.
-- Como usar: Supabase > SQL Editor > New query > cole > Run (depois do 001).
--
-- Fluxo: o app grava um código aleatório em telegram_token e abre t.me/<bot>?start=<código>.
-- O bot recebe "/start <código>", acha o perfil com esse código, salva o chat e apaga o código.
-- Ninguém consegue receber os avisos da casa sem estar logado no app.

alter table public.perfis add column telegram_token text unique;

-- O código não pode ser lido por outros moradores: o app só lê as colunas abaixo.
-- (O UPDATE do próprio perfil continua permitido pela política "morador edita o seu".)
revoke select on public.perfis from authenticated, anon;
grant select (id, nome, telegram_chat_id, criado_em) on public.perfis to authenticated;
