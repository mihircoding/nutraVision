-- The community forum: patients aged 18 or over talk to each other under a display name they choose.
-- Run this before installing an app version that uses it. Older versions keep working, and it's safe to run twice.
--
-- Nobody can read or write these tables directly: the app goes through the functions below. They return display names
-- and the ids of posts and replies, never an account id or a member id, so no answer can be matched to a person's
-- records. Moderation is in supabase/moderation.sql, explained in docs/COMMUNITY.md.

-- ---------------------------------------------------------------- tables

-- Leaving the community deletes the member and their posts. Joining again makes a new member.
create table if not exists community_members (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references profiles on delete cascade,
  display_name text not null check (display_name ~ '^[A-Za-z0-9][A-Za-z0-9 _.-]{1,22}[A-Za-z0-9]$'),
  guidelines_accepted_at timestamptz not null default now()
);
-- "Sunny Walker", "sunny_walker" and "SunnyWalker" are the same name, so nobody can pass for someone else.
create unique index if not exists community_members_name_idx
  on community_members (regexp_replace(lower(display_name), '[^a-z0-9]', '', 'g'));

-- The next three belong to the account, not the member, so leaving and joining again doesn't get around them.
create table if not exists community_bans (
  user_id uuid primary key references profiles on delete cascade,
  display_name text,
  reason text,
  banned_at timestamptz not null default now(),
  until timestamptz  -- null = for good
);
create table if not exists community_blocks (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  blocker_id uuid not null references profiles on delete cascade,
  blocked_id uuid not null references profiles on delete cascade,
  blocked_name text not null,  -- as it was then: a new name must not be given away
  unique (blocker_id, blocked_id)
);
create index if not exists community_blocks_blocked_idx on community_blocks (blocked_id);
-- What each account did in the last day, to limit how often.
create table if not exists community_activity (
  user_id uuid not null references profiles on delete cascade,
  kind text not null,
  at timestamptz not null default now()
);
create index if not exists community_activity_idx on community_activity (user_id, kind, at);

create table if not exists community_posts (
  id uuid primary key default gen_random_uuid(),
  seq bigint generated always as identity unique,
  created_at timestamptz not null default now(),
  edited_at timestamptz,
  member_id uuid not null references community_members on delete cascade,
  -- CommunityTopic in NutraCore has the same list.
  topic text not null check (topic in ('general', 'journey', 'recipes', 'motivation',
    't2_diabetes', 't1_diabetes', 'hypertension', 'heart_disease', 'high_cholesterol', 'ckd', 'liver', 'celiac',
    'weight_loss', 'hypothyroid', 'ibs', 'ibd', 'eoe', 'bodybuilding', 'endurance', 'pregnancy')),
  title text not null check (char_length(title) between 3 and 120),
  body text not null check (char_length(body) between 1 and 4000),
  hidden_at timestamptz  -- by three reports or a moderator
);
create index if not exists community_posts_topic_idx on community_posts (topic, seq desc);
create index if not exists community_posts_member_idx on community_posts (member_id);

create table if not exists community_replies (
  id uuid primary key default gen_random_uuid(),
  seq bigint generated always as identity unique,
  created_at timestamptz not null default now(),
  post_id uuid not null references community_posts on delete cascade,
  member_id uuid not null references community_members on delete cascade,
  body text not null check (char_length(body) between 1 and 2000),
  hidden_at timestamptz
);
create index if not exists community_replies_post_idx on community_replies (post_id, seq);
create index if not exists community_replies_member_idx on community_replies (member_id);

create table if not exists community_reactions (
  post_id uuid not null references community_posts on delete cascade,
  member_id uuid not null references community_members on delete cascade,
  primary key (post_id, member_id)
);
create index if not exists community_reactions_member_idx on community_reactions (member_id);

-- A report keeps a copy of the text, so deleting the post doesn't destroy the evidence. It goes when the author deletes
-- their account. When the reporter deletes theirs, it stays without their id.
create table if not exists community_reports (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  reporter_id uuid references profiles on delete set null,
  author_id uuid not null references profiles on delete cascade,
  author_name text not null,
  post_id uuid references community_posts on delete set null,
  reply_id uuid references community_replies on delete set null,
  reported_text text not null,
  reason text not null check (reason in ('harassment', 'hate', 'self_harm', 'dangerous_advice', 'sexual', 'spam', 'private_info', 'other')),
  note text check (char_length(note) <= 500),
  resolved_at timestamptz,
  resolution text
);
create unique index if not exists community_reports_post_once on community_reports (reporter_id, post_id) where resolved_at is null;
create unique index if not exists community_reports_reply_once on community_reports (reporter_id, reply_id) where resolved_at is null;
create index if not exists community_reports_post_idx on community_reports (post_id);
create index if not exists community_reports_reply_idx on community_reports (reply_id);
create index if not exists community_reports_author_idx on community_reports (author_id);

