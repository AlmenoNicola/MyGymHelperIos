-- =====================================================================
-- 4 novembre 2026: tolto il piano Mid. Restano Free e un solo abbonamento a pagamento, "Pro",
-- che nel database (e nei prodotti degli store) si chiama ancora 'full'.
-- - le licenze e i diritti 'mid' gia' presenti diventano 'full' (Pro);
-- - i controlli sulle colonne tier non accettano piu' 'mid';
-- - grant_free_license accetta solo 'full' (o 'pro', che viene salvato come 'full').
-- Esempio:
--   select * from licensing.grant_free_license('mario.rossi@gmail.com', '2027-06-30', 'pro', 'tester');
-- =====================================================================

update licensing.entitlements set tier = 'full' where tier = 'mid';
update licensing.manual_grants set tier = 'full' where tier = 'mid';

alter table licensing.entitlements drop constraint if exists entitlements_tier_check;
alter table licensing.entitlements
  add constraint entitlements_tier_check check (tier in ('free', 'full'));

alter table licensing.manual_grants drop constraint if exists manual_grants_tier_check;
alter table licensing.manual_grants
  add constraint manual_grants_tier_check check (tier = 'full');

-- Assegna una licenza gratuita, oppure aggiorna quella gia' aperta dell'utente (nuova data, piano, nota).
create or replace function licensing.grant_free_license(
  p_user text,                 -- e-mail oppure id dell'utente
  p_end_date date,             -- ultimo giorno di validita' (compreso)
  p_tier text default 'full',  -- 'full' (abbonamento Pro); si accetta anche 'pro'
  p_note text default null
) returns table (email text, tier text, valid_until_date date, valid_until timestamptz, note text)
language plpgsql
set search_path = ''
as $$
declare
  v_user uuid := licensing.find_user(p_user);
  v_tier text := lower(btrim(coalesce(p_tier, 'full')));
  v_until timestamptz;
begin
  if v_tier = 'pro' then v_tier := 'full'; end if;   -- nome visibile dell'abbonamento
  if v_tier <> 'full' then
    raise exception 'Piano non valido: % (usa ''full'' oppure ''pro'')', p_tier;
  end if;
  if p_end_date is null or p_end_date < (now() at time zone 'Europe/Rome')::date then
    raise exception 'La data di fine deve essere oggi o nel futuro';
  end if;
  -- fine compresa: vale fino a mezzanotte (ora italiana) del giorno dopo
  v_until := ((p_end_date + 1)::timestamp) at time zone 'Europe/Rome';

  update licensing.manual_grants g
     set tier = v_tier, valid_until = v_until, note = coalesce(p_note, g.note)
   where g.user_id = v_user and g.revoked_at is null;
  if not found then
    insert into licensing.manual_grants (user_id, tier, valid_until, note)
    values (v_user, v_tier, v_until, p_note);
  end if;

  return query
    select u.email::text, g.tier, p_end_date, g.valid_until, g.note
    from licensing.manual_grants g join auth.users u on u.id = g.user_id
    where g.user_id = v_user and g.revoked_at is null;
end;
$$;

-- create or replace mantiene i permessi; per sicurezza si ripete la revoca.
revoke all on function licensing.grant_free_license(text, date, text, text) from public, anon, authenticated;
