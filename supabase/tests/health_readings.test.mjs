import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { PGlite } from '@electric-sql/pglite';
import { pgcrypto } from '@electric-sql/pglite/contrib/pgcrypto';

const sql = (f) => readFileSync(new URL(f, import.meta.url), 'utf8');
const PAT = 'a0000000-0000-4000-8000-00000000000a';
const OTHER = 'b0000000-0000-4000-8000-00000000000b';
const DOC = 'd0000000-0000-4000-8000-00000000000d';

test('readings from Apple Health: stored once, own rows only, read by the care team, gone with the account', async () => {
  const db = new PGlite({ extensions: { pgcrypto } });
  await db.exec(sql('./auth_stub.sql'));
  const files = readdirSync(new URL('../migrations/', import.meta.url)).filter((f) => f.endsWith('.sql')).sort();
  const own = files.indexOf('0017_health_readings.sql');
  for (const f of files.slice(0, own)) await db.exec(sql('../migrations/' + f));
  await db.query(`insert into auth.users (id, email, raw_user_meta_data) values
    ('${PAT}', 'pat@example.com', '{"role":"patient","full_name":"Pat"}'),
    ('${OTHER}', 'other@example.com', '{"role":"patient","full_name":"Other"}'),
    ('${DOC}', 'doc@example.com', '{"role":"doctor","full_name":"Doc"}')`);
  await db.exec(`update profiles set verified_at = now(), license_number = 'X1' where id = '${DOC}'`);
  await db.exec(`insert into vital_logs (user_id, measured_at, kind, glucose_mg_dl) values ('${PAT}', now(), 'glucose', 101)`);
  for (const f of files.slice(own)) await db.exec(sql('../migrations/' + f));
  await db.exec(sql('../migrations/0017_health_readings.sql'));  // safe to run twice

  const as = async (id, statement) => {
    await db.exec(`set role authenticated; select set_config('request.jwt.claims', '${JSON.stringify({ sub: id, role: 'authenticated' })}', false)`);
    try { return (await db.query(statement)).rows; } finally { await db.exec('reset role'); }
  };
  const add = (who, whose, uuid, systolic = 128, more = '') => as(who, `
    insert into vital_logs (user_id, measured_at, kind, systolic, diastolic, source, source_name, healthkit_uuid)
    values ('${whose}', '2026-12-30T08:00:00Z', 'blood_pressure', ${systolic}, 82, 'healthkit', 'OMRON connect', '${uuid}')
    ${more} returning id`);
  const once = 'on conflict (user_id, healthkit_uuid) do nothing';

  assert.deepEqual(await as(PAT, `select source, healthkit_uuid from vital_logs`), [{ source: 'manual', healthkit_uuid: null }],
    'readings from before were typed');

  assert.equal((await add(PAT, PAT, 'hk-1', 128, once)).length, 1);
  assert.equal((await add(PAT, PAT, 'hk-1', 128, once)).length, 0, 'the same reading again changes nothing');
  await assert.rejects(add(PAT, PAT, 'hk-1'), /duplicate key/);
  assert.equal((await add(OTHER, OTHER, 'hk-1', 128, once)).length, 1, 'an id only counts within one account');

  // An app from before this migration, twice.
  for (const mgDl of [100, 100]) {
    await as(PAT, `insert into vital_logs (user_id, measured_at, kind, glucose_mg_dl) values ('${PAT}', now(), 'glucose', ${mgDl})`);
  }
  assert.equal((await as(PAT, `select 1 from vital_logs where source = 'manual'`)).length, 3);

  await assert.rejects(add(OTHER, PAT, 'hk-2'), /row-level security/, 'nobody adds to another account');
  assert.equal((await as(OTHER, `select 1 from vital_logs where user_id = '${PAT}'`)).length, 0, 'nor reads it');
  assert.equal((await as(OTHER, `update vital_logs set systolic = 200 where user_id = '${PAT}' returning id`)).length, 0);
  assert.equal((await as(OTHER, `delete from vital_logs where healthkit_uuid = 'hk-1' returning user_id`)).length, 1, 'only their own goes');
  assert.equal((await as(PAT, `select 1 from vital_logs where healthkit_uuid = 'hk-1'`)).length, 1);

  const seen = () => as(DOC, `select source, source_name from vital_logs where healthkit_uuid = 'hk-1'`);
  assert.deepEqual(await seen(), [], 'a doctor without a link sees nothing');
  await db.exec(`insert into care_links (doctor_id, patient_id, patient_email, status) values ('${DOC}', '${PAT}', 'pat@example.com', 'accepted')`);
  assert.deepEqual(await seen(), [{ source: 'healthkit', source_name: 'OMRON connect' }], 'the care team sees where it came from');
  assert.equal((await as(DOC, `update vital_logs set source = 'manual' returning id`)).length, 0);
  assert.equal((await as(DOC, `delete from vital_logs returning id`)).length, 0);
  await assert.rejects(add(DOC, PAT, 'hk-3'), /row-level security/);
  await db.exec(`update care_links set status = 'revoked'`);
  assert.deepEqual(await seen(), [], 'not after sharing ends');

  await assert.rejects(as(PAT, `update vital_logs set source = 'guess'`), /check/);
  await assert.rejects(as(PAT, `update vital_logs set source_name = repeat('x', 101)`), /check/);

  assert.equal((await as(PAT, `delete from vital_logs where healthkit_uuid = 'hk-1' returning id`)).length, 1);
  await add(PAT, PAT, 'hk-4');
  await as(PAT, 'select delete_my_account()');
  assert.equal((await db.query(`select 1 from vital_logs where user_id = '${PAT}'`)).rows.length, 0);
});
