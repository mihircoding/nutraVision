// Drives the local stand-in the way the app drives Supabase: over HTTP, as different users.
import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';
import { ANON_KEY, startLocalBackend } from '../local/server.mjs';

const MARIA = 'a0000000-0000-4000-8000-000000000002';
const JAMES = 'a0000000-0000-4000-8000-000000000003';
let backend;
before(async () => { const log = console.log; console.log = () => {}; backend = await startLocalBackend(); backend.log = log; });
after(async () => { await backend.close(); console.log = backend.log; });

async function call(method, path, { token, body, headers } = {}) {
  const res = await fetch(backend.url + path, {
    method, body: body && JSON.stringify(body),
    headers: { apikey: ANON_KEY, Authorization: `Bearer ${token ?? ANON_KEY}`, 'Content-Type': 'application/json', ...headers },
  });
  const text = await res.text();
  return { status: res.status, body: text ? JSON.parse(text) : null };
}
const signIn = async (name, password = 'demo1234') =>
  (await call('POST', '/auth/v1/token?grant_type=password', { body: { email: `${name}@nutravision.demo`, password } })).body.access_token;

test('signing in needs the right password, and a refresh token works once', async () => {
  const bad = await call('POST', '/auth/v1/token?grant_type=password', { body: { email: 'maria@nutravision.demo', password: 'wrong' } });
  assert.deepEqual([bad.status, bad.body.error_code], [400, 'invalid_credentials']);
  const good = await call('POST', '/auth/v1/token?grant_type=password', { body: { email: 'Maria@nutravision.demo', password: 'demo1234' } });
  assert.equal(good.body.user.id, MARIA);
  const refresh = () => call('POST', '/auth/v1/token?grant_type=refresh_token', { body: { refresh_token: good.body.refresh_token } });
  assert.equal((await refresh()).status, 200);
  assert.equal((await refresh()).status, 400);
});

test('a patient sees their own diary up to today, page by page, and nobody else\'s', async () => {
  const token = await signIn('maria');
  const day = new Date().toISOString().slice(0, 10);
  const range = `logged_at=gte.${day}T00:00:00.000Z&logged_at=lt.${day}T23:59:59.999Z`;
  const today = await call('GET', `/rest/v1/food_logs?select=*&user_id=eq.${MARIA}&${range}&order=logged_at.asc.nullslast,id.asc.nullslast&offset=0&limit=1000`, { token });
  assert.equal(today.body.length, 4);
  assert.ok(today.body[0].logged_at < today.body[3].logged_at);
  assert.equal((await call('GET', `/rest/v1/food_logs?select=*&user_id=eq.${JAMES}`, { token })).body.length, 0);
  assert.equal((await call('GET', '/rest/v1/food_logs?select=*')).status, 401, 'signed-out callers have no access');
});

test('a single-row request returns the row, or 406 when there is none', async () => {
  const token = await signIn('maria');
  const headers = { Accept: 'application/vnd.pgrst.object+json' };
  assert.equal((await call('GET', `/rest/v1/profiles?select=*&id=eq.${MARIA}`, { token, headers })).body.full_name, 'Maria Lopez');
  const none = await call('GET', '/rest/v1/profiles?select=*&id=eq.a0000000-0000-4000-8000-0000000000ff', { token, headers });
  assert.deepEqual([none.status, none.body.code], [406, 'PGRST116']);
});

test('logging, editing and deleting a food; writing to someone else\'s diary is refused', async () => {
  const token = await signIn('maria');
  const id = 'c0000000-0000-4000-8000-000000000001';
  const row = { id, user_id: MARIA, logged_at: '2026-01-02T08:00:00Z', meal: 'breakfast', name: 'Toast', serving_desc: '1 slice', kcal: 80, source: 'manual' };
  assert.equal((await call('POST', '/rest/v1/food_logs', { token, body: [row] })).status, 201);
  assert.equal((await call('PATCH', `/rest/v1/food_logs?id=eq.${id}`, { token, body: { name: 'Rye toast' } })).status, 204);
  assert.equal((await call('GET', `/rest/v1/food_logs?select=*&id=in.(${id})`, { token })).body[0].name, 'Rye toast');
  assert.equal((await call('DELETE', `/rest/v1/food_logs?id=eq.${id}`, { token })).status, 204);
  assert.equal((await call('GET', `/rest/v1/food_logs?select=*&id=eq.${id}`, { token })).body.length, 0);
  const denied = await call('POST', '/rest/v1/food_logs', { token, body: [{ ...row, user_id: JAMES }] });
  assert.deepEqual([denied.status, denied.body.code], [403, '42501']);
});

