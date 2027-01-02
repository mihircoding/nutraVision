// A small local stand-in for the hosted Supabase project, for tests: no Docker, no secrets, nothing live.
//
//   node supabase/local/server.mjs [--port 54321] [--cert cert.pem --key key.pem]
//
// The parts that hold NutraVision's own logic are real: every migration, the row-level security rules, the seed and
// demo data (on PGlite, a real Postgres), and the food-search, analyze-food,
// analyze-text and analyze-menu handlers. Imitated: Supabase Auth and PostgREST (only what the app uses), the USDA food database and
// Claude. Data lives in memory and is gone at exit.
import { createHmac, randomBytes, randomUUID } from 'node:crypto';
import { readFileSync, readdirSync } from 'node:fs';
import http from 'node:http';
import https from 'node:https';
import { fileURLToPath } from 'node:url';
import { PGlite } from '@electric-sql/pglite';
import { pgcrypto } from '@electric-sql/pglite/contrib/pgcrypto';
import { handleAnalyzeFood, handleAnalyzeText } from '../functions/_shared/analyze.ts';
import { parseClaudeFood } from '../functions/_shared/claude.ts';
import { handleAnalyzeMenu, parseMenu } from '../functions/_shared/menu.ts';
import { claimScanVia } from '../functions/_shared/quota.ts';
import { handleFoodSearch } from '../functions/_shared/search.ts';

const JWT_SECRET = 'local-test-only';
const HOUR = 3600;
const file = (path) => readFileSync(new URL(path, import.meta.url), 'utf8');
const b64 = (value) => Buffer.from(value).toString('base64url');
const sign = (text) => createHmac('sha256', JWT_SECRET).update(text).digest('base64url');

function jwt(claims) {
  const body = `${b64('{"alg":"HS256","typ":"JWT"}')}.${b64(JSON.stringify(claims))}`;
  return `${body}.${sign(body)}`;
}

/** The token's claims; null when it isn't ours or has expired. */
function verify(token) {
  const [head, body, signature] = (token ?? '').split('.');
  if (!signature || sign(`${head}.${body}`) !== signature) return null;
  const claims = JSON.parse(Buffer.from(body, 'base64url').toString());
  return claims.exp && claims.exp < Date.now() / 1000 ? null : claims;
}

/** The public key the app is built with. */
export const ANON_KEY = jwt({ role: 'anon', iss: 'local-test' });

class HttpError extends Error {
  constructor(status, body) { super(JSON.stringify(body)); this.status = status; this.body = body; }
}
const json = (body, status = 200) => new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });

// ---------------------------------------------------------------- database

async function openDatabase() {
  const db = new PGlite({ extensions: { pgcrypto } });
  await db.exec(file('../tests/auth_stub.sql'));
  for (const name of readdirSync(new URL('../migrations/', import.meta.url)).sort()) await db.exec(file(`../migrations/${name}`));
  for (const name of ['seed', 'demo_vitals', 'demo_symptoms', 'demo_refresh']) await db.exec(file(`../${name}.sql`));
  return db;
}

const quote = (name) => `"${name.replaceAll('"', '""')}"`;

// ---------------------------------------------------------------- PostgREST

const OPERATORS = { eq: '=', neq: '<>', gt: '>', gte: '>=', lt: '<', lte: '<=' };
const NOT_COLUMNS = new Set(['select', 'order', 'limit', 'offset', 'on_conflict', 'columns']);

/** Runs `work` as the request's user, so grants and row-level security apply as they do on the real server. */
async function asCaller(db, claims, work) {
  const role = claims?.role === 'authenticated' ? 'authenticated' : 'anon';
  try {
    return await db.transaction(async (tx) => {
      await tx.exec(`set local role ${role}`);
      await tx.query(`select set_config('request.jwt.claims', $1, true)`, [JSON.stringify(claims ?? {})]);
      return work(tx);
    });
  } catch (error) {
    if (error instanceof HttpError || !error.code) throw error;
    const custom = /^PT(\d{3})$/.exec(error.code);
    const status = custom ? Number(custom[1])
      : error.code === '42501' ? (role === 'anon' ? 401 : 403)
      : error.code === '23505' || error.code === '23503' ? 409
      : 400;
    throw new HttpError(status, { code: error.code, message: error.message, details: error.detail ?? null, hint: error.hint ?? null });
  }
}

