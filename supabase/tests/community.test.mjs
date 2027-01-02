// The community (migration 0012) over HTTP, the way the app or an attacker with the app's public key would use it.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { after, beforeEach, before, test } from 'node:test';
import { ANON_KEY, startLocalBackend } from '../local/server.mjs';

let backend;
const log = console.log;
before(async () => {
  console.log = () => {};
  backend = await startLocalBackend();
  // As on Supabase, where the app's roles may call every new function until a migration says otherwise; then run it again.
  await sql('drop function community_ban(uuid, text, integer), community_moderate(uuid, boolean), community_can_see(uuid, uuid)');
  await sql('alter default privileges in schema public grant all on functions to anon, authenticated');
  await sql('alter default privileges in schema public grant all on tables to anon, authenticated');
  await backend.db.exec(readFileSync(new URL('../migrations/0012_community.sql', import.meta.url), 'utf8'));
});
after(async () => { await backend.close(); console.log = log; });

const sql = async (query, values) => (await backend.db.query(query, values)).rows;
async function http(method, path, token, body) {
  const res = await fetch(backend.url + path, {
    method, body: body && JSON.stringify(body),
    headers: { apikey: ANON_KEY, Authorization: `Bearer ${token ?? ANON_KEY}`, 'Content-Type': 'application/json' },
  });
  const text = await res.text();
  return { status: res.status, body: text ? JSON.parse(text) : null, text };
}
const rpc = (token, name, args = {}) => http('POST', `/rest/v1/rpc/community_${name}`, token, args);
/** A call that must work. */
async function ok(token, name, args) {
  const res = await rpc(token, name, args);
  assert.ok(res.status < 300, `${name}: ${res.text}`);
  return res.body;
}
/** A call that must be refused, with a message that says why. */
async function refused(token, name, args, why) {
  const res = await rpc(token, name, args);
  assert.ok(res.status >= 400, `${name} was allowed`);
  assert.match(res.text, why);
}

let count = 0;
/** A new account. `years` is the age; null leaves the birth date out. */
async function account({ role = 'patient', years = 40, join = true } = {}) {
  const n = ++count;
  const email = `secret-mail-${n}@example.com`;
  const fullName = `Realname Number${n}`;
  const { body } = await http('POST', '/auth/v1/signup', null, { email, password: 'password123', data: { role, full_name: fullName } });
  const user = { id: body.user.id, token: body.access_token, email, fullName, name: `Walker ${n}` };
  if (years !== null) await sql(`update profiles set birth_date = current_date - make_interval(years => $2), conditions = '{ckd}' where id = $1`, [user.id, years]);
  if (join) await ok(user.token, 'join', { new_name: user.name, accept_guidelines: true });
  return user;
}
async function post(user, { topic = 'general', title = 'A title', body = `Text ${randomUUID().replace(/\d/g, 'x')}` } = {}) {  // ten digits in a row read as a phone number
  const id = randomUUID();
  await ok(user.token, 'add_post', { new_id: id, in_topic: topic, new_title: title, new_body: body });
  return id;
}
async function reply(user, postId, body = 'A reply') {
  const id = randomUUID();
  await ok(user.token, 'add_reply', { new_id: id, which_post: postId, new_body: body });
  return id;
}
const sees = async (user, id) => (await ok(user.token, 'feed')).some((p) => p.id === id);
const report = (user, target, why = 'spam') => ok(user.token, 'report', { why, ...target });

let ann, ben;
beforeEach(async () => { [ann, ben] = [await account(), await account()]; });

test('joining, posting, replying and supporting', async () => {
  const id = await post(ann, { topic: 'recipes', title: 'Soup', body: 'x'.repeat(50) + ' ' + 'word '.repeat(100) });
  await reply(ben, id, 'Thank you');
  await ok(ben.token, 'react', { which_post: id, supported: true });
  await ok(ben.token, 'react', { which_post: id, supported: true });
  const [inFeed] = await ok(ben.token, 'feed', { only_topic: 'recipes' });
  assert.equal(inFeed.body.length, 300, 'the feed has the start of the text');
  const whole = await ok(ben.token, 'read_post', { which_post: id });
  assert.deepEqual([whole.author, whole.mine, whole.reactions, whole.reacted, whole.replies, whole.edited, whole.hidden], [ann.name, false, 1, true, 1, false, false]);
  assert.ok(whole.body.length > 500);
  const replies = await ok(ann.token, 'read_replies', { which_post: id });
  assert.deepEqual(replies.map((r) => [r.author, r.body, r.mine]), [[ben.name, 'Thank you', false]]);
  await ok(ben.token, 'react', { which_post: id, supported: false });
  assert.equal((await ok(ann.token, 'read_post', { which_post: id })).reactions, 0);
  await refused(ann.token, 'react', { which_post: id, supported: true }, /your own post/);
  assert.ok((await ok(ann.token, 'feed', { only_topic: 'ckd' })).every((p) => p.id !== id));
});

