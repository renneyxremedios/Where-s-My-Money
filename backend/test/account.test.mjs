import assert from 'node:assert/strict';
import { test } from 'node:test';
import { handleApi } from '../worker.mjs';

const env = process.env;
const origin = 'http://127.0.0.1:8774';
const initial = JSON.stringify({ version: 1, currency: 'PHP', funds: 0, expenses: [] });
const updated = JSON.stringify({ version: 2, currency: 'PHP', funds: 500, expenses: [], income: [] });

function request(path, { method = 'GET', body, cookie, account, requestOrigin = origin } = {}) {
  const headers = new Headers();
  if (cookie) headers.set('Cookie', cookie);
  if (account) headers.set('X-WMM-Account', account);
  if (body) {
    headers.set('Origin', requestOrigin);
    headers.set('Content-Type', 'application/json');
  }
  return handleApi(new Request(`${origin}/api/${path}`, {
    method, headers, body: body && JSON.stringify(body),
  }), env);
}

async function newTestAccount() {
  const email = `preview-${crypto.randomUUID()}@example.test`;
  const password = crypto.randomUUID();
  const signUp = await request('auth/sign-up/email', {
    method: 'POST', body: { email, password, name: 'Preview Test' },
  });
  assert.equal(signUp.status, 200);
  const signIn = await request('auth/sign-in/email', { method: 'POST', body: { email, password } });
  assert.equal(signIn.status, 200);
  const cookie = signIn.headers.getSetCookie().map((value) => value.split(';')[0]).join('; ');
  const session = await request('account', { cookie });
  const { user } = await session.json();
  assert.equal(user.email, email);
  return { cookie, account: user.id };
}

test('requires server-side account configuration', async () => {
  const response = await handleApi(new Request(`${origin}/api/account`), {});
  assert.equal(response.status, 503);
});

test('Neon sign-in, ledger isolation, retryable import, and concurrent saves', {
  skip: env.RUN_NEON_INTEGRATION !== '1' && 'Uses synthetic accounts on an isolated, migrated Neon branch',
}, async () => {
  assert.equal((await request('ledger')).status, 401);
  const [owner, second] = await Promise.all([newTestAccount(), newTestAccount()]);
  const save = { ...owner, method: 'POST', body: { snapshot: initial } };
  assert.equal((await request('ledger/import', { ...save, account: second.account })).status, 401);
  assert.equal((await request('ledger/import', { ...save, requestOrigin: 'https://example.test' })).status, 403);
  assert.equal((await request('ledger/import', save)).status, 200);
  assert.equal((await request('ledger/import', save)).status, 200);
  assert.equal((await request('ledger/import', { ...save, body: { snapshot: updated } })).status, 409);
  assert.deepEqual(await (await request('ledger', second)).json(), { revision: 0, snapshot: null });

  const results = await Promise.all(Array.from({ length: 2 }, () => request('ledger', {
    ...owner, method: 'PUT', body: { revision: 1, snapshot: updated },
  })));
  assert.deepEqual(results.map((response) => response.status).sort(), [200, 409]);
  assert.equal((await request('ledger/import', save)).status, 200);
  assert.deepEqual(await (await request('ledger', owner)).json(), { revision: 2, snapshot: updated });
  assert.equal((await request('auth/sign-out', { ...owner, method: 'POST', body: {} })).status, 200);
  assert.equal((await request('ledger', owner)).status, 401);
});