-- Whole words or phrases that can't be posted, as regular expressions. Add or remove rows at any time.
-- Before adding one, think of patients: words for body parts, symptoms, sex or dying must stay allowed.
create table if not exists community_filter (pattern text primary key);
insert into community_filter (pattern) values
  ('nigg(er|a)s?'), ('fagg?(ot)?s?'), ('kikes?'), ('spics'), ('wetbacks?'), ('gooks?'), ('chinks'), ('trann(y|ies)'), ('beaners?'),
  ('(rag|towel)heads?'), ('(a|you|these|those|fucking|bunch of) retards?'), ('cunts?'), ('kys'), ('(go|just|should) kill (yourself|urself)'),
  ('(thin|mean)spo'), ('pro[ -]?(ana|mia)'),
  ('(message|text|contact|dm|add) me on (whatsapp|telegram|signal|snapchat)'), ('onlyfans'), ('(promo|discount|referral) codes?'),
  ('(ozempic|wegovy|mounjaro|semaglutide|tirzepatide|insulin|pills|oxy|adderall|steroids) for sale')
on conflict do nothing;

-- No policies and no grants: only the functions below touch these tables.
alter table community_members enable row level security;
alter table community_bans enable row level security;
alter table community_blocks enable row level security;
alter table community_activity enable row level security;
alter table community_posts enable row level security;
alter table community_replies enable row level security;
alter table community_reactions enable row level security;
alter table community_reports enable row level security;
alter table community_filter enable row level security;
revoke all on community_members, community_bans, community_blocks, community_activity, community_posts, community_replies,
  community_reactions, community_reports, community_filter from anon, authenticated;

-- ---------------------------------------------------------------- rules (used by the functions below, not by the app)

-- Why this account can't use the community, or null when it can.
create or replace function community_refusal(who uuid) returns text
language sql stable security definer set search_path = public as $$
  select case
    when not exists (select 1 from profiles where id = who and role = 'patient') then 'not_patient'
    when exists (select 1 from community_bans where user_id = who and (until is null or until > now())) then 'banned'
    when (select birth_date from profiles where id = who) is null then 'no_birth_date'
    when (select birth_date from profiles where id = who) > current_date - interval '18 years' then 'under_18'
  end $$;

-- The caller's membership. Everything a member can do starts here.
create or replace function community_me() returns community_members
language plpgsql stable security definer set search_path = public as $$
declare
  me community_members;
begin
  case community_refusal(auth.uid())
    when 'not_patient' then raise exception 'The community is for patients only';
    when 'banned' then raise exception 'You can''t use the community because its guidelines were broken';
    when 'no_birth_date' then raise exception 'Add your birth date in Profile & Goals first';
    when 'under_18' then raise exception 'The community is for people aged 18 or over';
    else null;
  end case;
  select * into me from community_members where user_id = auth.uid();
  if not found then raise exception 'Join the community first'; end if;
  return me;
end $$;

-- False for people the viewer blocked, people who blocked the viewer, and people who can't use the community now.
create or replace function community_can_see(viewer uuid, author uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from community_members a
     where a.id = author
       and community_refusal(a.user_id) is null
       and not exists (select 1 from community_blocks b
                        where (b.blocker_id = viewer and b.blocked_id = a.user_id)
                           or (b.blocker_id = a.user_id and b.blocked_id = viewer))) $$;

-- A post the caller can see, or an error.
create or replace function community_find_post(which uuid, me community_members) returns community_posts
language plpgsql stable security definer set search_path = public as $$
declare
  post community_posts;
begin
  select * into post from community_posts p
   where p.id = which and (p.hidden_at is null or p.member_id = me.id) and community_can_see(me.user_id, p.member_id);
  if not found then raise exception 'This post isn''t available any more'; end if;
  return post;
end $$;

-- As above for a reply, which is only there while its post is.
create or replace function community_find_reply(which uuid, me community_members) returns community_replies
language plpgsql stable security definer set search_path = public as $$
declare
  reply community_replies;