test('the feed is newest first and pages without gaps', async () => {
  const wanted = [];
  for (const user of [ann, ben, await account()]) for (let i = 0; i < 5; i++) wanted.unshift(await post(user, { topic: 'eoe' }));
  for (const user of [await account(), await account()]) for (let i = 0; i < 5; i++) wanted.unshift(await post(user, { topic: 'eoe' }));
  const first = await ok(ann.token, 'feed', { only_topic: 'eoe', before_seq: null });
  const second = await ok(ann.token, 'feed', { only_topic: 'eoe', before_seq: first.at(-1).seq });
  assert.deepEqual([first.length, second.length], [20, 5]);
  assert.deepEqual([...first, ...second].map((p) => p.id), wanted);
});

test('nothing the app can ask for says who someone is', async () => {
  const id = await post(ann);
  const replyId = await reply(ann, id);
  await ok(ben.token, 'react', { which_post: id, supported: true });
  await ok(ben.token, 'report', { why: 'other', details: 'hm', which_post: id });
  await ok(ben.token, 'block', { which_reply: replyId });
  const blocked = (await ok(ben.token, 'blocked')).map((b) => b.name);
  assert.deepEqual(blocked, [ann.name]);
  const [{ id: member }] = await sql('select id from community_members where user_id = $1', [ann.id]);
  const other = await account();
  const answers = [await rpc(ben.token, 'blocked'), await rpc(other.token, 'feed'), await rpc(other.token, 'read_post', { which_post: id }),
    await rpc(other.token, 'read_replies', { which_post: id }), await rpc(other.token, 'status')];
  for (const { text } of answers) {
    for (const secret of [ann.id, member, ann.email, ann.fullName, 'birth', ben.id, ben.name, 'ckd']) assert.ok(!text.includes(secret), secret);
  }
  assert.deepEqual(Object.keys(answers[2].body).sort(),
    ['author', 'body', 'created_at', 'edited', 'hidden', 'id', 'mine', 'reacted', 'reactions', 'replies', 'seq', 'title', 'topic']);
});

test('the tables and the inner functions are closed to the app, signed in or not', async () => {
  await post(ann);
  const tables = (await sql(`select relname from pg_class where relname like 'community%' and relkind = 'r'`)).map((r) => r.relname);
  assert.equal(tables.length, 9);
  for (const table of tables) {
    const [{ open }] = await sql(`select relrowsecurity = false as open from pg_class where relname = $1`, [table]);
    assert.equal(open, false, `${table} has no row-level security`);
    for (const token of [ben.token, null]) {
      for (const [method, body] of [['GET'], ['DELETE'], ['POST', table === 'community_filter' ? { pattern: 'x' } : {}]]) {
        const { status } = await http(method, `/rest/v1/${table}${method === 'POST' ? '' : '?select=*'}`, token, body);
        assert.ok(status >= 400, `${method} ${table}: ${status}`);
      }
      const roles = await sql(`select has_table_privilege($1, $2, 'select, insert, update, delete') as any`, [token ? 'authenticated' : 'anon', table]);
      assert.equal(roles[0].any, false, table);
    }
  }
  const callable = async (role) => (await sql(`select proname from pg_proc where pronamespace = 'public'::regnamespace
    and proname like 'community%' and has_function_privilege($1, oid, 'execute') order by 1`, [role])).map((r) => r.proname.slice(10));
  assert.deepEqual(await callable('anon'), []);
  assert.deepEqual(await callable('authenticated'), ['add_post', 'add_reply', 'block', 'blocked', 'delete', 'edit_post', 'feed', 'join', 'leave',
    'react', 'read_post', 'read_replies', 'report', 'status', 'unblock']);
  await refused(ben.token, 'moderate', { item: randomUUID(), hide: false }, /42501/);
  await refused(ben.token, 'ban', { report: randomUUID(), why: 'x' }, /42501/);
  await refused(null, 'feed', {}, /42501/);
});