async function rest(db, req, url, claims) {
  const target = url.pathname.slice('/rest/v1/'.length);
  if (target.startsWith('rpc/')) return rpc(db, req, target.slice(4), claims);

  const columns = new Map((await db.query(
    `select attname, format_type(atttypid, atttypmod) as type from pg_attribute
      where attrelid = to_regclass($1) and attnum > 0 and not attisdropped`, [`public.${quote(target)}`])).rows.map((r) => [r.attname, r.type]));
  if (!columns.size) throw new HttpError(404, { code: 'PGRST205', message: `Could not find the table 'public.${target}' in the schema cache` });
  const table = `public.${quote(target)}`;
  const column = (name) => {
    if (!columns.has(name)) throw new HttpError(400, { code: '42703', message: `column ${target}.${name} does not exist` });
    return quote(name);
  };

  const values = [];
  const bind = (value, type) => { values.push(value); return `$${values.length}::text::${type}`; };
  const conditions = [];
  for (const [name, raw] of url.searchParams) {
    if (NOT_COLUMNS.has(name)) continue;
    const [, op, value] = /^(\w+)\.(.*)$/s.exec(raw) ?? [];
    const type = columns.get(name);
    if (op === 'in') {
      const list = value.slice(1, -1).split(',').filter(Boolean).map((v) => v.replace(/^"(.*)"$/, '$1'));
      conditions.push(list.length ? `${column(name)} in (${list.map((v) => bind(v, type)).join(', ')})` : 'false');
    } else if (OPERATORS[op]) {
      conditions.push(`${column(name)} ${OPERATORS[op]} ${bind(value, type)}`);
    } else {
      throw new HttpError(400, { code: 'PGRST100', message: `The local test server doesn't support the filter ${name}=${raw}` });
    }
  }
  const where = conditions.length ? ` where ${conditions.join(' and ')}` : '';
  const prefer = req.headers.get('prefer') ?? '';
  const single = (req.headers.get('accept') ?? '').includes('vnd.pgrst.object');

  let statement;
  let status = 200;
  let returnsRows = true;
  if (req.method === 'GET') {
    if (![null, '*'].includes(url.searchParams.get('select'))) throw new HttpError(400, { code: 'PGRST100', message: 'The local test server only supports select=*' });
    const order = (url.searchParams.get('order') ?? '').split(',').filter(Boolean).map((part) => {
      const [name, ...options] = part.split('.');
      return column(name) + (options.includes('desc') ? ' desc' : ' asc')
        + (options.includes('nullsfirst') ? ' nulls first' : options.includes('nullslast') ? ' nulls last' : '');
    });
    const limit = Math.min(Number(url.searchParams.get('limit') ?? 1000), 1000);
    statement = `select * from ${table}${where}${order.length ? ` order by ${order.join(', ')}` : ''}`
      + ` limit ${limit} offset ${Number(url.searchParams.get('offset') ?? 0)}`;
  } else {
    returnsRows = prefer.includes('return=representation');
    const returning = returnsRows ? ' returning *' : '';
    if (req.method === 'DELETE') {
      statement = `delete from ${table}${where}${returning}`;
    } else {
      const body = await req.json();
      const rows = Array.isArray(body) ? body : [body];
      const names = [...new Set(rows.flatMap(Object.keys))].map(column).join(', ');
      if (req.method === 'PATCH') {
        statement = `update ${table} set (${names}) = (select ${names} from jsonb_populate_record(null::${table}, ${bind(JSON.stringify(body), 'jsonb')}))${where}${returning}`;
      } else {
        const target = (url.searchParams.get('on_conflict') ?? '').split(',').filter(Boolean).map(column).join(', ');
        const conflict = prefer.includes('resolution=ignore-duplicates') ? ` on conflict${target ? ` (${target})` : ''} do nothing` : '';
        if (prefer.includes('resolution=merge-duplicates')) throw new HttpError(400, { code: 'PGRST100', message: "The local test server doesn't support merging upserts" });
        statement = `insert into ${table} (${names}) select ${names} from jsonb_populate_recordset(null::${table}, ${bind(JSON.stringify(rows), 'jsonb')})${conflict}${returning}`;
        status = 201;
      }
    }
  }

  const rows = await asCaller(db, claims, async (tx) => {
    if (!returnsRows) { await tx.query(statement, values); return []; }
    const result = await tx.query(`with result as (${statement}) select coalesce(json_agg(result), '[]')::text as body from result`, values);
    return JSON.parse(result.rows[0].body);
  });
  if (!returnsRows) return new Response(null, { status: status === 201 ? 201 : 204 });
  if (single && rows.length !== 1) {
    throw new HttpError(406, { code: 'PGRST116', message: 'Cannot coerce the result to a single JSON object', details: `The result contains ${rows.length} rows` });
  }
  return json(single ? rows[0] : rows, status);
}

