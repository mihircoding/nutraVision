import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { PGlite } from '@electric-sql/pglite';
import { pgcrypto } from '@electric-sql/pglite/contrib/pgcrypto';

const sql = (f) => readFileSync(new URL(f, import.meta.url), 'utf8');
const PAT = 'a0000000-0000-4000-8000-00000000000a';
const OTHER = 'b0000000-0000-4000-8000-00000000000b';
const DOC = 'd0000000-0000-4000-8000-00000000000d';
const WEEK = { higher_days: { days: [2, 4], extra_kcal: 200 } };

test('goal_settings: own profile only, read by the care team, gone with the account', async () => {
  const db = new PGlite({ extensions: { pgcrypto } });
  await db.exec(sql('./auth_stub.sql'));
  const files = readdirSync(new URL('../migrations/', import.meta.url)).filter((f) => f.endsWith('.sql')).sort();
  for (const f of files) await db.exec(sql('../migrations/' + f));
  await db.exec(sql('../migrations/0016_goal_settings.sql'));  // safe to run twice
  await db.query(`insert into auth.users (id, email, raw_user_meta_data) values
    ('${PAT}', 'pat@example.com', '{"role":"patient","full_name":"Pat"}'),
    ('${OTHER}', 'other@example.com', '{"role":"patient","full_name":"Other"}'),
    ('${DOC}', 'doc@example.com', '{"role":"doctor","full_name":"Doc"}')`);
  await db.exec(`update profiles set verified_at = now(), license_number = 'X1' where id = '${DOC}'`);

  const as = async (id, fn) => {
    await db.exec(`set role authenticated; select set_config('request.jwt.claims', '${JSON.stringify({ sub: id, role: 'authenticated' })}', false)`);
    try { return await fn(); } finally { await db.exec('reset role'); }
  };
  const save = (who, whose, value) => as(who, async () =>
    (await db.query('update profiles set goal_settings = $1 where id = $2 returning id', [JSON.stringify(value), whose])).rows.length);
  const read = (who, whose) => as(who, async () =>
    (await db.query('select goal_settings from profiles where id = $1', [whose])).rows[0]?.goal_settings);

  assert.deepEqual(await read(PAT, PAT), {}, 'starts empty');
  assert.equal(await save(PAT, PAT, WEEK), 1);
  assert.deepEqual(await read(PAT, PAT), WEEK);

  assert.equal(await save(OTHER, PAT, {}), 0, 'another patient cannot change it');
  assert.equal(await read(OTHER, PAT), undefined, 'nor read it');
  assert.equal(await read(DOC, PAT), undefined, 'nor can a doctor without a link');

  await db.exec(`insert into care_links (doctor_id, patient_id, patient_email, status) values ('${DOC}', '${PAT}', 'pat@example.com', 'accepted')`);
  assert.deepEqual(await read(DOC, PAT), WEEK, 'the care team reads it');
  assert.equal(await save(DOC, PAT, {}), 0, 'and never changes it');
  await db.exec(`update care_links set status = 'revoked'`);
  assert.equal(await read(DOC, PAT), undefined, 'not after sharing ends');
  assert.deepEqual(await read(PAT, PAT), WEEK);

  await assert.rejects(save(PAT, PAT, [1]), /check/, 'only an object');
  await assert.rejects(save(PAT, PAT, { note: 'x'.repeat(3000) }), /check/, 'not a place to store other things');

  await db.exec(`set role anon; select set_config('request.jwt.claims', '{}', false)`);
  await assert.rejects(db.query('select goal_settings from profiles'), /permission denied/);
  await db.exec('reset role');

  // An older app saves the profile without the column.
  await as(PAT, () => db.query(`update profiles set kcal_target = 2100 where id = '${PAT}'`));
  assert.deepEqual(await read(PAT, PAT), WEEK);

  await as(PAT, () => db.query('select delete_my_account()'));
  assert.equal((await db.query(`select 1 from profiles where id = '${PAT}'`)).rows.length, 0);
});