test('doctors, people under 18, people without a birth date and people who have not joined are kept out', async () => {
  const id = await post(ann);
  const cases = [[{ role: 'doctor' }, 'not_patient', /for patients only/], [{ years: 17 }, 'under_18', /18 or over/],
    [{ years: null }, 'no_birth_date', /birth date/]];
  for (const [who, status, why] of cases) {
    const user = await account({ ...who, join: false });
    assert.equal((await ok(user.token, 'status')).status, status);
    await refused(user.token, 'join', { new_name: 'Someone New', accept_guidelines: true }, why);
    await refused(user.token, 'feed', {}, why);
    await refused(user.token, 'read_post', { which_post: id }, why);
    await refused(user.token, 'add_post', { new_id: randomUUID(), in_topic: 'general', new_title: 'Hello', new_body: 'Hi' }, why);
  }
  const birthday = await account({ years: 18, join: false });
  await refused(birthday.token, 'feed', {}, /Join the community first/);
  await refused(birthday.token, 'join', { new_name: 'Eighteen', accept_guidelines: false }, /guidelines/);
  await ok(birthday.token, 'join', { new_name: 'Eighteen', accept_guidelines: true });
  assert.deepEqual(await ok(birthday.token, 'status'), { status: 'joined', display_name: 'Eighteen' });
  // Someone who corrects their age after joining loses access, and their posts go.
  const own = await post(birthday);
  await sql(`update profiles set birth_date = current_date - interval '16 years' where id = $1`, [birthday.id]);
  await refused(birthday.token, 'feed', {}, /18 or over/);
  assert.equal(await sees(ann, own), false);
});