begin
  select * into reply from community_replies r
   where r.id = which and (r.hidden_at is null or r.member_id = me.id) and community_can_see(me.user_id, r.member_id);
  if not found then raise exception 'This reply isn''t available any more'; end if;
  perform community_find_post(reply.post_id, me);
  return reply;
end $$;

-- Counts one action, or refuses it when there were too many.
create or replace function community_count(what text, per_hour integer, per_day integer) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform pg_advisory_xact_lock(hashtextextended(auth.uid()::text, 12));  -- or requests sent together all get through
  delete from community_activity where user_id = auth.uid() and at < now() - interval '1 day';
  if (select count(*) from community_activity where user_id = auth.uid() and kind = what) >= per_day
     or (select count(*) from community_activity where user_id = auth.uid() and kind = what and at > now() - interval '1 hour') >= per_hour then
    raise exception 'That''s a lot in a short time. Please wait a while and try again.';
  end if;
  insert into community_activity (user_id, kind) values (auth.uid(), what);
end $$;

-- Without the characters that reorder text on screen and the spaces around it.
create or replace function community_clean(t text) returns text
language sql immutable set search_path = public as $$
  select btrim(regexp_replace(coalesce(t, ''), '[\u202A-\u202E\u2066-\u2069]', '', 'g'), E' \t\r\n') $$;

-- Refuses text with links, contact details, or something from community_filter.
create or replace function community_check(t text) returns void
language plpgsql stable security definer set search_path = public as $$
declare
  -- Look-alike and invisible characters are a common way around a filter.
  plain text := lower(regexp_replace(normalize(t, NFKC), '[\u00AD\u034F\u200B-\u200F\u2060-\u2064\uFEFF]', '', 'g'));
  -- n1gg3r, niggggger
  spelled text := regexp_replace(translate(plain, '013457@$', 'oieastas'), '(.)\1{2,}', '\1\1', 'g');
begin
  if btrim(plain, E' \t\r\n') = '' then raise exception 'Write something first'; end if;
  if plain ~ '(https?:|www\.)'
     or plain ~ '\m[a-z0-9-]+\.(com|net|org|io|info|biz|ru|xyz|gg|ly)\M'
     or plain ~ '\m[a-z0-9-]+\.[a-z]{2,}/\S'
     or plain ~ '[^\s@]+@[^\s@]+\.[a-z]{2,}'
     -- Phone numbers, but not a row of readings such as "110 120 135".
     or plain ~ '\m\d{10,}\M'
     or plain ~ '(\(\d{3}\) ?|\m\d{3}[ .-])\d{3}[.-]\d{4}\M' then
    raise exception 'Links, email addresses and phone numbers can''t be posted here';
  end if;
  if exists (select 1 from community_filter f where spelled ~ ('\m(' || f.pattern || ')\M')) then
    raise exception 'Some words in this aren''t allowed here. Please change them and try again.';
  end if;
end $$;

-- What the app gets for one post. In the feed the text is cut short.
create or replace function community_post_json(p community_posts, me community_members, whole boolean) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', p.id, 'seq', p.seq, 'topic', p.topic, 'title', p.title,
    'body', case when whole then p.body else left(p.body, 300) end,
    'author', (select display_name from community_members where id = p.member_id),
    'created_at', p.created_at, 'edited', p.edited_at is not null,
    'mine', p.member_id = me.id, 'hidden', p.hidden_at is not null,
    -- ponytail: counted on every read, so the numbers can't be forged. Store them if the feed gets slow.
    'reactions', (select count(*) from community_reactions r where r.post_id = p.id),
    'reacted', exists (select 1 from community_reactions r where r.post_id = p.id and r.member_id = me.id),
    'replies', (select count(*) from community_replies r
                 where r.post_id = p.id and r.hidden_at is null and community_can_see(me.user_id, r.member_id))) $$;

-- ---------------------------------------------------------------- what the app calls

-- Whether the caller is in the community. status: joined, new, or why they can't join (see community_refusal).
create or replace function community_status() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'status', coalesce(community_refusal(auth.uid()),
                       case when exists (select 1 from community_members where user_id = auth.uid()) then 'joined' else 'new' end),
    'display_name', (select display_name from community_members where user_id = auth.uid())) $$;

create or replace function community_join(new_name text, accept_guidelines boolean) returns void
language plpgsql security definer set search_path = public as $$
declare
  chosen text := regexp_replace(community_clean(new_name), ' +', ' ', 'g');
  letters text := regexp_replace(lower(chosen), '[^a-z0-9]', '', 'g');
  own profiles;
