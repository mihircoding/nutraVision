// Drives the local stand-in the way the app drives Supabase: over HTTP, as different users.
import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';
import { ANON_KEY, startLocalBackend, totp } from '../local/server.mjs';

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

test('a menu scan answers through the real handler, counts as a scan, and its dish can go in the diary', async () => {
  const token = await signIn('maria');
  const photo = { image_base64: 'AAAA', media_type: 'image/jpeg' };
  const left = async () => (await call('POST', '/rest/v1/rpc/claim_ai_scan', { token, body: {} })).body;
  const before = await left();
  const { status, body } = await call('POST', '/functions/v1/analyze-menu', { token, body: photo });
  assert.equal(status, 200);
  assert.deepEqual([body.is_menu, body.restaurant, body.more_dishes, body.dishes.length], [true, 'Test Kitchen', true, 3]);
  assert.equal(await left(), before - 2, 'the menu and this check each count as one');
  assert.equal((await call('POST', '/functions/v1/analyze-menu', { body: photo })).status, 401, 'signed-out scans are refused');

  // The row the app saves for a dish: the database has no source of its own for menus, so it is a photo scan.
  const [dish] = body.dishes;
  const row = { user_id: MARIA, logged_at: new Date().toISOString(), meal: 'dinner', name: dish.name, brand: body.restaurant,
    serving_desc: `${dish.grams} g`, serving_grams: dish.grams, servings: 1, ...dish.nutrients, source: 'photo_ai', ai_confidence: dish.confidence };
  assert.equal((await call('POST', '/rest/v1/food_logs', { token, body: row })).status, 201);
});

test('errors from the database keep their message', async () => {
  const token = await signIn('doctor');
  const res = await call('POST', '/rest/v1/rpc/request_patient', { token, body: { patient_email: 'nobody@example.com' } });
  assert.equal(res.status, 400);
  assert.match(res.body.message, /No patient with that email/);
});

test('the sign-in code matches the published example (RFC 6238)', () => {
  assert.equal(totp('GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ', 59_000), '287082');
  assert.equal(totp('GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ', 1_111_111_109_000), '081804');
});

const DOCTOR = 'a0000000-0000-4000-8000-000000000001';

test('with two-step sign-in on, a password alone reaches no patient', async () => {
  const password = () => signIn('doctor');
  const first = await password();
  const patients = async (token) => (await call('GET', `/rest/v1/food_logs?select=*&user_id=eq.${MARIA}&limit=5`, { token })).body.length;
  assert.equal(await patients(first), 5, 'off: nothing changes');

  const { body: factor } = await call('POST', '/auth/v1/factors', { token: first, body: { factor_type: 'totp', issuer: 'NutraVision' } });
  const verify = (token, code) => call('POST', `/auth/v1/factors/${factor.id}/verify`, { token, body: { challenge_id: 'x', code } });
  assert.equal(await patients(first), 5, 'started but not confirmed: still off, or a doctor who gives up is locked out');
  assert.equal((await verify(first, '000000x')).body.error_code, 'mfa_verification_failed');
  const both = (await verify(first, totp(factor.totp.secret))).body;
  assert.equal(await patients(both.access_token), 5);

  const stolen = await password();
  assert.equal(await patients(stolen), 0);
  for (const table of ['care_links', 'recommendations', 'clinical_notes', 'vital_logs', 'symptom_logs', 'weight_logs']) {
    assert.equal((await call('GET', `/rest/v1/${table}?select=*`, { token: stolen })).body.length, 0, table);
  }
  assert.equal((await call('GET', `/rest/v1/profiles?select=*&id=eq.${MARIA}`, { token: stolen })).body.length, 0);
  await call('PATCH', `/rest/v1/profiles?id=eq.${DOCTOR}`, { token: stolen, body: { full_name: 'Someone Else' } });
  assert.equal(await patients(both.access_token), 5, 'a new name would take away the doctor\'s verification');
  assert.match((await call('POST', '/rest/v1/rpc/request_patient', { token: stolen, body: { patient_email: 'maria@nutravision.demo' } })).body.message, /code first/);
  assert.match((await call('POST', '/rest/v1/rpc/delete_my_account', { token: stolen })).body.message, /code first/);
  assert.equal((await call('DELETE', `/auth/v1/factors/${factor.id}`, { token: stolen })).status, 422, 'nor turn it off');

  // Renewing a session keeps the second step.
  const renewed = (await call('POST', '/auth/v1/token?grant_type=refresh_token', { body: { refresh_token: both.refresh_token } })).body;
  assert.equal(await patients(renewed.access_token), 5);
  assert.equal((await call('DELETE', `/auth/v1/factors/${factor.id}`, { token: renewed.access_token })).status, 200);
  assert.equal(await patients(await password()), 5, 'off again');
});

test('a patient sees which doctor looked at their records, and nobody can change that', async () => {
  const [doctor, maria, james] = await Promise.all(['doctor', 'maria', 'james'].map((name) => signIn(name)));
  const record = (token, what, ids = [MARIA]) => call('POST', '/rest/v1/rpc/record_access', { token, body: { patient_ids: ids, what } });
  const log = async (token) => (await call('GET', '/rest/v1/access_log?select=*&order=viewed_at.desc', { token })).body;
  assert.equal((await record(doctor, 'list', [MARIA, JAMES])).status, 204);
  for (const what of ['list', 'opened', 'opened', 'exported', 'exported']) await record(doctor, what);
  assert.deepEqual((await log(maria)).map((r) => r.action).sort(), ['exported', 'exported', 'list', 'opened']);
  assert.deepEqual((await log(maria)).map((r) => [r.doctor_id, r.doctor_name])[0], [DOCTOR, 'Dr. Priya Shah']);
  assert.equal((await log(james)).length, 1, 'only their own');
  assert.equal((await log(doctor)).length, 0);

  assert.equal((await record(james, 'opened')).status, 204);
  assert.equal((await log(maria)).length, 4, 'someone without access is not recorded as a doctor who looked');
  assert.equal((await record(doctor, 'nonsense')).status, 400);
  for (const [method, token] of [['DELETE', doctor], ['DELETE', maria], ['PATCH', doctor]]) {
    assert.equal((await call(method, `/rest/v1/access_log?patient_id=eq.${MARIA}`, { token, body: method === 'PATCH' ? { action: 'list' } : undefined })).status, 403);
  }
  assert.equal((await call('GET', '/rest/v1/access_log?select=*')).status, 401);
});
