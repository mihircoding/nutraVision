// Fasts, water settings and body measurements (migration 0015) over HTTP, the way the app or an attacker with the app's
// public key would use them.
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
  // As on Supabase, where the app's roles get every new table until a migration says otherwise; then run it again.
  await sql('alter default privileges in schema public grant all on tables to anon, authenticated');
  await sql('grant all on fasts, water_settings, body_measurements to anon, authenticated');
  await backend.db.exec(readFileSync(new URL('../migrations/0015_fasting_water_measurements.sql', import.meta.url), 'utf8'));
  [ann, ben, doctor] = [await account('ann'), await account('ben'), await account('dora', 'doctor')];
  await sql(`update profiles set verified_at = now(), license_number = 'X1' where id = $1`, [doctor.id]);
});
after(async () => { await backend.close(); console.log = log; });

async function http(method, path, token, body) {
  const res = await fetch(backend.url + path, {
    method, body: body && JSON.stringify(body),
    headers: { apikey: ANON_KEY, Authorization: `Bearer ${token ?? ANON_KEY}`, 'Content-Type': 'application/json', Prefer: 'return=representation' },
  });
  const text = await res.text();
  return { status: res.status, body: text ? JSON.parse(text) : null, text };
}
async function account(name, role = 'patient') {
  const { body } = await http('POST', '/auth/v1/signup', null,
    { email: `${name}-${randomUUID()}@example.com`, password: 'password123', data: { role, full_name: name } });
  return { id: body.user.id, token: body.access_token };
}
const rows = async (user, table) => (await http('GET', `/rest/v1/${table}`, user.token)).body;
const insert = (user, table, row) => http('POST', `/rest/v1/${table}`, user.token, row);
const share = (status) => sql(
  `insert into care_links (doctor_id, patient_id, status) values ($1, $2, $3)
   on conflict (doctor_id, patient_id) do update set status = excluded.status`, [doctor.id, ann.id, status]);

const START = '2026-11-10T20:00:00Z';
const fast = (user, more = {}) => ({ id: randomUUID(), user_id: user.id, started_at: START, fast_hours: 14, ...more });
const waist = (user, more = {}) => ({ id: randomUUID(), user_id: user.id, measured_at: START, kind: 'waist', value: 92.5, ...more });

test('a fast is started, adjusted and stopped', async () => {
  const row = fast(ann);
  assert.equal((await insert(ann, 'fasts', row)).status, 201);
  const path = `/rest/v1/fasts?id=eq.${row.id}`;
  assert.equal((await http('PATCH', path, ann.token, { started_at: '2026-11-10T19:30:00Z', ended_at: null })).status, 200);
  assert.equal((await http('PATCH', path, ann.token, { ended_at: '2026-11-11T09:30:00Z' })).status, 200);
  const [saved] = (await rows(ann, 'fasts')).filter((r) => r.id === row.id);
  assert.equal(new Date(saved.ended_at) - new Date(saved.started_at), 14 * 3600_000);
});

test('no fast is longer than planned, and no plan longer than 16 hours', async () => {
  for (const wrong of [{ fast_hours: 18 }, { fast_hours: 24 }, { fast_hours: 16, ended_at: '2026-11-11T12:00:05Z' },
    { ended_at: '2026-11-10T19:00:00Z' }]) {
    assert.equal((await insert(ann, 'fasts', fast(ann, wrong))).status, 400, JSON.stringify(wrong));
  }
  const row = fast(ann);
  await insert(ann, 'fasts', row);
  const path = `/rest/v1/fasts?id=eq.${row.id}`;
  assert.equal((await http('PATCH', path, ann.token, { ended_at: '2026-11-12T20:00:00Z' })).status, 400);
  assert.equal((await http('PATCH', path, ann.token, { fast_hours: 16 })).status, 403, 'only the times can change');
});

