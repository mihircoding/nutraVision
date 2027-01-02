// A typed meal and a photo's note, through the local backend: real handlers and database, imitated Claude.
import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { ANON_KEY, startLocalBackend } from '../local/server.mjs';

let backend;
before(async () => { backend = await startLocalBackend(); });
after(() => backend.close());

async function call(path, body, token = ANON_KEY) {
  const res = await fetch(backend.url + path, {
    method: 'POST', body: JSON.stringify(body), headers: { apikey: ANON_KEY, authorization: `Bearer ${token}`, 'content-type': 'application/json' },
  });
  return { status: res.status, body: await res.json() };
}
const signIn = async () =>
  (await call('/auth/v1/token?grant_type=password', { email: 'maria@nutravision.demo', password: 'demo1234' })).body.access_token;
const left = async (token) => (await call('/rest/v1/rpc/claim_ai_scan', {}, token)).body;

test('a typed meal is answered, counts as one scan, and its foods can go in the diary', async () => {
  const token = await signIn();
  const start = await left(token);
  const { status, body } = await call('/functions/v1/analyze-text', { text: 'two eggs, toast with butter and a coffee with milk' }, token);
  assert.equal(status, 200);
  assert.deepEqual(body.items.map((i) => i.name), ['Eggs', 'Toast', 'Butter', 'Coffee with milk']);
  assert.equal(await left(token), start - 2, 'the meal and this check each count as one');
  const [egg] = body.items;
  const { user } = (await call('/auth/v1/token?grant_type=password', { email: 'maria@nutravision.demo', password: 'demo1234' })).body;
  const res = await fetch(`${backend.url}/rest/v1/food_logs`, {
    method: 'POST', headers: { apikey: ANON_KEY, authorization: `Bearer ${token}`, 'content-type': 'application/json' },
    body: JSON.stringify({ user_id: user.id, logged_at: new Date().toISOString(), meal: 'breakfast', name: egg.name, serving_desc: '100 g',
      serving_grams: egg.grams, servings: 1, ...egg.nutrients, source: 'photo_ai', ai_confidence: egg.confidence }),
  });
  assert.equal(res.status, 201);
});

test('signed out, too long or not food', async () => {
  const token = await signIn();
  assert.equal((await call('/functions/v1/analyze-text', { text: 'two eggs' })).status, 401);
  assert.equal((await call('/functions/v1/analyze-text', { text: 'egg '.repeat(200) }, token)).status, 400);
  assert.equal((await call('/functions/v1/analyze-text', { text: 'a desk' }, token)).body.is_food, false);
});

test("a photo's note changes the answer", async () => {
  const token = await signIn();
  const photo = { image_base64: 'AAAA', media_type: 'image/jpeg' };
  const names = async (body) => (await call('/functions/v1/analyze-food', body, token)).body.items.map((i) => i.name);
  assert.deepEqual(await names(photo), ['Oatmeal', 'Banana']);
  assert.deepEqual(await names({ ...photo, note: 'cooked with butter' }), ['Oatmeal', 'Banana', 'Butter']);
});
