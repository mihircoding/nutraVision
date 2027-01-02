// Favorites, saved meals and own recipes (migration 0013) over HTTP, as the app or an attacker would use them.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { after, before, test } from 'node:test';
import { ANON_KEY, startLocalBackend } from '../local/server.mjs';

const MARIA = 'a0000000-0000-4000-8000-000000000002';
let backend, maria, james, doctor;
const log = console.log;
before(async () => {
  console.log = () => {};
  backend = await startLocalBackend();
  // As on Supabase, where new tables are open to the app's roles until a migration says otherwise; then run it twice.
  await sql('drop table favorite_foods, saved_meals');
  await sql('alter default privileges in schema public grant all on tables to anon, authenticated');
  const migration = readFileSync(new URL('../migrations/0013_saved_meals.sql', import.meta.url), 'utf8');
  await backend.db.exec(migration);
  await backend.db.exec(migration);
  [maria, james] = [await signIn('maria'), await signIn('james')];
  // A verified doctor whom Maria has accepted.
  const { rows: [link] } = await backend.db.query(
    `select p.email from care_links l join profiles p on p.id = l.doctor_id
      where l.patient_id = $1 and l.status = 'accepted' and p.verified_at is not null`, [MARIA]);
  doctor = await signIn(link.email.split('@')[0]);
});
after(async () => { await backend.close(); console.log = log; });

const sql = async (query, values) => (await backend.db.query(query, values)).rows;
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

const oats = { id: randomUUID(), name: 'Oats', serving_desc: '40 g', serving_grams: 40, servings: 1.5, source: 'search',
  per_serving: { kcal: 150, protein_g: 5, carbs_g: 27, fat_g: 3, sat_fat_g: 0.5, sodium_mg: 2, fiber_g: 4, sugar_g: 0, potassium_mg: 140 } };
const milk = { id: randomUUID(), name: 'Milk', serving_desc: '200 ml', servings: 1, source: 'manual',
  per_serving: { kcal: 90, protein_g: 7, carbs_g: 10, fat_g: 3, sat_fat_g: 2, sodium_mg: 90, fiber_g: 0, sugar_g: 10 } };
const meal = (over = {}) => ({ id: randomUUID(), user_id: MARIA, kind: 'meal', name: 'Porridge', servings: 1, items: [oats, milk], ...over });
const REPRESENTATION = { Prefer: 'return=representation' };

test('saving, changing and deleting a meal, with unknown minerals left out', async () => {
  const row = meal();
  assert.equal((await call('POST', '/rest/v1/saved_meals', maria, row)).status, 201);
  const again = await call('POST', '/rest/v1/saved_meals', maria, row);
  assert.deepEqual([again.status, again.body.code], [409, '23505'], 'a retry is recognized');  // FoodLibrary.save looks for it
  const [saved] = (await call('GET', '/rest/v1/saved_meals?select=*', maria)).body;
  assert.equal(saved.items[0].per_serving.potassium_mg, 140);
  assert.ok(!('potassium_mg' in saved.items[1].per_serving), 'unknown stays unknown');
  const changed = await call('PATCH', `/rest/v1/saved_meals?id=eq.${row.id}`, maria,
    { kind: 'recipe', name: 'Big porridge', servings: 4, items: [oats] }, REPRESENTATION);
  assert.deepEqual([changed.body[0].name, changed.body[0].servings, changed.body[0].items.length], ['Big porridge', 4, 1]);
  await call('DELETE', `/rest/v1/saved_meals?id=eq.${row.id}`, maria);
  assert.equal((await call('GET', '/rest/v1/saved_meals?select=*', maria)).body.length, 0);
});

test('a broken or huge meal is refused', async () => {
  for (const bad of [{ kind: 'snack' }, { name: '' }, { name: 'x'.repeat(121) }, { servings: 0 }, { items: [] }, { items: {} },
    { items: Array(101).fill(milk) }, { items: [{ ...milk, name: 'x'.repeat(300_001) }] }]) {
    const res = await call('POST', '/rest/v1/saved_meals', maria, meal(bad));
    assert.deepEqual([res.status, res.body.code], [400, '23514'], JSON.stringify(bad).slice(0, 60));
  }
});