begin
  -- Says why, unless the only thing missing is the membership.
  if community_refusal(auth.uid()) is not null then perform community_me(); end if;
  if exists (select 1 from community_members where user_id = auth.uid()) then return; end if;  -- a retry
  if accept_guidelines is not true then raise exception 'Agree to the guidelines first'; end if;
  if chosen !~ '^[A-Za-z0-9][A-Za-z0-9 _.-]{1,22}[A-Za-z0-9]$' then
    raise exception 'Use 3 to 24 letters or numbers for your display name';
  end if;
  perform community_check(chosen);
  perform community_check('name ' || regexp_replace(chosen, '[^A-Za-z]+', ' ', 'g'));  -- a word with numbers around it
  if letters ~ '(nutravision|admin|moderator|official|doctor)' or chosen ~* '^(dr|mod)([ _.-]|$)' then
    raise exception 'That name could be mistaken for a doctor or for NutraVision. Please choose another.';
  end if;
  select * into own from profiles where id = auth.uid();
  if letters in (regexp_replace(lower(own.full_name), '[^a-z0-9]', '', 'g'),
                 regexp_replace(split_part(lower(own.email), '@', 1), '[^a-z0-9]', '', 'g')) then
    raise exception 'That''s your real name or email. Choose a name that doesn''t say who you are.';
  end if;
  perform community_count('join', 3, 5);
  begin
    insert into community_members (user_id, display_name) values (auth.uid(), chosen);
  exception when unique_violation then
    raise exception 'That name is taken. Please choose another.';
  end;
end $$;

-- Deletes the caller's posts, replies and reactions too. Works for someone who is banned; the ban stays.
create or replace function community_leave() returns void
language sql security definer set search_path = public as $$
  delete from community_members where user_id = auth.uid() $$;

-- 20 posts, newest first. For the next page, pass the last post's seq.
create or replace function community_feed(only_topic text default null, before_seq bigint default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  me community_members := community_me();
begin
  return coalesce((
    select jsonb_agg(community_post_json(page.p, me, false) order by (page.p).seq desc)
      from (select c as p from community_posts c
             where (only_topic is null or c.topic = only_topic) and (before_seq is null or c.seq < before_seq)
               and (c.hidden_at is null or c.member_id = me.id) and community_can_see(me.user_id, c.member_id)
             order by c.seq desc limit 20) page), '[]');
end $$;

create or replace function community_read_post(which_post uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  me community_members := community_me();
begin
  return community_post_json(community_find_post(which_post, me), me, true);
end $$;

-- 50 replies, oldest first. For the next page, pass the last reply's seq.
create or replace function community_read_replies(which_post uuid, after_seq bigint default 0) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  me community_members := community_me();
begin
  perform community_find_post(which_post, me);
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', r.id, 'seq', r.seq, 'body', r.body, 'created_at', r.created_at,
             'author', (select display_name from community_members where id = r.member_id),
             'mine', r.member_id = me.id, 'hidden', r.hidden_at is not null) order by r.seq)
      from (select * from community_replies c
             where c.post_id = which_post and c.seq > after_seq
               and (c.hidden_at is null or c.member_id = me.id) and community_can_see(me.user_id, c.member_id)
             order by c.seq limit 50) r), '[]');
end $$;

-- new_id comes from the app, so sending the same post again after a lost connection doesn't post it twice.
create or replace function community_add_post(new_id uuid, in_topic text, new_title text, new_body text) returns void
language plpgsql security definer set search_path = public as $$
declare
  me community_members := community_me();
  t text := community_clean(new_title);
  b text := community_clean(new_body);
begin
  if exists (select 1 from community_posts where id = new_id and member_id = me.id) then return; end if;
  if char_length(t) not between 3 and 120 then raise exception 'The title needs 3 to 120 characters'; end if;
  if char_length(b) not between 1 and 4000 then raise exception 'A post needs 1 to 4,000 characters'; end if;
  perform community_check(t);
  perform community_check(b);
  if exists (select 1 from community_posts where member_id = me.id and lower(body) = lower(b) and created_at > now() - interval '1 day') then
    raise exception 'You already posted this today';
  end if;
  perform community_count('post', 5, 10);
  insert into community_posts (id, member_id, topic, title, body) values (new_id, me.id, in_topic, t, b);
end $$;

