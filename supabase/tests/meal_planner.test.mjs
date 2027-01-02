// The meal planner (migration 0014) over HTTP, the way the app or someone with the app's public key would use it.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { after, before, test } from 'node:test';
import { ANON_KEY, startLocalBackend } from '../local/server.mjs';

let backend, ann, ben, doctor;
const log = console.log;
const sql = async (query, values) => (await backend.db.query(query, values)).rows;

before(async () => {
  console.log = () => {};
  backend = await startLocalBackend();
  // As on Supabase, where the app's roles may use every new table until a migration says otherwise; then run it again.
  await sql('grant all on meal_plan_entries to anon, authenticated');
  await backend.db.exec(readFileSync(new URL('../migrations/0014_meal_planner.sql', import.meta.url), 'utf8'));
  [ann, ben, doctor] = [await account(), await account(), await account('doctor')];
});
after(async () => { await backend.close(); console.log = log; });

async function http(method, path, token, body, prefer = '') {
  const res = await fetch(backend.url + path, {
    method, body: body && JSON.stringify(body),
    headers: { apikey: ANON_KEY, Authorization: `Bearer ${token ?? ANON_KEY}`, 'Content-Type': 'application/json', Prefer: prefer },
  });
  const text = await res.text();
  return { status: res.status, body: text ? JSON.parse(text) : null, text };
}
async function account(role = 'patient') {
  const { body } = await http('POST', '/auth/v1/signup', null,
    { email: `${randomUUID()}@example.com`, password: 'password123', data: { role, full_name: 'Planner Test' } });
  return { id: body.user.id, token: body.access_token };
}

const TABLE = '/rest/v1/meal_plan_entries';
const entry = (user, more = {}) => ({
  id: randomUUID(), user_id: user.id, day: '2027-01-04', meal: 'dinner', name: 'Red lentil and carrot soup', servings: 1.5,
  source_ref: 'recipe:red-lentil-carrot-soup', per_serving: { kcal: 310, protein_g: 16 }, eaten: false, ...more,
});
async function add(user, more) {
  const row = entry(user, more);
  const res = await http('POST', TABLE, user.token, row);
  assert.equal(res.status, 201, res.text);
  return row;
}
const read = async (user, id) => (await http('GET', `${TABLE}?id=eq.${id}&select=*`, user?.token)).body;

test('planning, moving, marking as eaten and removing', async () => {
  const row = await add(ann);
  const [saved] = await read(ann, row.id);
  assert.deepEqual([saved.day, saved.meal, Number(saved.servings), saved.per_serving.kcal, saved.eaten], ['2027-01-04', 'dinner', 1.5, 310, false]);
  const moved = await http('PATCH', `${TABLE}?id=eq.${row.id}`, ann.token, { day: '2027-01-06', meal: 'lunch' });
  assert.ok(moved.status < 300, moved.text);
  assert.ok((await http('PATCH', `${TABLE}?id=eq.${row.id}`, ann.token, { eaten: true })).status < 300);
  const week = (await http('GET', `${TABLE}?user_id=eq.${ann.id}&day=in.(2027-01-04,2027-01-06)&order=created_at`, ann.token)).body;
  assert.deepEqual(week.map((r) => [r.id, r.day, r.meal, r.eaten]), [[row.id, '2027-01-06', 'lunch', true]]);
  await http('DELETE', `${TABLE}?id=eq.${row.id}`, ann.token);
  assert.deepEqual(await read(ann, row.id), []);
});

test('adding the same rows again changes nothing', async () => {
  const rows = [entry(ann), entry(ann, { name: 'Dinner at a friend’s', source_ref: null, per_serving: null })];
  for (let i = 0; i < 2; i++) {
    const res = await http('POST', `${TABLE}?on_conflict=id`, ann.token, rows, 'resolution=ignore-duplicates,return=minimal');
    assert.equal(res.status, 201, res.text);
  }
  assert.equal((await sql('select count(*)::int as n from meal_plan_entries where id = any($1)', [rows.map((r) => r.id)]))[0].n, 2);
});

