import assert from 'node:assert/strict';
import { test } from 'node:test';
import { handleApi } from '../worker.mjs';
import { validSnapshot } from '../generated/validate-ledger.mjs';

const env = process.env;
const origin = 'http://127.0.0.1:8774';
const initial = JSON.stringify({ version: 1, currency: 'PHP', funds: 0, expenses: [] });
const updated = JSON.stringify({ version: 2, currency: 'PHP', funds: 500, expenses: [], income: [] });
const mockedEnv = {
  DATABASE_URL: 'unused',
  NEON_AUTH_BASE_URL: 'https://auth.example.test',
  NEON_AUTH_COOKIE_SECRET: 'mock-cookie-secret-for-server-testing',
};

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

test('password recovery gives the same responses for missing accounts', async (t) => {
  const body = { email: 'person@example.test', otp: '123456', type: 'forget-password' };
  const responses = [
    Response.json({ success: true }),
    Response.json({ code: 'USER_NOT_FOUND' }, { status: 404 }),
    Response.json({ code: 'INVALID_OTP' }, { status: 400 }),
    Response.json({ code: 'USER_NOT_FOUND' }, { status: 404 }),
    Response.json({ success: true }),
  ];
  t.mock.method(globalThis, 'fetch', async () => responses.shift());
  const recover = async (action) => {
    const response = await handleApi(new Request(`${origin}/api/auth/email-otp/${action}`, {
      method: 'POST',
      headers: { Origin: origin, 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
    }), mockedEnv);
    return { status: response.status, body: await response.json() };
  };
  const sent = { status: 200, body: {} };
  assert.deepEqual(await recover('request-password-reset'), sent);
  assert.deepEqual(await recover('request-password-reset'), sent);
  const invalid = {
    status: 400,
    body: { code: 'INVALID_OTP', message: 'The reset code is invalid or expired.' },
  };
  assert.deepEqual(await recover('check-verification-otp'), invalid);
  assert.deepEqual(await recover('check-verification-otp'), invalid);
  assert.deepEqual(await recover('check-verification-otp'), sent);
});

test('cloud validation supports old backups and borrowed loans and rejects undecodable records', () => {
  const expense = { id: 'expense', category: 'food', note: 'Coffee', amount: 500, day: '2026-12-05', counted: false };
  assert.equal(validSnapshot(initial), true);
  assert.equal(validSnapshot(updated), true);
  const loan = {
    id: 'friend-loan', lender: 'Alex', amount: 100000,
    borrowedOn: '2026-12-01', dueOn: '2027-01-31',
    repayment: 'monthly', monthlyAmount: 20000, lateRate: 250, paid: false,
  };
  const withLoan = { ...JSON.parse(updated), version: 3, borrowedLoans: [loan] };
  assert.equal(validSnapshot(JSON.stringify(withLoan)), true);
  assert.equal(validSnapshot(JSON.stringify({ ...withLoan, version: 2 })), false);
  assert.equal(validSnapshot(JSON.stringify({ ...withLoan, borrowedLoans: [loan, loan] })), false);
  assert.equal(validSnapshot(JSON.stringify({
    ...withLoan, borrowedLoans: [{ ...loan, dueOn: '2026-11-30' }],
  })), false);
  assert.equal(validSnapshot(JSON.stringify({ ...JSON.parse(initial), expenses: [expense] })), true);
  assert.equal(validSnapshot(JSON.stringify({ ...JSON.parse(initial), expenses: [{ ...expense, amount: '500' }] })), false);
  assert.equal(validSnapshot(JSON.stringify({ ...JSON.parse(initial), expenses: Array(20001).fill(expense) })), false);
});

test('account API limits auth bodies and handles denied rate-limit decisions', async (t) => {
  const upstream = t.mock.method(globalThis, 'fetch', async () => Response.json({}));
  const signIn = (email, config) => handleApi(new Request(`${origin}/api/auth/sign-in/email`, {
    method: 'POST',
    headers: { Origin: origin, 'Content-Type': 'application/json' },
    body: JSON.stringify({ email, password: 'test-password' }),
  }), config);
  assert.equal((await signIn('x'.repeat(8192), mockedEnv)).status, 413);
  for (const email of [undefined, 'a@@example.test', 'a..b@example.test', 'a@example..test']) {
    const invalid = await signIn(email, mockedEnv);
    assert.equal(invalid.status, 400);
    assert.equal((await invalid.json()).code, 'INVALID_EMAIL');
  }
  const keys = [];
  const deniedEnv = {
    ...mockedEnv,
    AUTH_EMAIL_LIMIT: { limit: ({ key }) => {
      keys.push(key);
      return { success: false };
    } },
  };
  const denied = await signIn('sample@example.test', deniedEnv);
  assert.equal(denied.status, 429);
  assert.equal(denied.headers.get('retry-after'), '60');
  assert.equal((await signIn(' SAMPLE@example.test ', deniedEnv)).status, 429);
  assert.equal(keys[0], keys[1]);
  assert.equal(upstream.mock.callCount(), 0);
});

test('signup, verification and reset share a send quota without blocking verification', async (t) => {
  const upstream = t.mock.method(globalThis, 'fetch', async () => Response.json({}));
  const keys = new Set();
  const config = {
    ...mockedEnv,
    AUTH_SEND_LIMIT: { limit({ key }) {
      const success = !keys.has(key);
      keys.add(key);
      return { success };
    } },
  };
  const post = (path, email) => handleApi(new Request(origin + '/api/auth/' + path, {
    method: 'POST',
    headers: { Origin: origin, 'Content-Type': 'application/json' },
    body: JSON.stringify({ email }),
  }), config);
  const address = 'sample@example.test';
  assert.equal((await post('sign-up/email', address)).status, 200);
  for (const path of ['email-otp/send-verification-otp', 'email-otp/request-password-reset']) {
    const denied = await post(path, ' SAMPLE@example.test ');
    assert.equal(denied.status, 429);
    assert.equal(denied.headers.get('retry-after'), '60');
  }
  assert.equal((await post('email-otp/verify-email', address)).status, 200);
  assert.equal((await post('email-otp/request-password-reset', 'other@example.test')).status, 200);
  assert.equal(keys.size, 2);
  assert.equal(upstream.mock.callCount(), 3);
});

test('public account access requires a verified email', async (t) => {
  const user = { id: 'test-user', email: 'sample@example.test', emailVerified: false };
  t.mock.method(globalThis, 'fetch', async () => Response.json({ user }));
  const account = () => handleApi(new Request('https://app.example.test/api/account'), mockedEnv);
  assert.deepEqual(await (await account()).json(), { user: null });
  user.emailVerified = true;
  assert.deepEqual(await (await account()).json(), { user: { id: user.id, email: user.email } });
});

test('account deletion checks the migration and reauthenticates before requesting deletion', async (t) => {
  const user = { id: 'test-user', email: 'sample@example.test', emailVerified: true };
  const config = {
    ...mockedEnv, NEON_PROJECT_ID: 'test-project', NEON_BRANCH_ID: 'test-branch', NEON_ACCOUNT_DELETE_KEY: 'mock-key',
  };
  let deletionCount = 0;
  let configuredAuthUrl = 'https://another-branch.example.test';
  t.mock.method(globalThis, 'fetch', async (target, init) => {
    const url = new URL(target);
    if (url.hostname === 'console.neon.tech') {
      if (url.pathname === '/api/v2/projects/test-project/branches/test-branch/auth') {
        return Response.json({ base_url: configuredAuthUrl });
      }
      assert.equal(url.pathname, '/api/v2/projects/test-project/branches/test-branch/auth/users/test-user');
      assert.equal(init.method, 'DELETE');
      deletionCount++;
      return new Response(null, { status: 204 });
    }
    if (url.pathname === '/get-session') return Response.json({ user });
    if (url.pathname === '/sign-out') return Response.json({});
    if (url.pathname === '/sign-in/email') {
      if (JSON.parse(init.body).password !== 'test-password') return Response.json({}, { status: 401 });
      return Response.json({ user }, { headers: { 'Set-Cookie': '__Secure-neon-auth.session_token=mock; Path=/' } });
    }
    throw new Error(`Unexpected test request to ${url.pathname}`);
  });
  const remove = (password, ready) => handleApi(new Request(`${origin}/api/account`, {
    method: 'DELETE',
    headers: { Origin: origin, 'Content-Type': 'application/json', 'X-WMM-Account': user.id },
    body: JSON.stringify({ password }),
  }), config, { deletionReady: async () => ready });
  assert.equal((await remove('test-password', false)).status, 503);
  assert.equal((await remove('incorrect-password', true)).status, 403);
  assert.equal((await remove('test-password', true)).status, 503);
  assert.equal(deletionCount, 0);
  configuredAuthUrl = mockedEnv.NEON_AUTH_BASE_URL;
  const removed = await remove('test-password', true);
  assert.equal(removed.status, 200);
  assert.equal(deletionCount, 1);
  assert.match(removed.headers.get('set-cookie'), /Max-Age=0/);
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

test('reset checks the code before testing reuse and only resets on a confirmed mismatch', async (t) => {
  const email = 'person@example.test';
  const otp = '123456';
  const paths = [];
  let verified = false;
  let proof;
  t.mock.method(globalThis, 'fetch', async (target, init) => {
    const path = new URL(target).pathname;
    paths.push(path);
    if (path === '/get-session') return Response.json({ user: { email } });
    const data = JSON.parse(init.body);
    if (path === '/email-otp/check-verification-otp') {
      assert.deepEqual(data, { email, otp, type: 'forget-password' });
      return Response.json({ success: verified });
    }
    if (path === '/sign-in/email') {
      assert.equal(data.rememberMe, false);
      return proof;
    }
    if (path === '/sign-out') return Response.json({ success: true });
    assert.equal(path, '/email-otp/reset-password');
    assert.deepEqual(data, { email, otp, password: 'different-password' });
    return Response.json({ success: true });
  });
  const reset = (password) => handleApi(new Request(origin + '/api/auth/email-otp/reset-password', {
    method: 'POST', headers: { Origin: origin, 'Content-Type': 'application/json' },
    body: JSON.stringify({ email, otp, password }),
  }), mockedEnv);

  assert.equal((await (await reset('existing-password')).json()).code, 'INVALID_OTP');
  assert.deepEqual(paths, ['/email-otp/check-verification-otp']);
  verified = true;
  proof = Response.json({ user: { email } }, {
    headers: { 'Set-Cookie': '__Secure-neon-auth.session_token=mock; Path=/' },
  });
  const reused = await reset('existing-password');
  assert.equal(reused.status, 400);
  assert.equal((await reused.json()).code, 'PASSWORD_REUSED');
  assert.equal(reused.headers.has('Set-Cookie'), false);
  assert.equal(paths.at(-1), '/sign-out');
  proof = Response.json({}, { status: 503 });
  assert.equal((await reset('different-password')).status, 503);
  proof = Response.json({}, { status: 429 });
  assert.equal((await reset('different-password')).status, 429);
  proof = Response.json({ code: 'INVALID_EMAIL_OR_PASSWORD' }, { status: 401 });
  assert.equal((await reset('different-password')).status, 200);
  assert.equal(paths.filter((path) => path === '/email-otp/reset-password').length, 1);
});