test('sending the same entry twice is refused as a duplicate, so a retry never stores it again', async () => {
  const token = await signIn('maria');
  const row = { id: 'c0000000-0000-4000-8000-0000000000d1', user_id: MARIA, measured_at: '2026-01-02T08:00:00Z', kind: 'blood_pressure', systolic: 120, diastolic: 80 };
  assert.equal((await call('POST', '/rest/v1/vital_logs', { token, body: [row] })).status, 201);
  const again = await call('POST', '/rest/v1/vital_logs', { token, body: [row] });
  assert.deepEqual([again.status, again.body.code], [409, '23505']);  // the code Backend.insertOnce looks for
  assert.equal((await call('DELETE', `/rest/v1/vital_logs?id=eq.${row.id}`, { token })).status, 204);
});

test('a workout imported twice from Apple Health is stored once', async () => {
  const token = await signIn('maria');
  const row = { user_id: MARIA, started_at: '2026-01-02T08:00:00Z', kind: 'walking', duration_min: 30, kcal: 100, source: 'healthkit', healthkit_uuid: 'hk-1' };
  const path = '/rest/v1/workouts?on_conflict=user_id,healthkit_uuid';
  const headers = { Prefer: 'resolution=ignore-duplicates,return=minimal' };
  for (let i = 0; i < 2; i++) {
    const res = await call('POST', path, { token, headers, body: [row] });
    assert.equal(res.status, 201, JSON.stringify(res.body));
  }
  assert.equal((await call('GET', '/rest/v1/workouts?select=*&healthkit_uuid=eq.hk-1', { token })).body.length, 1);
});

test('a new patient signs up, gets a profile, and can delete the account', async () => {
  const body = { email: 'new@nutravision.test', password: 'long-enough', data: { full_name: 'New Person', role: 'patient' } };
  const { body: session } = await call('POST', '/auth/v1/signup', { body });
  const token = session.access_token;
  assert.equal((await call('GET', `/rest/v1/profiles?select=*&id=eq.${session.user.id}`, { token })).body[0].full_name, 'New Person');
  assert.equal((await call('POST', '/auth/v1/signup', { body })).body.error_code, 'user_already_exists');
  assert.equal((await call('POST', '/rest/v1/rpc/delete_my_account', { token })).status, 204);
  const again = await call('POST', '/auth/v1/token?grant_type=password', { body });
  assert.equal(again.status, 400, 'a deleted account can\'t sign in');
});

test('food search, barcodes and photo scans answer through the real handlers', async () => {
  const token = await signIn('maria');
  const search = await call('POST', '/functions/v1/food-search', { token, body: { query: 'oatmeal' } });
  assert.match(search.body.items[0].name, /oatmeal/i);
  assert.equal((await call('POST', '/functions/v1/food-search', { token, body: { barcode: '012345678905' } })).body.items.length, 1);
  const photo = { image_base64: 'AAAA', media_type: 'image/jpeg' };
  const scan = await call('POST', '/functions/v1/analyze-food', { token, body: photo });
  assert.deepEqual(scan.body.items.map((i) => [i.name, i.source]), [['Oatmeal', 'usda'], ['Banana', 'usda']]);
  assert.equal((await call('POST', '/functions/v1/analyze-food', { body: photo })).status, 401, 'signed-out scans are refused');
});

test('errors from the database keep their message', async () => {
  const token = await signIn('doctor');
  const res = await call('POST', '/rest/v1/rpc/request_patient', { token, body: { patient_email: 'nobody@example.com' } });
  assert.equal(res.status, 400);
  assert.match(res.body.message, /No patient with that email/);
});
