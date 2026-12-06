-- VITAP Nexus: social mode database.
-- Paste this whole file into the Supabase SQL editor and press Run. It is safe to run twice.
--
-- Design rules
--  * People sign in anonymously (no email stored). Their identity is a random id plus a username.
--  * Tables cannot be touched directly: every action goes through a function below that checks
--    the rules (blocked people, friends only, limits). Row-level security is on for every table.
--  * Messages hold only sealed (end-to-end encrypted) text. The server cannot read them.

create extension if not exists pgcrypto;
-- lets the database call the push function when a message arrives (optional: chat works without it)
do $$ begin
  create extension if not exists pg_net with schema extensions;
exception when others then
  raise notice 'pg_net could not be enabled; message alerts will not be sent';
end $$;

-- ===================================================================== tables

create table if not exists public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  username    text not null unique check (username ~ '^[a-z][a-z0-9_]{2,19}$'),
  public_key  text not null check (length(public_key) between 40 and 60),
  created_at  timestamptz not null default now()
);
-- a fingerprint of the owner's recovery secret, so the account can be reclaimed on a new phone
alter table public.profiles add column if not exists recovery_hash text;

-- failed and successful recovery tries, so guessing can be limited
create table if not exists public.recovery_attempts (
  id       bigint generated always as identity primary key,
  username text not null,
  at       timestamptz not null default now()
);
create index if not exists recovery_attempts_user_at on public.recovery_attempts (username, at);
alter table public.recovery_attempts enable row level security;
revoke all on public.recovery_attempts from anon, authenticated;

create table if not exists public.friend_requests (
  from_id    uuid not null references public.profiles(id) on delete cascade,
  to_id      uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (from_id, to_id),
  check (from_id <> to_id)
);

create table if not exists public.request_log (
  id      bigint generated always as identity primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  at      timestamptz not null default now()
);
create index if not exists request_log_user_at on public.request_log (user_id, at);

-- one row per friendship, the smaller id always in user_a
create table if not exists public.friendships (
  user_a uuid not null references public.profiles(id) on delete cascade,
  user_b uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_a, user_b),
  check (user_a < user_b)
);

create table if not exists public.blocks (
  blocker uuid not null references public.profiles(id) on delete cascade,
  blocked uuid not null references public.profiles(id) on delete cascade,
  primary key (blocker, blocked),
  check (blocker <> blocked)
);

create table if not exists public.reports (
  id       bigint generated always as identity primary key,
  reporter uuid not null references public.profiles(id) on delete cascade,
  reported uuid not null references public.profiles(id) on delete cascade,
  reason   text not null check (length(reason) between 1 and 500),
  at       timestamptz not null default now()
);

create table if not exists public.messages (
  id         bigint generated always as identity primary key,
  sender     uuid not null references public.profiles(id) on delete cascade,
  recipient  uuid not null references public.profiles(id) on delete cascade,
  sealed     text not null check (length(sealed) between 1 and 8000),
  created_at timestamptz not null default now()
);
create index if not exists messages_pair on public.messages (sender, recipient, created_at);
create index if not exists messages_inbox on public.messages (recipient, created_at);

-- A "silent" message is a control signal such as a reaction: it never counts as unread and never
-- wakes the other phone. (The server learns that a message was a signal, never what it said.)
alter table public.messages add column if not exists silent boolean not null default false;

-- Class hours a person chose to share with one friend. The text is sealed on their phone
-- (end-to-end encrypted), so this table never holds anything readable.
create table if not exists public.shared_schedules (
  owner      uuid not null references public.profiles(id) on delete cascade,
  viewer     uuid not null references public.profiles(id) on delete cascade,
  sealed     text not null check (length(sealed) between 1 and 20000),
  updated_at timestamptz not null default now(),
  primary key (owner, viewer),
  check (owner <> viewer)
);

-- Where to wake a phone when a friend writes (opt-in). Holds the push address, nothing else.
create table if not exists public.push_tokens (
  user_id    uuid primary key references public.profiles(id) on delete cascade,
  token      text not null check (length(token) between 20 and 4096),
  updated_at timestamptz not null default now()
);

-- How far each person has read in each conversation. last_read_id drives their own unread counts;
-- shared_read_id is what the friend may see (the double tick), and only moves when read receipts are on.
create table if not exists public.read_marks (
  reader         uuid not null references public.profiles(id) on delete cascade,
  peer           uuid not null references public.profiles(id) on delete cascade,
  last_read_id   bigint not null default 0,
  shared_read_id bigint not null default 0,
  updated_at     timestamptz not null default now(),
  primary key (reader, peer),
  check (reader <> peer)
);