create or replace function community_edit_post(which_post uuid, new_title text, new_body text) returns void
language plpgsql security definer set search_path = public as $$
declare
  me community_members := community_me();
  t text := community_clean(new_title);
  b text := community_clean(new_body);
begin
  if char_length(t) not between 3 and 120 then raise exception 'The title needs 3 to 120 characters'; end if;
  if char_length(b) not between 1 and 4000 then raise exception 'A post needs 1 to 4,000 characters'; end if;
  perform community_check(t);
  perform community_check(b);
  perform community_count('edit', 20, 50);
  -- Not while it's hidden: a moderator has to see what people reported.
  update community_posts set title = t, body = b, edited_at = now()
   where id = which_post and member_id = me.id and hidden_at is null;
  if not found then raise exception 'You can''t edit this post'; end if;
end $$;

create or replace function community_add_reply(new_id uuid, which_post uuid, new_body text) returns void
language plpgsql security definer set search_path = public as $$
declare
  me community_members := community_me();
  post community_posts := community_find_post(which_post, me);
  b text := community_clean(new_body);
begin
  if exists (select 1 from community_replies where id = new_id and member_id = me.id) then return; end if;
  if post.hidden_at is not null then raise exception 'This post is hidden while we review it'; end if;
  if char_length(b) not between 1 and 2000 then raise exception 'A reply needs 1 to 2,000 characters'; end if;
  perform community_check(b);
  perform community_count('reply', 30, 100);
  insert into community_replies (id, post_id, member_id, body) values (new_id, post.id, me.id, b);
end $$;

-- Deletes the caller's own post or reply; pass one of the two. Nothing happens when it's already gone.
create or replace function community_delete(which_post uuid default null, which_reply uuid default null) returns void
language plpgsql security definer set search_path = public as $$
declare
  me community_members := community_me();
begin
  delete from community_posts where id = which_post and member_id = me.id;
  delete from community_replies where id = which_reply and member_id = me.id;
end $$;

-- Gives or takes back support for someone else's post: one per member.
create or replace function community_react(which_post uuid, supported boolean) returns void
language plpgsql security definer set search_path = public as $$
declare
  me community_members := community_me();
  post community_posts := community_find_post(which_post, me);
begin
  if post.member_id = me.id then raise exception 'This is your own post'; end if;
  if supported then
    perform community_count('react', 100, 500);
    insert into community_reactions (post_id, member_id) values (post.id, me.id) on conflict do nothing;
  else
    delete from community_reactions where post_id = post.id and member_id = me.id;
  end if;
end $$;

-- Reports a post or a reply; pass one of the two. When three people have reported it, it's hidden until a moderator
-- looks. One person counts once.
create or replace function community_report(why text, details text default null, which_post uuid default null, which_reply uuid default null)
returns void language plpgsql security definer set search_path = public as $$
declare
  me community_members := community_me();
  post community_posts;
  reply community_replies;
  author community_members;
begin
  if num_nonnulls(which_post, which_reply) <> 1 then raise exception 'Choose a post or a reply'; end if;
  -- Sent again after a lost answer. This very report may have hidden it, and then it can't be found below.
  if exists (select 1 from community_reports
              where reporter_id = me.user_id and (post_id = which_post or reply_id = which_reply) and resolved_at is null) then return; end if;
  if which_reply is not null then
    reply := community_find_reply(which_reply, me);
    perform 1 from community_replies where id = which_reply for update;  -- so reports sent together are all counted
  else
    post := community_find_post(which_post, me);
    perform 1 from community_posts where id = which_post for update;
  end if;
  select * into author from community_members where id = coalesce(reply.member_id, post.member_id);
  if author.id = me.id then raise exception 'You can''t report yourself'; end if;
  perform community_count('report', 20, 50);

  insert into community_reports (reporter_id, author_id, author_name, post_id, reply_id, reported_text, reason, note)
  values (me.user_id, author.user_id, author.display_name, which_post, which_reply,
          coalesce(reply.body, post.title || E'\n\n' || post.body), why, nullif(left(btrim(details), 500), ''))
  on conflict do nothing;

  if which_post is not null and 3 <= (select count(distinct reporter_id) from community_reports where post_id = which_post and resolved_at is null) then
    update community_posts set hidden_at = now() where id = which_post and hidden_at is null;
  end if;
  if which_reply is not null and 3 <= (select count(distinct reporter_id) from community_reports where reply_id = which_reply and resolved_at is null) then
    update community_replies set hidden_at = now() where id = which_reply and hidden_at is null;
  end if;