test('display names: unique however they are written, and not a real name, an email, a doctor or an insult', async () => {
  const user = await account({ join: false });
  const join = (new_name) => ({ new_name, accept_guidelines: true });
  await ok((await account({ join: false })).token, 'join', join('Sunny Walker'));
  for (const name of ['Sunny Walker', 'sunny walker', 'SUNNY_WALKER', 'sunnywalker', 'Sunny.Walker']) await refused(user.token, 'join', join(name), /taken/);
  for (const name of [user.fullName, user.fullName.toUpperCase(), user.email.split('@')[0]]) await refused(user.token, 'join', join(name), /real name/);
  for (const name of ['Dr. Smith', 'NutraVision Team', 'moderator1', 'The Doctor']) await refused(user.token, 'join', join(name), /mistaken/);
  for (const name of ['ab', '', 'x'.repeat(25), 'Sunny\nRain', 'Ѕunny Rain', 'Sunny\u200bRain', '<b>Hi</b>', 'me@example.com']) {
    await refused(user.token, 'join', join(name), /3 to 24|can't be posted/);
  }
  await refused(user.token, 'join', join('a retard 99'), /aren't allowed/);
  await ok(user.token, 'join', join('  Dr1ven   Cook '));
  await ok(user.token, 'join', join('Another'));  // a retry changes nothing
  assert.equal((await ok(user.token, 'status')).display_name, 'Dr1ven Cook');
});

test('nobody can edit, delete or overwrite what someone else wrote', async () => {
  const id = await post(ann, { title: 'Mine', body: 'My words' });
  const replyId = await reply(ann, id, 'My reply');
  await refused(ben.token, 'edit_post', { which_post: id, new_title: 'Changed', new_body: 'Changed' }, /can't edit/);
  await ok(ben.token, 'delete', { which_post: id, which_reply: replyId });
  // Sending a new post with someone else's id.
  assert.ok((await rpc(ben.token, 'add_post', { new_id: id, in_topic: 'general', new_title: 'Changed', new_body: 'Changed' })).status >= 400);
  const [now] = await sql('select title, body from community_posts where id = $1', [id]);
  assert.deepEqual(now, { title: 'Mine', body: 'My words' });
  assert.equal((await ok(ben.token, 'read_replies', { which_post: id })).length, 1);

  await ok(ann.token, 'edit_post', { which_post: id, new_title: 'Mine', new_body: 'Better words' });
  const edited = await ok(ben.token, 'read_post', { which_post: id });
  assert.deepEqual([edited.body, edited.edited], ['Better words', true]);
  await refused(ann.token, 'edit_post', { which_post: id, new_title: 'Mine', new_body: 'See www.example.com' }, /Links/);
  await ok(ann.token, 'delete', { which_reply: replyId });
  assert.equal((await ok(ben.token, 'read_post', { which_post: id })).replies, 0);
  await ok(ann.token, 'delete', { which_post: id });
  await refused(ben.token, 'read_post', { which_post: id }, /isn't available/);
});

test('sending the same post or reply again stores it once, and the same text twice is refused', async () => {
  const args = { new_id: randomUUID(), in_topic: 'general', new_title: 'Once', new_body: 'Only once' };
  await ok(ann.token, 'add_post', args);
  await ok(ann.token, 'add_post', args);
  const again = { new_id: randomUUID(), which_post: args.new_id, new_body: 'Hello' };
  await ok(ben.token, 'add_reply', again);
  await ok(ben.token, 'add_reply', again);
  assert.equal((await sql('select 1 from community_replies where post_id = $1', [args.new_id])).length, 1);
  await refused(ann.token, 'add_post', { ...args, new_id: randomUUID(), new_body: 'ONLY once ' }, /already posted/);
});

test('blocking hides both people from each other everywhere, and leaving does not get around it', async () => {
  const cat = await account();
  const annPost = await post(ann);
  const benPost = await post(ben);
  const catPost = await post(cat);
  await reply(ann, catPost);
  await reply(ben, catPost);
  await ok(ann.token, 'block', { which_post: benPost });
  await ok(ann.token, 'block', { which_post: catPost });
  await ok(ann.token, 'unblock', { which_block: (await ok(ann.token, 'blocked')).find((b) => b.name === cat.name).id });
  for (const [viewer, hidden] of [[ann, benPost], [ben, annPost]]) {
    assert.equal(await sees(viewer, hidden), false);
    assert.equal(await sees(viewer, catPost), true);
    await refused(viewer.token, 'read_post', { which_post: hidden }, /isn't available/);
    await refused(viewer.token, 'read_replies', { which_post: hidden }, /isn't available/);
    await refused(viewer.token, 'add_reply', { new_id: randomUUID(), which_post: hidden, new_body: 'Hi' }, /isn't available/);
    await refused(viewer.token, 'react', { which_post: hidden, supported: true }, /isn't available/);
    const thread = await ok(viewer.token, 'read_replies', { which_post: catPost });
    assert.deepEqual(thread.map((r) => r.author), [viewer.name]);
    assert.equal((await ok(viewer.token, 'read_post', { which_post: catPost })).replies, 1);
  }
  assert.equal((await ok(cat.token, 'read_replies', { which_post: catPost })).length, 2);
  assert.deepEqual(await ok(ben.token, 'blocked'), [], 'the blocked person is not told');

  await ok(ben.token, 'leave');
  await ok(ben.token, 'join', { new_name: 'Ben Again', accept_guidelines: true });
  const back = await post(ben);
  assert.equal(await sees(ann, back), false);
  const [block] = await ok(ann.token, 'blocked');
  assert.equal(block.name, ben.name, "the new name isn't given away");
  await ok(cat.token, 'unblock', { which_block: block.id });
  assert.equal(await sees(ann, back), false, "only the person who blocked can unblock");
  await ok(ann.token, 'unblock', { which_block: block.id });
  assert.equal(await sees(ann, back), true);
  await refused(ann.token, 'block', { which_post: annPost }, /yourself/);
});

test('three people hide a post, one person cannot, and only a moderator brings it back', async () => {
  const id = await post(ann);
  const [c, d] = [await account(), await account()];
  for (let i = 0; i < 4; i++) await report(ben, { which_post: id });
  await ok(ben.token, 'leave');  // and under another name
  await ok(ben.token, 'join', { new_name: 'Ben Returns', accept_guidelines: true });
  await report(ben, { which_post: id });
  await report(c, { which_post: id });
  assert.equal(await sees(c, id), true, 'two people are not enough');
  await report(d, { which_post: id });
  for (const user of [ben, c, d]) assert.equal(await sees(user, id), false);
  await refused(c.token, 'read_post', { which_post: id }, /isn't available/);
  await refused(c.token, 'add_reply', { new_id: randomUUID(), which_post: id, new_body: 'Hi' }, /isn't available/);

  // The author sees that it's hidden, and can't change it, answer under it or bring it back.
  assert.equal((await ok(ann.token, 'read_post', { which_post: id })).hidden, true);
  await refused(ann.token, 'edit_post', { which_post: id, new_title: 'New', new_body: 'New' }, /can't edit/);
  await refused(ann.token, 'add_reply', { new_id: randomUUID(), which_post: id, new_body: 'Hi' }, /hidden/);

  await sql('select community_moderate($1, false)', [id]);
  assert.equal(await sees(c, id), true);
  await report(c, { which_post: id });
  assert.equal(await sees(c, id), true, 'closed reports do not count again');
  await sql('select community_moderate($1, true)', [id]);
  assert.equal(await sees(c, id), false);
  assert.equal((await sql('select 1 from community_reports where post_id = $1 and resolved_at is null', [id])).length, 0);
});

test('reports: a reply can be hidden too, nonsense is refused, and deleting the post keeps the evidence', async () => {
  const id = await post(ann);
  const bad = await reply(ben, id, 'Bad words');
  const [c, d] = [await account(), await account()];
  for (const user of [ann, c, d]) await report(user, { which_reply: bad }, 'harassment');
  assert.deepEqual(await ok(c.token, 'read_replies', { which_post: id }), []);
  assert.equal((await ok(ann.token, 'read_post', { which_post: id })).replies, 0);
  await refused(ben.token, 'report', { why: 'spam', which_reply: bad }, /yourself/);
  await refused(c.token, 'report', { why: 'spam' }, /Choose/);
  await refused(c.token, 'report', { why: 'spam', which_post: randomUUID() }, /isn't available/);
  assert.ok((await rpc(c.token, 'report', { why: 'because', which_post: id })).status >= 400);

  await ok(ben.token, 'delete', { which_reply: bad });
  const kept = await sql(`select reported_text, author_name from community_reports where author_id = $1`, [ben.id]);
  assert.deepEqual(kept[0], { reported_text: 'Bad words', author_name: ben.name });
  assert.equal(kept.length, 3);
});

test('a ban hides everything they wrote and survives leaving; it can end', async () => {
  const id = await post(ann);
  await report(ben, { which_post: id });
  const [{ id: reportId }] = await sql('select id from community_reports where post_id = $1', [id]);
  await sql(`select community_ban($1, 'insults', 7)`, [reportId]);
  const banned = /guidelines were broken/;
  assert.equal(await sees(ben, id), false);
  assert.equal((await ok(ann.token, 'status')).status, 'banned');
  await refused(ann.token, 'add_post', { new_id: randomUUID(), in_topic: 'general', new_title: 'Hello', new_body: 'Hi' }, banned);
  await refused(ann.token, 'feed', {}, banned);
  await refused(ann.token, 'delete', { which_post: id }, banned);
  await ok(ann.token, 'leave');
  await refused(ann.token, 'join', { new_name: 'Fresh Start', accept_guidelines: true }, banned);
  await sql(`update community_bans set until = now() - interval '1 minute' where user_id = $1`, [ann.id]);
  await ok(ann.token, 'join', { new_name: 'Fresh Start', accept_guidelines: true });
  await sql(`select community_ban($1, 'again')`, [reportId]);
  assert.equal((await sql('select until from community_bans where user_id = $1', [ann.id]))[0].until, null);
});

test('there is a limit to how much one account can post, also after leaving', async () => {
  for (let i = 0; i < 5; i++) await post(ann);
  await ok(ann.token, 'leave');
  await ok(ann.token, 'join', { new_name: 'Fast Poster', accept_guidelines: true });
  const next = { new_id: randomUUID(), in_topic: 'general', new_title: 'Six', new_body: 'The sixth' };
  await refused(ann.token, 'add_post', next, /wait a while/);
  await sql(`update community_activity set at = at - interval '2 hours' where user_id = $1`, [ann.id]);
  await ok(ann.token, 'add_post', next);
});

test('lengths and topics are checked', async () => {
  const args = { new_id: randomUUID(), in_topic: 'general', new_title: 'Hello', new_body: 'Hi' };
  await refused(ann.token, 'add_post', { ...args, new_title: ' a ' }, /title/);
  await refused(ann.token, 'add_post', { ...args, new_title: 'a'.repeat(121) }, /title/);
  await refused(ann.token, 'add_post', { ...args, new_body: '  \n ' }, /needs 1/);
  await refused(ann.token, 'add_post', { ...args, new_body: '\u200b\u200b' }, /Write something/);
  await refused(ann.token, 'add_post', { ...args, new_body: 'ab '.repeat(1400) }, /4,000/);
  await refused(ann.token, 'add_post', { ...args, in_topic: 'politics' }, /check constraint/);
  const id = await post(ann);
  await refused(ann.token, 'add_reply', { new_id: randomUUID(), which_post: id, new_body: 'ab '.repeat(700) }, /2,000/);
});

test('the filter stops links, contact details, slurs and spam, but not talk about health', async () => {
  const allowed = async (text) => { try { await sql('select community_check($1)', [text]); return true; } catch { return false; } };
  for (const text of ['See https://example.com', 'go to WWW.example.org now', 'cheap-pills.com', 'bit.ly/abc', 't.me/abc', 'ｅｘａｍｐｌｅ.com',
    'exam\u200bple.com', 'write to me@example.com', 'call (555) 123-4567', 'call 555-123-4567', '5551234567',
    'you nigger', 'N1GG3R', 'niggggger', 'such a retard', 'kys', 'go kill yourself', 'thinspo', 'pro-ana tips', 'text me on WhatsApp',
    'use my promo code', 'Ozempic for sale', '\u200b']) {
    assert.equal(await allowed(text), false, text);
  }
  for (const text of ['My breast cancer came back and sex hurts.', 'Blood in my stool, rectal bleeding, an anal fissure', 'Erectile dysfunction from beta blockers',
    'I wanted to kill myself last year. I got help.', 'I have anorexia and I am recovering', 'Fiber retards absorption', 'vaginal dryness, penis, testicular pain',
    'BP 120/80, then 135/85 mmHg', 'Glucose 110 120 135 142 150 before meals', '1,500-2,000 mg sodium', 'A1c 6.5% and 7.2 mmol/L', 'I ate 3.5 oz.Then rice.',
    'e.g. oats, i.e. porridge', 'Insulin is so expensive, 1 mg/kg/day', 'Spic and span kitchen', 'Is it OK without a prescription?', 'Diarrhea!!!!!! Ugh 😩', '2026-12-30 08:30']) {
    assert.equal(await allowed(text), true, text);
  }
});

test('leaving or deleting the account removes the posts, and someone else deleting theirs keeps the report', async () => {
  const id = await post(ann);
  const benPost = await post(ben);
  await reply(ann, benPost);
  await ok(ann.token, 'react', { which_post: benPost, supported: true });
  await report(ben, { which_post: id });
  await report(ann, { which_post: benPost });
  await ok(ann.token, 'leave');
  assert.equal(await sees(ben, id), false);
  const left = await ok(ben.token, 'read_post', { which_post: benPost });
  assert.deepEqual([left.replies, left.reactions], [0, 0]);
  assert.equal((await http('POST', '/rest/v1/rpc/delete_my_account', ann.token, {})).status, 204);
  assert.equal((await sql('select 1 from community_reports where author_id = $1', [ann.id])).length, 0);
  assert.deepEqual(await sql('select reporter_id from community_reports where post_id = $1', [benPost]), [{ reporter_id: null }]);
  for (const table of ['members', 'bans', 'activity']) assert.equal((await sql(`select 1 from community_${table} where user_id = $1`, [ann.id])).length, 0);
});

test('the queries in moderation.sql run', async () => {
  const id = await post(ann);
  await report(ben, { which_post: id }, 'self_harm');
  const text = readFileSync(new URL('../moderation.sql', import.meta.url), 'utf8');
  const [open] = await sql(text.slice(text.indexOf('select r.id'), text.indexOf('-- 2.')));
  assert.deepEqual([open.reason, open.item_id, open.now_it_is, open.overdue], ['self_harm', id, 'visible', false]);
  const queries = text.slice(text.indexOf('-- 2.')).split('\n').filter((line) => /^-- (select|update|delete|insert|union| |  )/.test(line) && !/^--  {3}/.test(line))
    .map((line) => line.slice(3)).join('\n')
    .replaceAll('<item_id>', id).replaceAll('<report_id>', open.report_id).replaceAll('<user_id>', ann.id);
  await backend.db.exec(`begin; ${queries}; rollback`);
});

test('the topics are the ones in the app', async () => {
  const swift = (file) => readFileSync(new URL(`../../ios/NutraCore/Sources/NutraCore/${file}.swift`, import.meta.url), 'utf8');
  const conditions = [...swift('ConditionCatalog').matchAll(/^ {6}id: "(\w+)"/gm)].map((m) => m[1]).filter((id) => id !== 'general');
  const own = [...swift('Community').matchAll(/CommunityTopic\(id: "(\w+)"/g)].map((m) => m[1]);
  const [{ rule }] = await sql(`select pg_get_constraintdef(oid) as rule from pg_constraint where conname = 'community_posts_topic_check'`);
  assert.deepEqual([...rule.matchAll(/'(\w+)'/g)].map((m) => m[1]).sort(), [...own, ...conditions].sort());
});