async function rpc(db, req, name, claims) {
  const text = await req.text();
  const args = text ? JSON.parse(text) : {};
  const { rows: [fn] } = await db.query(
    `select proargnames as names, array(select format_type(t, null) from unnest(proargtypes::oid[]) t) as types, prorettype = 'void'::regtype as void
       from pg_proc where proname = $1 and pronamespace = 'public'::regnamespace`, [name]);
  if (!fn) throw new HttpError(404, { code: 'PGRST202', message: `Could not find the function public.${name}` });
  const names = Object.keys(args);
  const values = names.map((n) => (Array.isArray(args[n]) && fn.types[fn.names.indexOf(n)].endsWith('[]') ? `{${args[n].map((v) => JSON.stringify(v)).join(',')}}`
    : args[n] !== null && typeof args[n] === 'object' ? JSON.stringify(args[n]) : args[n] === null ? null : String(args[n])));
  const list = names.map((n, i) => `${quote(n)} => $${i + 1}::text::${fn.types[fn.names.indexOf(n)]}`).join(', ');
  const result = await asCaller(db, claims, (tx) => tx.query(`select to_json(public.${quote(name)}(${list}))::text as body`, values));
  return fn.void ? new Response(null, { status: 204 }) : new Response(result.rows[0].body, { headers: { 'Content-Type': 'application/json' } });
}

// ---------------------------------------------------------------- Auth

const BASE32 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
/** A sign-in code as authenticator apps make it (RFC 6238): 6 digits, a new one every 30 seconds. */
export function totp(secret, at = Date.now()) {
  const bits = [...secret].map((c) => BASE32.indexOf(c).toString(2).padStart(5, '0')).join('');
  const key = Buffer.from(bits.match(/.{8}/g).map((byte) => parseInt(byte, 2)));
  const step = Buffer.alloc(8);
  step.writeBigUInt64BE(BigInt(Math.floor(at / 30_000)));
  const mac = createHmac('sha1', key).update(step).digest();
  return String((mac.readUInt32BE(mac[19] & 15) & 0x7fffffff) % 1_000_000).padStart(6, '0');
}