-- Private settings for the alert function (its address and a shared password). Never readable by the app.
create table if not exists public.app_config (
  key   text primary key,
  value text not null
);


-- When an account is reclaimed on a new phone its id changes; everything must follow it.
do $$
declare t record;
begin
  for t in select * from (values
    ('friend_requests','from_id'),('friend_requests','to_id'),('request_log','user_id'),
    ('friendships','user_a'),('friendships','user_b'),('blocks','blocker'),('blocks','blocked'),
    ('reports','reporter'),('reports','reported'),('messages','sender'),('messages','recipient'),
    ('shared_schedules','owner'),('shared_schedules','viewer'),('push_tokens','user_id'),('read_marks','reader'),('read_marks','peer')
  ) as v(tbl, col) loop
    execute format('alter table public.%I drop constraint if exists %I', t.tbl, t.tbl || '_' || t.col || '_fkey');
    execute format('alter table public.%I add constraint %I foreign key (%I) references public.profiles(id) on delete cascade on update cascade',
                   t.tbl, t.tbl || '_' || t.col || '_fkey', t.col);
  end loop;
end $$;

-- ===================================================================== row-level security
-- Nothing is readable or writable directly, except that a person can read the messages they
-- sent or received (this is what lets new messages arrive live). Everything else is a function.

alter table public.profiles        enable row level security;
alter table public.friend_requests enable row level security;
alter table public.request_log     enable row level security;
alter table public.friendships     enable row level security;
alter table public.blocks          enable row level security;
alter table public.reports         enable row level security;
alter table public.messages        enable row level security;
alter table public.shared_schedules enable row level security;
revoke all on public.shared_schedules from anon, authenticated;
alter table public.read_marks enable row level security;
revoke all on public.read_marks from anon, authenticated;
alter table public.push_tokens enable row level security;
revoke all on public.push_tokens from anon, authenticated;
alter table public.app_config enable row level security;
revoke all on public.app_config from anon, authenticated;

drop policy if exists "read own messages" on public.messages;
create policy "read own messages" on public.messages
  for select to authenticated
  using (sender = auth.uid() or recipient = auth.uid());

revoke all on public.profiles, public.friend_requests, public.request_log, public.friendships,
              public.blocks, public.reports, public.messages from anon, authenticated;
grant select on public.messages to authenticated;

-- live updates for messages
do $$ begin
  alter publication supabase_realtime add table public.messages;
exception when duplicate_object then null;
end $$;

-- ===================================================================== helpers

create or replace function public._me() returns uuid
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'Please sign in first.'; end if;
  if not exists (select 1 from public.profiles where id = me) then
    raise exception 'Create your social account first.';
  end if;
  return me;
end $$;

create or replace function public._id_of(p_username text) returns uuid
language sql stable security definer set search_path = public, pg_temp as $$
  select id from public.profiles where username = lower(trim(p_username));
$$;

create or replace function public._are_friends(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from public.friendships where user_a = least(a, b) and user_b = greatest(a, b));
$$;

create or replace function public._blocked_either_way(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from public.blocks where (blocker = a and blocked = b) or (blocker = b and blocked = a));
$$;

-- ===================================================================== actions

drop function if exists public.create_profile(text, text);
create or replace function public.create_profile(p_username text, p_public_key text, p_recovery_hash text)
returns table (username text, public_key text)
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  u text := lower(trim(p_username));
  me uuid := auth.uid();
begin
  if me is null then raise exception 'Please sign in first.'; end if;
  if exists (select 1 from public.profiles where id = me) then raise exception 'You already have a social account.'; end if;
  if u !~ '^[a-z][a-z0-9_]{2,19}$' then raise exception 'Use 3 to 20 letters, numbers or underscores, starting with a letter.'; end if;
  if u in ('admin','support','nexus','vitap','vtop','moderator','system') then raise exception 'That name is reserved.'; end if;
  if u ~ '^\d{2}[a-z]{3}\d{4}$' then raise exception 'Pick a name that is not your registration number.'; end if;
  if p_recovery_hash !~ '^[0-9a-f]{64}$' then raise exception 'Update the app to create an account.'; end if;
  begin
    insert into public.profiles (id, username, public_key, recovery_hash) values (me, u, p_public_key, p_recovery_hash);
  exception when unique_violation then
    raise exception 'That username is taken.';
  end;
  return query select u, p_public_key;
