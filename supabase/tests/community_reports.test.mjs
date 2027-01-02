// Reporting, blocking and banning in the community (migration 0012), in the order a person really taps them.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { after, before, beforeEach, test } from 'node:test';
import { ANON_KEY, startLocalBackend } from '../local/server.mjs';

let backend;
const log = console.log;
before(async () => { console.log = () => {}; backend = await startLocalBackend(); });
after(async () => { await backend.close(); console.log = log; });

const sql = async (query, values) => (await backend.db.query(query, values)).rows;
async function http(path, token, body) {
  const res = await fetch(backend.url + path, {
    method: 'POST', body: JSON.stringify(body),
    headers: { apikey: ANON_KEY, Authorization: `Bearer ${token ?? ANON_KEY}`, 'Content-Type': 'application/json' },
  });
  const text = await res.text();
  return { status: res.status, body: text ? JSON.parse(text) : null, text };
}
const rpc = (user, name, args = {}) => http(`/rest/v1/rpc/community_${name}`, user.token, args);
async function ok(user, name, args) {
  const res = await rpc(user, name, args);
  assert.ok(res.status < 300, `${name}: ${res.text}`);
  return res.body;
}
async function refused(user, name, args, why) {
  const res = await rpc(user, name, args);
  assert.ok(res.status >= 400, `${name} was allowed`);
  assert.match(res.text, why);
}

let count = 0;
async function account() {
  const n = ++count;
  const { body } = await http('/auth/v1/signup', null,
    { email: `mail-${n}@example.com`, password: 'password123', data: { role: 'patient', full_name: `Realname Number${n}` } });
  const user = { id: body.user.id, token: body.access_token, name: `Walker ${n}` };
  await sql(`update profiles set birth_date = current_date - interval '40 years' where id = $1`, [user.id]);
  await ok(user, 'join', { new_name: user.name, accept_guidelines: true });
  return user;
}
async function post(user) {
  const id = randomUUID();
  await ok(user, 'add_post', { new_id: id, in_topic: 'general', new_title: 'A title', new_body: `Text ${id.replace(/\d/g, 'x')}` });  // ten digits in a row read as a phone number
  return id;
}
async function reply(user, postId) {
  const id = randomUUID();
  await ok(user, 'add_reply', { new_id: id, which_post: postId, new_body: 'A reply' });
  return id;
}
const sees = async (user, id) => (await ok(user, 'feed')).some((p) => p.id === id);
const blocked = async (user) => (await ok(user, 'blocked')).map((b) => b.name);

let ann, ben, cat, dan;
beforeEach(async () => { [ann, ben, cat, dan] = [await account(), await account(), await account(), await account()]; });

test('the third person to report can still block the author', async () => {
  const id = await post(ann);
  const bad = await reply(ann, await post(ben));
  for (const target of [{ which_post: id }, { which_reply: bad }]) {
    for (const user of [ben, cat, dan]) await ok(user, 'report', { why: 'harassment', ...target });
  }
  await ok(dan, 'block', { which_post: id });
  assert.deepEqual(await blocked(dan), [ann.name]);
  await ok(cat, 'block', { which_reply: bad });
  assert.deepEqual(await blocked(cat), [ann.name]);
});

test('sending a report and a block again after a lost answer works', async () => {
  const id = await post(ann);
  for (const user of [ben, cat, dan]) await ok(user, 'report', { why: 'spam', which_post: id });
  await ok(dan, 'report', { why: 'spam', which_post: id });
  await ok(dan, 'block', { which_post: id });
  await ok(dan, 'block', { which_post: id });
  assert.deepEqual(await blocked(dan), [ann.name]);
});

test('blocking says nothing about things that are gone, and nobody can block themselves', async () => {
  const id = await post(ann);
  await refused(ann, 'block', { which_post: id }, /yourself/);
  await ok(ann, 'delete', { which_post: id });
  await refused(ben, 'block', { which_post: id }, /isn't available/);
  await refused(ben, 'block', { which_reply: randomUUID() }, /isn't available/);
  await refused(ben, 'block', {}, /Choose/);
});

test('what someone was banned for stays hidden when the ban ends; the rest comes back', async () => {
  const [bad, fine] = [await post(ann), await post(ann)];
  const badReply = await reply(ann, await post(ben));
  await ok(ben, 'report', { why: 'harassment', which_post: bad });
  await ok(ben, 'report', { why: 'harassment', which_reply: badReply });
  const [{ id }] = await sql('select id from community_reports where post_id = $1', [bad]);
  await sql(`select community_ban($1, 'insults', 7)`, [id]);
  await sql(`update community_bans set until = now() - interval '1 minute' where user_id = $1`, [ann.id]);
  assert.equal(await sees(cat, fine), true);
  assert.equal(await sees(cat, bad), false);
  assert.ok((await sql('select hidden_at from community_replies where id = $1', [badReply]))[0].hidden_at);
  await sql('select community_moderate($1, false)', [bad]);
  assert.equal(await sees(cat, bad), true, 'a moderator can still bring it back');
});