function authRoutes(db) {
  const refreshTokens = new Map(); // token -> { id, aal }

  const user = async (id) => {
    const { rows: [u] } = await db.query('select * from auth.users where id = $1', [id]);
    const factors = u && (await db.query(
      'select id, friendly_name, factor_type, status, created_at, updated_at from auth.mfa_factors where user_id = $1', [id])).rows;
    return u && {
      ...(factors.length && { factors }),
      id: u.id, aud: 'authenticated', role: 'authenticated', email: u.email, email_confirmed_at: u.email_confirmed_at,
      app_metadata: u.raw_app_meta_data ?? {}, user_metadata: u.raw_user_meta_data ?? {}, identities: [],
      created_at: u.created_at, updated_at: u.updated_at,
    };
  };
  const session = async (id, aal = 'aal1') => {
    const now = Math.floor(Date.now() / 1000);
    const refresh = randomUUID();
    refreshTokens.set(refresh, { id, aal });
    const who = await user(id);
    return json({
      access_token: jwt({ sub: id, role: 'authenticated', aud: 'authenticated', aal, email: who.email, session_id: randomUUID(), iat: now, exp: now + HOUR }),
      token_type: 'bearer', expires_in: HOUR, expires_at: now + HOUR, refresh_token: refresh, user: who,
    });
  };
  const fail = (status, code, msg) => { throw new HttpError(status, { code: status, error_code: code, msg }); };

  return async (req, url, claims) => {
    const route = `${req.method} ${url.pathname.slice('/auth/v1'.length)}`;
    const body = ['POST', 'PUT'].includes(req.method) ? JSON.parse((await req.text()) || '{}') : {};
    const email = typeof body.email === 'string' ? body.email.trim().toLowerCase() : null;

    if (route === 'POST /token' && url.searchParams.get('grant_type') === 'password') {
      const { rows: [u] } = await db.query(
        'select id from auth.users where email = $1 and encrypted_password = extensions.crypt($2, encrypted_password)', [email, body.password]);
      return u ? session(u.id) : fail(400, 'invalid_credentials', 'Invalid login credentials');
    }
    if (route === 'POST /token' && url.searchParams.get('grant_type') === 'refresh_token') {
      const { id, aal } = refreshTokens.get(body.refresh_token) ?? {};
      refreshTokens.delete(body.refresh_token);
      return id && await user(id) ? session(id, aal) : fail(400, 'refresh_token_not_found', 'Invalid Refresh Token: Refresh Token Not Found');
    }
    if (route === 'POST /signup') {
      if ((body.password ?? '').length < 8) fail(422, 'weak_password', 'Password should be at least 8 characters.');
      if ((await db.query('select 1 from auth.users where email = $1', [email])).rows.length) fail(422, 'user_already_exists', 'User already registered');
      const id = randomUUID();
      await db.query(
        `insert into auth.users (id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
         values ($1, 'authenticated', 'authenticated', $2, extensions.crypt($3, extensions.gen_salt('bf', 4)), now(), '{"provider":"email"}', $4, now(), now())`,
        [id, email, body.password, JSON.stringify(body.data ?? {})]);
      return session(id);
    }
    if (route === 'POST /recover') return json({}); // no mail is sent

    const who = claims?.sub && await user(claims.sub);
    if (route === 'POST /logout') {
      for (const [token, { id }] of refreshTokens) if (id === claims?.sub) refreshTokens.delete(token);
      return who ? new Response(null, { status: 204 }) : fail(403, 'user_not_found', 'User from sub claim in JWT does not exist');
    }
    if (!who) fail(403, 'user_not_found', 'User from sub claim in JWT does not exist');
    if (route === 'GET /user') return json(who);
    if (route === 'PUT /user') {
      if (body.password) await db.query(`update auth.users set encrypted_password = extensions.crypt($1, extensions.gen_salt('bf', 4)) where id = $2`, [body.password, who.id]);
      return json(await user(who.id));
    }
    // Two-step sign-in
    const verified = (who.factors ?? []).some((f) => f.status === 'verified');
    if (route === 'POST /factors') {
      if (verified && claims.aal !== 'aal2') fail(403, 'insufficient_aal', 'AAL2 required to enroll a new factor');
      const secret = [...randomBytes(32)].map((byte) => BASE32[byte & 31]).join('');
      const { rows: [{ id }] } = await db.query('insert into auth.mfa_factors (user_id, friendly_name, secret) values ($1, $2, $3) returning id',
        [who.id, body.friendly_name ?? null, secret]);
      const uri = `otpauth://totp/${encodeURIComponent(`${body.issuer}:${who.email}`)}?secret=${secret}&issuer=${body.issuer}`;
      return json({ id, type: 'totp', friendly_name: body.friendly_name ?? null, totp: { qr_code: '<svg/>', secret, uri } });
    }
    const [, method, factorId, action] = /^(\w+) \/factors\/([\w-]+)(?:\/(challenge|verify))?$/.exec(route) ?? [];
    if (factorId) {
      const { rows: [factor] } = await db.query('select * from auth.mfa_factors where id = $1 and user_id = $2', [factorId, who.id]);
      if (!factor) fail(404, 'mfa_factor_not_found', 'Factor not found');
      if (method === 'DELETE') {
        if (factor.status === 'verified' && claims.aal !== 'aal2') fail(422, 'insufficient_aal', 'AAL2 required to unenroll verified factor');
        await db.query('delete from auth.mfa_factors where id = $1', [factor.id]);
        return json({ id: factor.id });
      }
      if (action === 'challenge') return json({ id: randomUUID(), type: 'totp', expires_at: Math.floor(Date.now() / 1000) + 300 });
      if (action === 'verify') {
        // The code before and after too, for a phone whose clock is a little off.
        if (![-1, 0, 1].some((n) => totp(factor.secret, Date.now() + n * 30_000) === body.code)) {
          fail(422, 'mfa_verification_failed', 'Invalid TOTP code entered');
        }
        await db.query("update auth.mfa_factors set status = 'verified', updated_at = now() where id = $1", [factor.id]);
        return session(who.id, 'aal2');
      }
    }
    return fail(404, 'not_found', `The local test server doesn't have ${route}`);
  };
}