end $$;

-- Reclaims an account on a new phone. Returns nothing (never an error) when the proof is wrong or
-- there were too many tries, so that failed tries are still counted.
create or replace function public.recover_account(p_username text, p_secret text)
returns table (username text, public_key text)
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  me uuid := auth.uid();
  u text := lower(trim(p_username));
  old_id uuid; stored text; pk text; others uuid[];
begin
  if me is null then raise exception 'Please sign in first.'; end if;
  if exists (select 1 from public.profiles where id = me) then raise exception 'This phone already has an account.'; end if;
  if (select count(*) from public.recovery_attempts a where a.username = u and a.at > now() - interval '1 hour') >= 10 then return; end if;
  insert into public.recovery_attempts (username) values (u);
  if p_secret !~ '^[0-9a-f]{64}$' then return; end if;
  select p.id, p.recovery_hash, p.public_key into old_id, stored, pk from public.profiles p where p.username = u;
  if old_id is null or stored is null or stored <> encode(sha256(decode(p_secret, 'hex')), 'hex') then return; end if;

  -- friendships keep the smaller id first, so they are rebuilt around the new id
  select array_agg(case when f.user_a = old_id then f.user_b else f.user_a end) into others
    from public.friendships f where f.user_a = old_id or f.user_b = old_id;
  delete from public.friendships f where f.user_a = old_id or f.user_b = old_id;
  update public.profiles set id = me where id = old_id;   -- the rest follows (on update cascade)
  if others is not null then
    insert into public.friendships (user_a, user_b) select least(me, o), greatest(me, o) from unnest(others) o;
  end if;
  delete from auth.users where id = old_id;               -- the lost phone's anonymous sign-in
  delete from public.recovery_attempts a where a.username = u;
  return query select u, pk;
end $$;

-- a harmless call that keeps the free project from being paused for inactivity
create or replace function public.ping() returns text
language sql stable security definer set search_path = public, pg_temp as $$
  select 'ok ' || (select count(*) from public.profiles)::text;
$$;

-- Finds one person by exact username. Someone who blocked you looks like they do not exist.
create or replace function public.find_user(p_username text)
returns table (username text, public_key text, relation text)
language plpgsql security definer set search_path = public, pg_temp as $$
declare me uuid := public._me(); other uuid := public._id_of(p_username); rel text;
begin
  if other is null or other = me then return; end if;
  if exists (select 1 from public.blocks where blocker = other and blocked = me) then return; end if;
  rel := case
    when exists (select 1 from public.blocks where blocker = me and blocked = other) then 'blocked'
    when public._are_friends(me, other) then 'friends'
    when exists (select 1 from public.friend_requests where from_id = me and to_id = other) then 'sent'
    when exists (select 1 from public.friend_requests where from_id = other and to_id = me) then 'received'
    else 'none' end;
  return query select p.username, p.public_key, rel from public.profiles p where p.id = other;
end $$;

create or replace function public.send_request(p_to text) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare me uuid := public._me(); other uuid := public._id_of(p_to);
begin
  if other = me then raise exception 'You cannot add yourself.'; end if;
  if other is null or exists (select 1 from public.blocks where blocker = other and blocked = me) then
    raise exception 'No one with that username.';
  end if;
  if exists (select 1 from public.blocks where blocker = me and blocked = other) then raise exception 'Unblock this person first.'; end if;
  if public._are_friends(me, other) then raise exception 'You are already friends.'; end if;
  if exists (select 1 from public.friend_requests where from_id = me and to_id = other) then raise exception 'Request already sent.'; end if;
  -- they already asked you: sending one back simply accepts
  if exists (select 1 from public.friend_requests where from_id = other and to_id = me) then
    delete from public.friend_requests where from_id = other and to_id = me;
    insert into public.friendships (user_a, user_b) values (least(me, other), greatest(me, other)) on conflict do nothing;
    return;
  end if;
  if (select count(*) from public.request_log where user_id = me and at > now() - interval '1 hour') >= 20 then
    raise exception 'Too many requests. Try again later.';
  end if;
  insert into public.request_log (user_id) values (me);
  insert into public.friend_requests (from_id, to_id) values (me, other);
end $$;

create or replace function public.incoming_requests() returns table (from_username text)
language plpgsql security definer set search_path = public, pg_temp as $$
declare me uuid := public._me();
begin
  return query select p.username from public.friend_requests r join public.profiles p on p.id = r.from_id
               where r.to_id = me order by r.created_at;