test('a food is a favorite once, whatever its case', async () => {
  const star = (food, user = maria, user_id = MARIA) => call('POST', '/rest/v1/favorite_foods', user, { id: randomUUID(), user_id, food });
  assert.equal((await star(oats)).status, 201);
  assert.equal((await star({ ...oats, name: 'OATS' })).body.code, '23505');
  assert.equal((await star({ ...oats, brand: 'Acme' })).status, 201, 'another brand is another food');
  for (const bad of [{}, [], { name: '' }, { ...oats, note: 'x'.repeat(10_001) }]) assert.equal((await star(bad)).body.code, '23514');
  assert.equal((await star(milk, james, MARIA)).status, 403, 'not for someone else');
  assert.equal((await call('GET', '/rest/v1/favorite_foods?select=*', maria)).body.length, 2);
});

test('nobody else can read or change them, not even the patient\'s doctor', async () => {
  const row = meal({ name: 'Private' });
  await call('POST', '/rest/v1/saved_meals', maria, row);
  await call('POST', '/rest/v1/favorite_foods', maria, { id: randomUUID(), user_id: MARIA, food: { ...milk, name: 'Private' } });
  assert.ok((await call('GET', `/rest/v1/food_logs?select=*&user_id=eq.${MARIA}`, doctor)).body.length > 0, 'the doctor does have access');
  const james_id = (await sql(`select id from profiles where email = 'james@nutravision.demo'`))[0].id;
  for (const other of [james, doctor]) {
    for (const table of ['saved_meals', 'favorite_foods']) {
      assert.equal((await call('GET', `/rest/v1/${table}?select=*`, other)).body.length, 0);
      await call('DELETE', `/rest/v1/${table}?user_id=eq.${MARIA}`, other);
    }
    assert.deepEqual((await call('PATCH', `/rest/v1/saved_meals?id=eq.${row.id}`, other, { name: 'Mine' }, REPRESENTATION)).body, []);
    assert.equal((await call('POST', '/rest/v1/saved_meals', other, meal())).status, 403);
  }
  assert.equal((await call('PATCH', `/rest/v1/saved_meals?id=eq.${row.id}`, maria, { user_id: james_id })).status, 403, "can't be given away");
  for (const table of ['saved_meals', 'favorite_foods']) {
    assert.equal((await call('GET', `/rest/v1/${table}?select=*`)).status, 401, 'signed out');
  }
  const [kept] = await sql('select name from saved_meals where id = $1', [row.id]);
  assert.equal(kept.name, 'Private');
  assert.ok((await sql(`select 1 from favorite_foods where food ->> 'name' = 'Private'`)).length);
});

test('moving several diary entries keeps them the owner\'s; a stranger moves none', async () => {
  const ids = [randomUUID(), randomUUID()];
  await call('POST', '/rest/v1/food_logs', maria, ids.map((id) => (
    { id, user_id: MARIA, logged_at: '2026-01-02T08:00:00Z', meal: 'breakfast', name: 'Toast', kcal: 80, source: 'manual' })));
  const move = (token) => call('PATCH', `/rest/v1/food_logs?id=in.(${ids.join(',')})`, token,
    { logged_at: '2026-01-05T12:00:00Z', meal: 'snack' }, REPRESENTATION);
  assert.deepEqual((await move(james)).body, []);
  assert.deepEqual((await move(maria)).body.map((r) => [r.meal, r.logged_at.slice(0, 10)]), [['snack', '2026-01-05'], ['snack', '2026-01-05']]);
  assert.equal((await call('DELETE', `/rest/v1/food_logs?id=in.(${ids.join(',')})`, maria)).status, 204);
});

test('deleting the account deletes them, and nothing else', async () => {
  const { body } = await call('POST', '/auth/v1/signup', null,
    { email: 'leaving@example.com', password: 'password123', data: { role: 'patient', full_name: 'Leaving Soon' } });
  const [id, token] = [body.user.id, body.access_token];
  assert.equal((await call('POST', '/rest/v1/saved_meals', token, meal({ user_id: id }))).status, 201);
  assert.equal((await call('POST', '/rest/v1/favorite_foods', token, { id: randomUUID(), user_id: id, food: milk })).status, 201);
  const others = (await sql('select 1 from saved_meals where user_id <> $1', [id])).length;
  assert.equal((await call('POST', '/rest/v1/rpc/delete_my_account', token, {})).status, 204);
  for (const table of ['saved_meals', 'favorite_foods']) assert.equal((await sql(`select 1 from ${table} where user_id = $1`, [id])).length, 0);
  assert.equal((await sql('select 1 from saved_meals')).length, others);
});