// ---------------------------------------------------------------- food database and AI

// Per 100 g: kcal, protein, carbs, fat, saturated fat, sodium (mg), fiber, sugar. Rounded USDA values.
const NUTRIENT_IDS = [1008, 1003, 1005, 1004, 1258, 1093, 1079, 2000];
const FOODS = [
  ['Bananas, raw', 'Foundation', null, 89, 1.1, 22.8, 0.3, 0.1, 1, 2.6, 12.2],
  ['Oatmeal, cooked with water', 'Survey (FNDDS)', null, 71, 2.5, 12, 1.5, 0.3, 4, 1.7, 0.3],
  ['Blueberries, raw', 'Foundation', null, 57, 0.7, 14.5, 0.3, 0, 1, 2.4, 10],
  ['Chicken, breast, roasted', 'SR Legacy', null, 165, 31, 0, 3.6, 1, 74, 0, 0],
  ['Rice, white, cooked', 'SR Legacy', null, 130, 2.7, 28.2, 0.3, 0.1, 1, 0.4, 0.1],
  ['INSTANT OATMEAL', 'Branded', '012345678905', 375, 12.5, 67.5, 7.5, 1.3, 5, 10, 1],
].map(([description, dataType, gtinUpc, ...per100], i) => ({
  fdcId: 900001 + i, description, dataType, ...(gtinUpc && { gtinUpc, brandName: 'TEST KITCHEN', servingSize: 40, servingSizeUnit: 'g' }),
  foodNutrients: per100.map((value, n) => ({ nutrientId: NUTRIENT_IDS[n], value })),
}));

const aiFood = (name, fdc_query, grams, values = [150, 4, 27, 2, 0.5, 5, 4, 1, 160, 180], confidence = 'high') => ({
  name, fdc_query, grams, cooking_method: 'none', confidence,
  estimate: Object.fromEntries(['kcal', 'protein_g', 'carbs_g', 'fat_g', 'sat_fat_g', 'sodium_mg', 'fiber_g', 'sugar_g',
    'potassium_mg', 'phosphorus_mg'].map((key, i) => [key, values[i]])),
});
const BUTTER = aiFood('Butter', 'Butter', 14, [100, 0.1, 0, 11.4, 7.2, 90, 0, 0, 3, 3], 'low');