end $$;

create or replace function public.respond_request(p_from text, p_accept boolean) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare me uuid := public._me(); other uuid := public._id_of(p_from);
begin
  delete from public.friend_requests where from_id = other and to_id = me;
  if not found then raise exception 'That request is no longer there.'; end if;
  if p_accept and not public._blocked_either_way(me, other) then
    insert into public.friendships (user_a, user_b) values (least(me, other), greatest(me, other)) on conflict do nothing;
  end if;
end $$;

create or replace function public.list_friends() returns table (username text, public_key text)
language plpgsql security definer set search_path = public, pg_temp as $$
declare me uuid := public._me();
begin
  return query
    select p.username, p.public_key from public.friendships f
    join public.profiles p on p.id = case when f.user_a = me then f.user_b else f.user_a end
    where f.user_a = me or f.user_b = me order by p.username;
end $$;

create or replace function public.remove_friend(p_username text) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare me uuid := public._me(); other uuid := public._id_of(p_username);
begin
  delete from public.friendships where user_a = least(me, other) and user_b = greatest(me, other);
  delete from public.shared_schedules where (owner = me and viewer = other) or (owner = other and viewer = me);
end $$;

create or replace function public.block_user(p_username text) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare me uuid := public._me(); other uuid := public._id_of(p_username);
begin
  if other is null then raise exception 'No one with that username.'; end if;
  if other = me then raise exception 'You cannot block yourself.'; end if;
  insert into public.blocks (blocker, blocked) values (me, other) on conflict do nothing;
  delete from public.friendships where user_a = least(me, other) and user_b = greatest(me, other);
  delete from public.friend_requests where (from_id = me and to_id = other) or (from_id = other and to_id = me);
  delete from public.shared_schedules where (owner = me and viewer = other) or (owner = other and viewer = me);
end $$;

create or replace function public.unblock_user(p_username text) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare me uuid := public._me();
begin
  delete from public.blocks where blocker = me and blocked = public._id_of(p_username);
end $$;

create or replace function public.report_user(p_username text, p_reason text) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare me uuid := public._me(); other uuid := public._id_of(p_username); r text := left(trim(p_reason), 500);
begin
  if other is null then raise exception 'No one with that username.'; end if;
  if coalesce(r, '') = '' then raise exception 'Say what happened.'; end if;
  insert into public.reports (reporter, reported, reason) values (me, other, r);
end $$;

drop function if exists public.send_message(text, text);
create or replace function public.send_message(p_to text, p_sealed text, p_silent boolean default false) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare me uuid := public._me(); other uuid := public._id_of(p_to);
begin
  if other is null or not public._are_friends(me, other) or public._blocked_either_way(me, other) then
    raise exception 'You can only message your friends.';
  end if;
  if coalesce(length(p_sealed), 0) not between 1 and 8000 then raise exception 'That message cannot be sent.'; end if;
  if (select count(*) from public.messages where sender = me and created_at > now() - interval '1 minute') >= 60 then
    raise exception 'You are sending too fast. Wait a moment.';
  end if;
  insert into public.messages (sender, recipient, sealed, silent) values (me, other, p_sealed, coalesce(p_silent, false));
end $$;

-- delete a message I sent (for everyone). Only the sender can.
create or replace function public.delete_message(p_id bigint) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare me uuid := public._me();
begin
  delete from public.messages where id = p_id and sender = me;
end $$;

-- the conversation with one friend, oldest first (also readable live through the messages table)
create or replace function public.conversation(p_username text)
returns table (id bigint, sender_username text, recipient_username text, sealed text, created_at timestamptz)
language plpgsql security definer set search_path = public, pg_temp as $$
declare me uuid := public._me(); other uuid := public._id_of(p_username);
begin
  return query
    select m.id, s.username, r.username, m.sealed, m.created_at
    from public.messages m
    join public.profiles s on s.id = m.sender
    join public.profiles r on r.id = m.recipient
    where (m.sender = me and m.recipient = other) or (m.sender = other and m.recipient = me)
    order by m.created_at, m.id;
end $$;

