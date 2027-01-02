// The link and the uncounted lines of imported recipes (migration 0019) over HTTP, as the app or an attacker would use them.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { after, before, test } from 'node:test';
import { ANON_KEY, startLocalBackend } from '../local/server.mjs';

const MARIA = 'a0000000-0000-4000-8000-000000000002';
let backend, maria, james, doctor;
const log = console.log;
const migration = readFileSync(new URL('../migrations/0019_imported_recipes.sql', import.meta.url), 'utf8');
before(async () => {
  console.log = () => {};
  backend = await startLocalBackend();
  await backend.db.exec(migration);  // safe to run twice
  [maria, james] = [await signIn('maria'), await signIn('james')];
  const { rows: [link] } = await backend.db.query(
    `select p.email from care_links l join profiles p on p.id = l.doctor_id
      where l.patient_id = $1 and l.status = 'accepted' and p.verified_at is not null`, [MARIA]);
  doctor = await signIn(link.email.split('@')[0]);
});
after(async () => { await backend.close(); console.log = log; });

async function call(method, path, token, body, headers) {
  const res = await fetch(backend.url + path, {
    method, body: body && JSON.stringify(body),
    headers: { apikey: ANON_KEY, Authorization: `Bearer ${token ?? ANON_KEY}`, 'Content-Type': 'application/json', ...headers },
  });
  const text = await res.text();
  return { status: res.status, body: text ? JSON.parse(text) : null };
}
const signIn = async (name) => (await call('POST', '/auth/v1/token?grant_type=password', null,
  { email: `${name}@nutravision.demo`, password: 'demo1234' })).body.access_token;
const REPRESENTATION = { Prefer: 'return=representation' };
const MEALS = '/rest/v1/saved_meals';

const flour = { id: randomUUID(), name: 'Flour', serving_desc: '250 g', serving_grams: 250, servings: 1, source: 'search',
  per_serving: { kcal: 910, protein_g: 26, carbs_g: 190, fat_g: 2, sat_fat_g: 0, sodium_mg: 5, fiber_g: 7, sugar_g: 1 } };
const recipe = (over = {}) => ({ id: randomUUID(), user_id: MARIA, kind: 'recipe', name: 'Bread', servings: 8, items: [flour],
  source_url: 'https://example.com/bread?id=1', not_counted: ['Salt, to taste'], ...over });

test('the link and the uncounted lines are kept and can be changed', async () => {
  const row = recipe();
  assert.equal((await call('POST', MEALS, maria, row)).status, 201);
  const read = async () => (await call('GET', `${MEALS}?select=*&id=eq.${row.id}`, maria)).body[0];
  assert.deepEqual([(await read()).source_url, (await read()).not_counted], [row.source_url, row.not_counted]);
  await call('PATCH', `${MEALS}?id=eq.${row.id}`, maria, { not_counted: [] });
  assert.deepEqual((await read()).not_counted, []);
  // An older app knows neither.
  await call('PATCH', `${MEALS}?id=eq.${row.id}`, maria, { name: 'Rye bread', servings: 4, items: [flour] });
  assert.deepEqual([(await read()).name, (await read()).source_url], ['Rye bread', row.source_url]);
  const { source_url, not_counted, ...old } = recipe();
  assert.equal((await call('POST', MEALS, maria, old)).status, 201);
});

test('only an https link and a short list of lines fit', async () => {
  for (const bad of [{ source_url: 'http://example.com' }, { source_url: 'javascript:alert(1)' }, { source_url: '' },
    { source_url: 'https://example.com/a b' }, { source_url: 'https://example.com/' + 'a'.repeat(2000) },
    { not_counted: {} }, { not_counted: 'salt' }, { not_counted: Array(101).fill('salt') }, { not_counted: ['x'.repeat(100_001)] }]) {
    const res = await call('POST', MEALS, maria, recipe(bad));
    assert.deepEqual([res.status, res.body.code], [400, '23514'], JSON.stringify(bad).slice(0, 60));
  }
});

test('nobody else reads or changes them, not even the doctor', async () => {
  const row = recipe({ name: 'Private' });
  await call('POST', MEALS, maria, row);
  for (const other of [james, doctor]) {
    assert.deepEqual((await call('GET', `${MEALS}?select=*&id=eq.${row.id}`, other)).body, []);
    assert.deepEqual((await call('PATCH', `${MEALS}?id=eq.${row.id}`, other, { source_url: 'https://evil.example' }, REPRESENTATION)).body, []);
    assert.equal((await call('POST', MEALS, other, recipe())).status, 403, "not in someone else's name");
  }
  assert.equal((await call('GET', `${MEALS}?select=*`)).status, 401, 'signed out');
  const { rows: [kept] } = await backend.db.query('select source_url from saved_meals where id = $1', [row.id]);
  assert.equal(kept.source_url, row.source_url);
});

test('they go with the account', async () => {
  const { body } = await call('POST', '/auth/v1/signup', null,
    { email: 'leaving@example.com', password: 'password123', data: { role: 'patient', full_name: 'Leaving Soon' } });
  assert.equal((await call('POST', MEALS, body.access_token, recipe({ user_id: body.user.id }))).status, 201);
  assert.equal((await call('POST', '/rest/v1/rpc/delete_my_account', body.access_token, {})).status, 204);
  assert.equal((await backend.db.query('select 1 from saved_meals where user_id = $1', [body.user.id])).rows.length, 0);
});

test('a server without the columns refuses them with the code the app falls back on', async () => {
  await backend.db.exec('alter table saved_meals drop column source_url, drop column not_counted');
  const row = recipe();
  const res = await call('POST', MEALS, maria, row);
  assert.ok(['PGRST204', '42703'].includes(res.body.code), res.body.code);  // Backend.saveMeal looks for them
  const { source_url, not_counted, ...plain } = row;
  assert.equal((await call('POST', MEALS, maria, plain)).status, 201);
  await backend.db.exec(migration);
  assert.equal((await call('GET', `${MEALS}?select=*&id=eq.${row.id}`, maria)).body[0].source_url, null);
});