/** The test photo; a note that mentions butter adds some. */
const photoOf = (note) => ({
  is_food: true, notes: 'Oatmeal with banana.', package: null,
  items: [aiFood('Oatmeal', 'Oatmeal, cooked', 234), aiFood('Banana', 'Bananas, raw', 118), ...(/butter/i.test(note ?? '') ? [BUTTER] : [])],
});

/** The foods a typed meal can hold; any other text is not food. None but the banana is in FOODS. */
const DESCRIBED = {
  egg: aiFood('Eggs', 'Egg', 100, [143, 12.6, 0.7, 9.5, 3.1, 142, 0, 0.4, 138, 198]),
  toast: aiFood('Toast', 'Toast', 30, [82, 2.7, 15, 1, 0.2, 150, 0.8, 1.6, 40, 35]),
  butter: BUTTER,
  coffee: aiFood('Coffee with milk', 'Coffee, latte', 240, [20, 1.2, 1.6, 1, 0.6, 18, 0, 1.6, 160, 30], 'medium'),
  banana: aiFood('Banana', 'Bananas, raw', 118),
};
function mealOf(text) {
  const items = Object.keys(DESCRIBED).filter((word) => text.toLowerCase().includes(word)).map((word) => DESCRIBED[word]);
  return parseClaudeFood(JSON.stringify({ is_food: items.length > 0, notes: '', package: null, items }));
}

const MENU = {
  is_menu: true, restaurant: 'Test Kitchen', more_dishes: true,
  // Name, description, section, price, grams, allergens, ingredients, then the nutrients in this order.
  dishes: [
    ['Grilled chicken salad', 'Greens, cucumber, lemon and olive oil', 'Salads', '$14', 350, [], ['chicken', 'lettuce', 'olive oil'], 380, 36, 14, 19, 3, 420, 6, 5, 780, 340],
    ['Salmon with vegetables', 'Broccoli, rice and lemon butter', 'Mains', '$22', 420, ['fish', 'milk'], ['salmon', 'broccoli', 'butter'], 610, 40, 42, 31, 8, 640, 6, 5, 980, 470],
    ['Pepperoni pizza', 'Tomato, mozzarella and pepperoni', 'Mains', '$17', 450, ['gluten', 'milk'], ['wheat dough', 'mozzarella', 'tomato'], 1180, 50, 128, 52, 22, 2600, 7, 11, 760, 810],
  ].map(([name, description, section, price, grams, allergens, ingredients, ...values]) => ({
    name, description, section, price, grams, allergens, ingredients, confidence: 'high', changes: ['Sauce on the side'],
    nutrients: Object.fromEntries(['kcal', 'protein_g', 'carbs_g', 'fat_g', 'sat_fat_g', 'sodium_mg', 'fiber_g', 'sugar_g',
      'potassium_mg', 'phosphorus_mg'].map((key, i) => [key, values[i]])),
  })),
};

/** Answers the handlers' USDA and Open Food Facts requests from FOODS. */
async function foodDatabase(url, options) {
  if (String(url).includes('openfoodfacts')) return json({ status: 0 }, 404);
  const { query, dataType, pageSize } = JSON.parse(options.body);
  const words = query.toLowerCase().split(/\W+/).filter(Boolean);
  const score = (food) => words.filter((w) => food.gtinUpc === w || food.description.toLowerCase().includes(w.replace(/s$/, ''))).length;
  const foods = FOODS.filter((f) => dataType.includes(f.dataType) && score(f)).sort((a, b) => score(b) - score(a)).slice(0, pageSize);
  return json({ foods });
}

// ---------------------------------------------------------------- server