-- sharing class hours with one friend (sealed on the phone; only the friend's phone can open it)
create or replace function public.share_schedule(p_to text, p_sealed text) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare me uuid := public._me(); other uuid := public._id_of(p_to);
begin
  if other is null or not public._are_friends(me, other) or public._blocked_either_way(me, other) then
    raise exception 'You can only share with your friends.';
  end if;
  if coalesce(length(p_sealed), 0) not between 1 and 20000 then raise exception 'That cannot be shared.'; end if;
  insert into public.shared_schedules (owner, viewer, sealed, updated_at) values (me, other, p_sealed, now())
  on conflict (owner, viewer) do update set sealed = excluded.sealed, updated_at = now();
end $$;

create or replace function public.stop_sharing(p_to text) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare me uuid := public._me();
begin
  delete from public.shared_schedules where owner = me and viewer = public._id_of(p_to);
end $$;

create or replace function public.friend_schedule(p_from text) returns table (sealed text, updated_at timestamptz)
language plpgsql security definer set search_path = public, pg_temp as $$
declare me uuid := public._me(); other uuid := public._id_of(p_from);
begin
  if other is null or not public._are_friends(me, other) or public._blocked_either_way(me, other) then return; end if;
  return query select s.sealed, s.updated_at from public.shared_schedules s where s.owner = other and s.viewer = me;
end $$;

-- read ticks and unread counts
create or replace function public.mark_read(p_username text, p_up_to bigint, p_share boolean) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare me uuid := public._me(); other uuid := public._id_of(p_username); newest bigint; v bigint;
begin
  if other is null or not public._are_friends(me, other) or public._blocked_either_way(me, other) then return; end if;
  select coalesce(max(m.id), 0) into newest from public.messages m where m.sender = other and m.recipient = me;
  v := least(coalesce(p_up_to, 0), newest);   -- never beyond what they actually sent
  insert into public.read_marks (reader, peer, last_read_id, shared_read_id, updated_at)
    values (me, other, v, case when p_share then v else 0 end, now())
  on conflict (reader, peer) do update set
    last_read_id = greatest(public.read_marks.last_read_id, excluded.last_read_id),
    shared_read_id = case when p_share then greatest(public.read_marks.shared_read_id, excluded.last_read_id) else public.read_marks.shared_read_id end,
    updated_at = now();
end $$;

create or replace function public.read_state(p_username text) returns table (their_read bigint, my_read bigint)
language plpgsql security definer set search_path = public, pg_temp as $$
declare me uuid := public._me(); other uuid := public._id_of(p_username);
begin
  if other is null or not public._are_friends(me, other) then return; end if;
  return query select
    coalesce((select r.shared_read_id from public.read_marks r where r.reader = other and r.peer = me), 0),
    coalesce((select r.last_read_id from public.read_marks r where r.reader = me and r.peer = other), 0);
end $$;

create or replace function public.unread_counts() returns table (username text, unread bigint)
language plpgsql security definer set search_path = public, pg_temp as $$
declare me uuid := public._me();
begin
  return query
    select p.username, count(*)::bigint
    from public.messages m
    join public.profiles p on p.id = m.sender
    left join public.read_marks r on r.reader = me and r.peer = m.sender
    where m.recipient = me and not m.silent and m.id > coalesce(r.last_read_id, 0) and public._are_friends(me, m.sender)
    group by p.username;
end $$;

-- photos: who may fetch a file stored under someone's folder (their own, or a friend's)
create or replace function public.can_read_media(p_owner text) returns boolean
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare me uuid := auth.uid(); owner_id uuid;
begin
  if me is null or p_owner is null or p_owner !~ '^[0-9a-f-]{36}$' then return false; end if;
  owner_id := p_owner::uuid;
  return owner_id = me or (public._are_friends(me, owner_id) and not public._blocked_either_way(me, owner_id));
end $$;
revoke all on function public.can_read_media(text) from public, anon, authenticated;
grant execute on function public.can_read_media(text) to authenticated;

-- message alerts: remember (or forget) where to wake this phone
create or replace function public.set_push_token(p_token text) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare me uuid := public._me();
begin
  if coalesce(length(p_token), 0) not between 20 and 4096 then raise exception 'That alert address is not valid.'; end if;
  insert into public.push_tokens (user_id, token, updated_at) values (me, p_token, now())
  on conflict (user_id) do update set token = excluded.token, updated_at = now();
end $$;

create or replace function public.clear_push_token() returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare me uuid := public._me();
begin
  delete from public.push_tokens where user_id = me;
end $$;

