-- 003_webhook_comandos.sql — G4
-- Cada comando novo que o app grava em public.comandos chama a Edge Function enviar-comando,
-- que publica em g4/cmd pelo EMQX. Faz o mesmo que um "Database Webhook" do painel, só que em SQL.
--
-- Como usar (Supabase > SQL Editor):
--   1) Guarde o segredo no Vault UMA vez (cole o valor do G4_SEGREDO; NÃO salve isso no GitHub):
--        select vault.create_secret('COLE-AQUI-O-G4_SEGREDO', 'g4_segredo');
--   2) Rode este arquivo inteiro.
--
-- Trocar o segredo depois:
--   select vault.update_secret((select id from vault.secrets where name = 'g4_segredo'), 'NOVO-VALOR');

create extension if not exists pg_net;

create or replace function public.avisar_enviar_comando() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  -- pg_net é assíncrono: a requisição sai depois do commit e não atrasa o INSERT do app
  perform net.http_post(
    url := 'https://qbzbajttbgqjvsujleqn.supabase.co/functions/v1/enviar-comando',
    body := jsonb_build_object('type', 'INSERT', 'table', 'comandos', 'schema', 'public',
                               'record', to_jsonb(new), 'old_record', null),
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-g4-segredo', (select decrypted_secret from vault.decrypted_secrets where name = 'g4_segredo')),
    timeout_milliseconds := 5000);
  return new;
end $$;

drop trigger if exists ao_criar_comando on public.comandos;
create trigger ao_criar_comando
  after insert on public.comandos
  for each row execute function public.avisar_enviar_comando();