export async function startLocalBackend({ port = 0, cert, key } = {}) {
  const db = await openDatabase();
  const auth = authRoutes(db);

  async function route(req) {
    const url = new URL(req.url);
    const claims = verify((req.headers.get('authorization') ?? '').replace(/^Bearer /i, ''));
    if (url.pathname === '/health') return json({ ok: true });
    if (!req.headers.get('apikey')) return json({ message: 'No API key found in request' }, 401);
    if (url.pathname.startsWith('/auth/v1/')) return auth(req, url, claims);
    if (!claims) return json({ code: 'PGRST301', message: 'JWT expired' }, 401);
    if (url.pathname.startsWith('/rest/v1/')) return rest(db, req, url, claims);
    if (url.pathname === '/functions/v1/food-search') return handleFoodSearch(req, { fdcKey: 'local', fetchFn: foodDatabase });
    const claimScan = claimScanVia(url.origin, ANON_KEY, (target, options) => handle(new Request(target, options)));
    if (url.pathname === '/functions/v1/analyze-food') {
      return handleAnalyzeFood(req, { fdcKey: 'local', fetchFn: foodDatabase, callClaude: async (_image, _type, _signal, note) => photoOf(note), claimScan });
    }
    if (url.pathname === '/functions/v1/analyze-text') {
      return handleAnalyzeText(req, { fdcKey: 'local', fetchFn: foodDatabase, callClaude: async (text) => mealOf(text), claimScan });
    }
    if (url.pathname === '/functions/v1/analyze-menu') {
      return handleAnalyzeMenu(req, { callClaude: async () => parseMenu(JSON.stringify(MENU)), claimScan });
    }
    return json({ message: `The local test server doesn't have ${url.pathname}` }, 404);
  }
  async function handle(req) {
    try {
      return await route(req);
    } catch (error) {
      if (error instanceof HttpError) return json(error.body, error.status);
      console.error(error);
      return json({ code: 'local', message: String(error) }, 500);
    }
  }

  const listener = async (incoming, outgoing) => {
    const stuck = setTimeout(() => console.log(new Date().toISOString().slice(11, 23), incoming.method,
      incoming.url.split('?')[0], 'still running after 5s'), 5000);
    outgoing.on('close', () => clearTimeout(stuck));
    const chunks = [];
    for await (const chunk of incoming) chunks.push(chunk);
    const req = new Request(`${cert ? 'https' : 'http'}://localhost${incoming.url}`, {
      method: incoming.method, headers: Object.entries(incoming.headers).filter(([name]) => !['connection', 'transfer-encoding'].includes(name)),
      body: chunks.length && incoming.method !== 'GET' ? Buffer.concat(chunks) : undefined,
    });
    const res = await handle(req);
    // Method, path and status only: never bodies, tokens or query strings.
    console.log(new Date().toISOString().slice(11, 23), incoming.method, incoming.url.split('?')[0], res.status);
    outgoing.writeHead(res.status, Object.fromEntries(res.headers));
    outgoing.end(Buffer.from(await res.arrayBuffer()));
  };
  const server = cert ? https.createServer({ cert, key }, listener) : http.createServer(listener);
  // Node closes idle connections after 5 seconds, so almost every screen opened a new one, and in CI's simulator a new
  // HTTPS connection sometimes stalls for over a minute.
  server.keepAliveTimeout = 10 * 60_000;
  server.on('tlsClientError', (error) => console.log(new Date().toISOString().slice(11, 23), 'TLS handshake failed:', error.code));
  await new Promise((resolve) => server.listen(port, '127.0.0.1', resolve));
  return {
    url: `${cert ? 'https' : 'http'}://localhost:${server.address().port}`,
    db,
    close: async () => { server.closeAllConnections(); await new Promise((r) => server.close(r)); await db.close(); },
  };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const option = (name) => { const i = process.argv.indexOf(`--${name}`); return i > 0 ? process.argv[i + 1] : undefined; };
  if (process.argv.includes('--print-anon-key')) {
    console.log(ANON_KEY);
  } else {
    const [cert, key] = ['cert', 'key'].map((n) => option(n) && readFileSync(option(n)));
    const { url } = await startLocalBackend({ port: Number(option('port') ?? 54321), cert, key });
    console.log(`Local backend ready at ${url}`);
  }
}