test('water settings: one row each, with sensible bounds', async () => {
  assert.equal((await insert(ann, 'water_settings', { user_id: ann.id, goal_ml: 2000, sizes_ml: [200, 330] })).status, 201);
  assert.equal((await insert(ann, 'water_settings', { user_id: ann.id, goal_ml: 1000, sizes_ml: [200] })).status, 409);
  const path = `/rest/v1/water_settings?user_id=eq.${ann.id}`;
  assert.deepEqual((await http('PATCH', path, ann.token, { goal_ml: null, sizes_ml: [250] })).body.map((r) => [r.goal_ml, r.sizes_ml]), [[null, [250]]]);
  for (const wrong of [{ goal_ml: 9000 }, { goal_ml: 0 }, { sizes_ml: [] }, { sizes_ml: [5000] }, { sizes_ml: [-5] }, { sizes_ml: [null] },
    { sizes_ml: [1, 2, 3, 4, 5, 6, 7].map((n) => n * 100) }]) {
    assert.equal((await http('PATCH', path, ann.token, wrong)).status, 400, JSON.stringify(wrong));
  }
});

test('measurements: known kinds and possible values only', async () => {
  assert.equal((await insert(ann, 'body_measurements', [waist(ann), waist(ann, { kind: 'body_fat', value: 28 })])).status, 201);
  for (const wrong of [{ kind: 'mood' }, { value: 3 }, { value: 900 }, { kind: 'body_fat', value: 90 }, { value: null }]) {
    assert.equal((await insert(ann, 'body_measurements', waist(ann, wrong))).status, 400, JSON.stringify(wrong));
  }
});

test("nobody reads, changes or adds another person's rows", async () => {
  await share('pending');  // a request is not an acceptance
  const own = { fasts: fast(ann), body_measurements: waist(ann) };
  for (const [table, row] of Object.entries(own)) assert.equal((await insert(ann, table, row)).status, 201);
  await sql('insert into water_settings (user_id) values ($1) on conflict do nothing', [ann.id]);
  const changes = { fasts: { started_at: '2026-11-10T10:00:00Z' }, water_settings: { goal_ml: 4000 }, body_measurements: { value: 50 } };
  for (const other of [ben, doctor, { token: null }]) {
    for (const [table, change] of Object.entries(changes)) {
      const before = await sql(`select * from ${table} where user_id = $1 order by 1`, [ann.id]);
      const read = await http('GET', `/rest/v1/${table}`, other.token);
      assert.ok(read.status >= 400 || read.body.every((r) => r.user_id !== ann.id), `${table} was read`);
      await http('PATCH', `/rest/v1/${table}?user_id=eq.${ann.id}`, other.token, change);
      await http('DELETE', `/rest/v1/${table}?user_id=eq.${ann.id}`, other.token);
      assert.deepEqual(await sql(`select * from ${table} where user_id = $1 order by 1`, [ann.id]), before, `${table} was changed`);
    }
    for (const [table, row] of Object.entries(own)) {
      assert.ok([401, 403].includes((await insert(other, table, { ...row, id: randomUUID() })).status), `${table}: added for someone else`);
    }
  }
});

test('an accepted doctor reads measurements, and nothing else, until access ends', async () => {
  await share('accepted');
  const mine = (list) => list.filter((r) => r.user_id === ann.id).length;
  assert.ok(mine(await rows(doctor, 'body_measurements')) > 0);
  assert.equal(mine(await rows(doctor, 'fasts')), 0, 'fasting is private');
  assert.equal(mine(await rows(doctor, 'water_settings')), 0);
  await http('DELETE', `/rest/v1/body_measurements?user_id=eq.${ann.id}`, doctor.token);
  assert.ok(mine(await rows(ann, 'body_measurements')) > 0, 'reading is not deleting');
  assert.equal((await insert(doctor, 'body_measurements', waist(ann))).status, 403);
  await share('revoked');
  assert.equal(mine(await rows(doctor, 'body_measurements')), 0);
});

test('deleting the account deletes everything', async () => {
  const eve = await account('eve');
  await insert(eve, 'fasts', fast(eve));
  await insert(eve, 'body_measurements', waist(eve));
  await insert(eve, 'water_settings', { user_id: eve.id, goal_ml: 2000 });
  assert.equal((await http('POST', '/rest/v1/rpc/delete_my_account', eve.token, {})).status, 204);
  for (const table of ['fasts', 'body_measurements', 'water_settings']) {
    assert.deepEqual(await sql(`select * from ${table} where user_id = $1`, [eve.id]), [], table);
  }
});
