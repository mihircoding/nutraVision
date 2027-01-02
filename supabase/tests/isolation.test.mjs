// Tries to read, change, take over and plant rows in somebody else's records, as a stranger, a doctor the patient hasn't
// accepted, their doctor, and a doctor whose access was revoked. The database is in memory.
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { after, before, test } from 'node:test';
import { PGlite } from '@electric-sql/pglite';
import { pgcrypto } from '@electric-sql/pglite/contrib/pgcrypto';

const [pat, stranger, doctor, pending] = [1, 2, 3, 4].map((n) => `a0000000-0000-4000-8000-00000000000${n}`);
/** What a row needs besides its owner. */
const TABLES = {
  food_logs: { meal: 'lunch', name: 'Soup', serving_desc: '1 cup', source: 'manual', logged_at: '2026-01-01' },
  custom_foods: { name: 'Mine', serving_desc: '1 cup' },
  workouts: { kind: 'walking', duration_min: 30, source: 'manual', started_at: '2026-01-01' },
  weight_logs: { weight_kg: 70, source: 'manual', measured_at: '2026-01-01' },
  diet_plans: { name: 'Plan' },
  vital_logs: { kind: 'glucose', glucose_mg_dl: 100, measured_at: '2026-01-01' },
  fluid_logs: { ml: 250, logged_at: '2026-01-01' },
  symptom_logs: { symptoms: '{bloating}', severity: 3, logged_at: '2026-01-01' },
};

let db;
before(async () => {
  db = new PGlite({ extensions: { pgcrypto } });
  const read = (path) => readFileSync(new URL(path, import.meta.url), 'utf8');
  await db.exec(read('./auth_stub.sql'));
  const files = readdirSync(new URL('../migrations/', import.meta.url)).filter((f) => f.endsWith('.sql')).sort();
  for (const f of files) await db.exec(read('../migrations/' + f));
  for (const [id, role] of [[pat, 'patient'], [stranger, 'patient'], [doctor, 'doctor'], [pending, 'doctor']]) {
    await db.query('insert into auth.users (id, email, raw_user_meta_data) values ($1, $2, $3)',
      [id, `${id}@example.com`, { role, full_name: 'Somebody', specialty: 'GI', license_number: 'X1' }]);
  }
  await db.exec(`update profiles set verified_at = now() where role = 'doctor'`);
  await db.query(`insert into care_links (patient_id, doctor_id, status) values ($1, $2, 'accepted'), ($1, $3, 'pending')`,
    [pat, doctor, pending]);
  for (const table of Object.keys(TABLES)) await insert(table, pat);
});
after(() => db.close());

function insert(table, owner) {
  const row = { user_id: owner, ...(table === 'diet_plans' && { author_id: owner }), ...TABLES[table] };
  const keys = Object.keys(row);
  return db.query(`insert into ${table} (${keys}) values (${keys.map((_, i) => `$${i + 1}`)})`, Object.values(row));
}
/** Runs `work` as a signed-in user, and undoes it. */
async function as(id, work) {
  await db.exec('begin');
  try {
    await db.query(`select set_config('request.jwt.claims', $1, true)`, [JSON.stringify({ sub: id, role: 'authenticated', aal: 'aal1' })]);
    await db.exec('set local role authenticated');
    return await work();
  } finally { await db.exec('rollback'); }
}
/** How many rows a statement changed; 0 when it was refused. */
async function changed(query, values) {
  try { return (await db.query(query, values)).affectedRows; } catch (e) {
    assert.match(e.message, /row-level security|permission denied/);
    return 0;
  }
}
const isRefused = /row-level security|permission denied/;

test('each table: only the owner writes, and only the accepted doctor also reads', async () => {
  for (const table of Object.keys(TABLES)) {
    const count = async () => (await db.query(`select * from ${table} where user_id = $1`, [pat])).rows.length;
    assert.equal(await as(pat, count), 1, `${table}: the owner sees it`);
    assert.equal(await as(pat, async () => { await insert(table, pat); return count(); }), 2, `${table}: the owner adds to it`);
    for (const [who, id, rows] of [['stranger', stranger, 0], ['doctor', doctor, 1], ['doctor not accepted', pending, 0]]) {
      const label = `${table}, ${who}`;
      assert.equal(await as(id, count), rows, `${label}: reads`);
      assert.equal(await as(id, () => changed(`delete from ${table} where user_id = $1`, [pat])), 0, `${label}: removes`);
      assert.equal(await as(id, () => changed(`update ${table} set user_id = $1`, [id])), 0, `${label}: takes over`);
      await assert.rejects(as(id, () => insert(table, pat)), isRefused, `${label}: plants a row`);
    }
    // Nor can someone push their own rows into another person's diary.
    await assert.rejects(as(pat, () => db.query(`update ${table} set user_id = $1`, [stranger])), isRefused, table);
  }
});

test('a doctor reads nothing once the patient revokes, and cannot undo it', async () => {
  await db.query(`update care_links set status = 'revoked' where doctor_id = $1`, [doctor]);
  for (const table of Object.keys(TABLES)) {
    assert.equal((await as(doctor, () => db.query(`select 1 from ${table}`))).rows.length, 0, table);
  }
  for (const id of [doctor, pending]) {
    assert.equal(await as(id, () => changed(`update care_links set status = 'accepted'`)), 0);
  }
});