end $$;

-- Blocks whoever wrote a post or a reply. From then on neither sees the other. The other person isn't told.
create or replace function community_block(which_post uuid default null, which_reply uuid default null) returns void
language plpgsql security definer set search_path = public as $$
declare
  me community_members := community_me();
  author community_members;
begin
  if num_nonnulls(which_post, which_reply) <> 1 then raise exception 'Choose a post or a reply'; end if;
  -- Also when it's hidden: the third person to report something often blocks its author in the same step.
  select * into author from community_members
   where id = coalesce((select member_id from community_replies where id = which_reply),
                       (select member_id from community_posts where id = which_post));
  if not found then raise exception 'This % isn''t available any more', case when which_reply is null then 'post' else 'reply' end; end if;
  if author.id = me.id then raise exception 'You can''t block yourself'; end if;
  perform community_count('block', 50, 100);
  insert into community_blocks (blocker_id, blocked_id, blocked_name) values (me.user_id, author.user_id, author.display_name)
  on conflict do nothing;
end $$;

create or replace function community_blocked() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  me community_members := community_me();
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', id, 'name', blocked_name) order by created_at desc)
                     from community_blocks where blocker_id = me.user_id), '[]');
end $$;

create or replace function community_unblock(which_block uuid) returns void
language sql security definer set search_path = public as $$
  delete from community_blocks where id = which_block and blocker_id = auth.uid() $$;

-- ---------------------------------------------------------------- moderation (SQL editor only)

-- Hides a post or reply, or shows it again, and closes its reports.
create or replace function community_moderate(item uuid, hide boolean) returns text
language plpgsql security definer set search_path = public as $$
declare
  found_it boolean;
begin
  update community_posts set hidden_at = case when hide then coalesce(hidden_at, now()) end where id = item;
  found_it := found;
  update community_replies set hidden_at = case when hide then coalesce(hidden_at, now()) end where id = item;
  if not (found_it or found) then raise exception 'There is no post or reply with that id. Was it deleted?'; end if;
  update community_reports set resolved_at = now(), resolution = case when hide then 'hidden' else 'restored' end
   where (post_id = item or reply_id = item) and resolved_at is null;
  return case when hide then 'Hidden' else 'Visible again' end;
end $$;

-- Bans the author a report is about, for some days or (null) for good. Everything they wrote disappears meanwhile.
-- What people reported stays hidden after a ban for some days; community_moderate can bring it back.
create or replace function community_ban(report uuid, why text, days integer default null) returns text
language plpgsql security definer set search_path = public as $$
declare
  r community_reports;
begin
  select * into r from community_reports where id = report;
  if not found then raise exception 'There is no report with that id'; end if;
  insert into community_bans (user_id, display_name, reason, until)
  values (r.author_id, r.author_name, why, now() + make_interval(days => days))
  on conflict (user_id) do update set reason = excluded.reason, until = excluded.until, banned_at = now();
  update community_posts set hidden_at = now() where hidden_at is null
    and id in (select post_id from community_reports where author_id = r.author_id and (resolved_at is null or id = r.id));
  update community_replies set hidden_at = now() where hidden_at is null
    and id in (select reply_id from community_reports where author_id = r.author_id and (resolved_at is null or id = r.id));
  update community_reports set resolved_at = now(), resolution = 'banned' where author_id = r.author_id and resolved_at is null;
  return r.author_name || ' is banned';
end $$;

-- ---------------------------------------------------------------- grants

-- Supabase lets the app's users call every new function unless told otherwise, so take that away from all of them,
-- and give back only what the app calls.
do $$
declare
  f regprocedure;
begin
  for f in select oid::regprocedure from pg_proc where pronamespace = 'public'::regnamespace and proname like 'community\_%' loop
    execute format('revoke execute on function %s from public, anon, authenticated', f);
  end loop;
end $$;
grant execute on function community_status(), community_join(text, boolean), community_leave(), community_feed(text, bigint),
  community_read_post(uuid), community_read_replies(uuid, bigint), community_add_post(uuid, text, text, text),
  community_edit_post(uuid, text, text), community_add_reply(uuid, uuid, text), community_delete(uuid, uuid),
  community_react(uuid, boolean), community_report(text, text, uuid, uuid), community_block(uuid, uuid),
  community_blocked(), community_unblock(uuid) to authenticated;