test('"I ate this" logs to the diary once, whatever is tapped twice', async () => {
  const row = await add(ann);
  const food = { id: row.id, user_id: ann.id, logged_at: '2027-01-04T12:00:00Z', meal: 'dinner', name: row.name, servings: 1.5, kcal: 310, source: 'manual' };
  const save = () => http('POST', '/rest/v1/food_logs?on_conflict=id', ann.token, food, 'resolution=ignore-duplicates,return=representation');
  assert.equal((await save()).body.length, 1);
  assert.equal((await save()).body.length, 0);
});

test('nobody else can read, change, delete or add to a plan', async () => {
  const row = await add(ann);
  assert.deepEqual(await read(ben, row.id), []);
  await http('PATCH', `${TABLE}?id=eq.${row.id}`, ben.token, { name: 'Mine now' });
  await http('DELETE', `${TABLE}?id=eq.${row.id}`, ben.token);
  assert.equal((await read(ann, row.id))[0].name, row.name);
  assert.equal((await http('POST', TABLE, ben.token, entry(ann))).status, 403);
  // An entry can't be handed to someone else either, nor taken over by adding it again.
  assert.equal((await http('PATCH', `${TABLE}?id=eq.${row.id}`, ann.token, { user_id: ben.id })).status, 403);
  await http('POST', `${TABLE}?on_conflict=id`, ben.token, entry(ben, { id: row.id }), 'resolution=ignore-duplicates,return=minimal');
  assert.equal((await sql('select user_id from meal_plan_entries where id = $1', [row.id]))[0].user_id, ann.id);
});

test('signed out, there is nothing to read or write', async () => {
  const row = await add(ann);
  assert.equal((await http('GET', `${TABLE}?id=eq.${row.id}`, null)).status, 401);
  assert.equal((await http('POST', TABLE, null, entry(ann))).status, 401);
});

test("a doctor the patient shares with reads the diary but not the plan", async () => {
  await sql(`update profiles set verified_at = now(), license_number = 'X1' where id = $1`, [doctor.id]);
  await sql(`insert into care_links (doctor_id, patient_id, status) values ($1, $2, 'accepted')`, [doctor.id, ann.id]);
  const row = await add(ann);
  const policies = await sql(`select policyname, qual from pg_policies where tablename = 'meal_plan_entries'`);
  assert.equal(policies.length, 1);
  assert.ok(!policies[0].qual.includes('is_doctor_of'));
  // Even past the second sign-in step.
  const seen = await backend.db.transaction(async (tx) => {
    await tx.query(`select set_config('request.jwt.claims', $1, true)`, [JSON.stringify({ sub: doctor.id, role: 'authenticated', aal: 'aal2' })]);
    await tx.exec('set local role authenticated');
    return {
      allowed: (await tx.query('select is_doctor_of($1) as yes', [ann.id])).rows[0].yes,
      rows: (await tx.query('select * from meal_plan_entries where id = $1', [row.id])).rows,
    };
  });
  assert.deepEqual(seen, { allowed: true, rows: [] });
});

test('nonsense is refused', async () => {
  for (const bad of [{ servings: 0 }, { servings: 51 }, { servings: 'NaN' }, { meal: 'brunch' }, { name: '' }, { name: 'x'.repeat(201) },
    { per_serving: [1] }, { per_serving: { note: 'x'.repeat(1001) } }, { source_ref: 'x'.repeat(201) }]) {
    const res = await http('POST', TABLE, ann.token, entry(ann, bad));
    assert.equal(res.status, 400, JSON.stringify(bad).slice(0, 60));
  }
});

test('the plan goes with the account', async () => {
  const user = await account();
  const row = await add(user);
  const res = await http('POST', '/rest/v1/rpc/delete_my_account', user.token, {});
  assert.ok(res.status < 300, res.text);
  assert.deepEqual(await sql('select id from meal_plan_entries where id = $1', [row.id]), []);
});