-- After a message is stored, ask the push function to wake the recipient. The call carries the
-- sender's username only. It can never delay or block a message.
create or replace function public._notify_push() returns trigger
language plpgsql security definer set search_path = public, extensions, pg_temp as $$
declare tok text; sender text; url text; pass text;
begin
  if new.silent then return new; end if;
  select t.token into tok from public.push_tokens t where t.user_id = new.recipient;
  if tok is null then return new; end if;
  select c.value into url from public.app_config c where c.key = 'push_url';
  select c.value into pass from public.app_config c where c.key = 'push_secret';
  if url is null or pass is null then return new; end if;
  select p.username into sender from public.profiles p where p.id = new.sender;
  perform net.http_post(
    url := url,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', pass),
    body := jsonb_build_object('token', tok, 'from', sender)
  );
  return new;
exception when others then
  return new;
end $$;
revoke all on function public._notify_push() from public, anon, authenticated;

drop trigger if exists messages_push on public.messages;
create trigger messages_push after insert on public.messages
  for each row execute function public._notify_push();

-- removes the account and everything that belongs to it (friends, requests, messages)
create or replace function public.delete_account() returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare me uuid := public._me();
begin
  delete from auth.users where id = me;  -- cascades to the profile and all rows above
end $$;

-- the signed-in person's own profile (used to recognise the account when the app starts)
create or replace function public.my_profile() returns table (username text, public_key text)
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if auth.uid() is null then return; end if;
  return query select p.username, p.public_key from public.profiles p where p.id = auth.uid();
end $$;
revoke all on function public.my_profile() from public, anon, authenticated;
grant execute on function public.my_profile() to authenticated;

-- only signed-in people may call the actions; anonymous visitors may not
revoke all on function
  public._me(), public._id_of(text), public._are_friends(uuid, uuid), public._blocked_either_way(uuid, uuid),
  public.create_profile(text, text, text), public.recover_account(text, text), public.ping(), public.find_user(text), public.send_request(text), public.incoming_requests(),
  public.respond_request(text, boolean), public.list_friends(), public.remove_friend(text), public.block_user(text),
  public.unblock_user(text), public.report_user(text, text), public.send_message(text, text, boolean), public.delete_message(bigint),
  public.conversation(text), public.delete_account(), public.my_profile(),
  public.share_schedule(text, text), public.stop_sharing(text), public.friend_schedule(text),
  public.set_push_token(text), public.clear_push_token(),
  public.mark_read(text, bigint, boolean), public.read_state(text), public.unread_counts()
from public, anon, authenticated;

grant execute on function
  public.create_profile(text, text, text), public.recover_account(text, text), public.ping(), public.find_user(text), public.send_request(text), public.incoming_requests(),
  public.respond_request(text, boolean), public.list_friends(), public.remove_friend(text), public.block_user(text),
  public.unblock_user(text), public.report_user(text, text), public.send_message(text, text, boolean), public.delete_message(bigint),
  public.conversation(text), public.delete_account(), public.my_profile(),
  public.share_schedule(text, text), public.stop_sharing(text), public.friend_schedule(text),
  public.set_push_token(text), public.clear_push_token(),
  public.mark_read(text, bigint, boolean), public.read_state(text), public.unread_counts()
to authenticated;

grant execute on function public.ping() to anon, authenticated;


-- ===================================================================== photos (sealed files)
-- Photos are encrypted on the sender's phone before upload, so this bucket only ever holds
-- unreadable bytes. A person may upload into their own folder; they and their friends may
-- download from it. The size limit is enforced by the server.
do $$
begin
  insert into storage.buckets (id, name, public, file_size_limit)
  values ('chat-media', 'chat-media', false, 3145728)
  on conflict (id) do update set public = false, file_size_limit = 3145728;

  drop policy if exists "chat media: upload to own folder" on storage.objects;
  create policy "chat media: upload to own folder" on storage.objects
    for insert to authenticated
    with check (bucket_id = 'chat-media' and (storage.foldername(name))[1] = auth.uid()::text);

  drop policy if exists "chat media: read own and friends" on storage.objects;
  create policy "chat media: read own and friends" on storage.objects
    for select to authenticated
    using (bucket_id = 'chat-media' and public.can_read_media((storage.foldername(name))[1]));

  drop policy if exists "chat media: delete own" on storage.objects;
  create policy "chat media: delete own" on storage.objects
    for delete to authenticated
    using (bucket_id = 'chat-media' and (storage.foldername(name))[1] = auth.uid()::text);
exception when others then
  raise notice 'photo storage could not be set up here: %', sqlerrm;
end $$;
