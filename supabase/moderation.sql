-- Moderating the community. How and when: docs/COMMUNITY.md.
-- Run in the Supabase SQL editor: copy one query at a time, and replace what's in <angle brackets>.
-- None of this can be done from the app or with the app's key.

-- 1. REPORTS WAITING FOR YOU, oldest first. Answer each within 24 hours. Look at self_harm first.
select r.id as report_id, now() - r.created_at > interval '24 hours' as overdue, r.created_at, r.reason, r.note,
       r.author_name, r.reported_text, coalesce(r.post_id, r.reply_id) as item_id,
       case when coalesce(r.post_id, r.reply_id) is null then 'deleted by its author'
            when coalesce(p.hidden_at, a.hidden_at) is not null then 'hidden' else 'visible' end as now_it_is,
       (select count(*) from community_reports o where o.author_id = r.author_id) as reports_about_author
  from community_reports r
  left join community_posts p on p.id = r.post_id
  left join community_replies a on a.id = r.reply_id
 where r.resolved_at is null
 order by r.reason <> 'self_harm', r.created_at;

-- 2. IT BREAKS THE GUIDELINES: hide it for everyone. This also closes its reports.
-- select community_moderate('<item_id>', true);

-- 3. IT'S FINE: show it again (if three reports had hidden it). This also closes its reports.
-- select community_moderate('<item_id>', false);

-- 4. BAN THE AUTHOR of a reported post. Everything they wrote disappears and they can't come back in.
--    For good:
-- select community_ban('<report_id>', '<why, for your own notes>');
--    For 7 days (what was reported stays hidden afterwards; query 3 shows it again):
-- select community_ban('<report_id>', '<why, for your own notes>', 7);

-- 5. CLOSE A REPORT whose post is already deleted:
-- update community_reports set resolved_at = now(), resolution = 'deleted by author' where id = '<report_id>';

-- 6. WHO IS BANNED, and ending a ban:
-- select user_id, display_name, reason, banned_at, until from community_bans order by banned_at desc;
-- delete from community_bans where user_id = '<user_id>';

-- 7. THE LATEST POSTS AND REPLIES, to look around:
-- select 'post' as kind, p.id as item_id, p.created_at, m.display_name, p.topic, p.title || E'\n' || p.body as text, p.hidden_at
--   from community_posts p join community_members m on m.id = p.member_id
-- union all
-- select 'reply', r.id, r.created_at, m.display_name, null, r.body, r.hidden_at
--   from community_replies r join community_members m on m.id = r.member_id
--  order by created_at desc limit 50;

-- 8. A BAD DISPLAY NAME: give the member a new one.
-- update community_members set display_name = '<Member 1234>' where display_name = '<the bad name>';

-- 9. THE WORD FILTER. Whole words, in lower case. Words for body parts, symptoms, sex and dying must stay allowed.
-- select pattern from community_filter order by pattern;
-- insert into community_filter (pattern) values ('<word>');
-- delete from community_filter where pattern = '<word>';

-- 10. ONCE A MONTH: delete closed reports older than 6 months, which the privacy policy promises.
-- delete from community_reports where resolved_at < now() - interval '6 months';
