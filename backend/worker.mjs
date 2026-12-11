import { handleAuthProxyRequest, NEON_AUTH_SESSION_DATA_COOKIE_NAME } from '@neondatabase/auth/server';
import { neonLedger } from './ledger.mjs';

const authPaths = new Map([
  ['sign-in/email', 'POST'],
  ['sign-up/email', 'POST'],
  ['sign-out', 'POST'],
  ['email-otp/send-verification-otp', 'POST'],
  ['email-otp/verify-email', 'POST'],
  ['email-otp/request-password-reset', 'POST'],
  ['email-otp/reset-password', 'POST'],
]);
const maxBodyBytes = 8 * 1024 * 1024;

function json(data, status = 200, responseHeaders = new Headers()) {
  const headers = new Headers({ 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff' });
  for (const cookie of responseHeaders.getSetCookie()) {
    if (!cookie.startsWith(`${NEON_AUTH_SESSION_DATA_COOKIE_NAME}=`)) headers.append('Set-Cookie', cookie);
  }
  return Response.json(data, { status, headers });
}

async function ledgerBody(request) {
  if (!request.body) return null;
  const reader = request.body.getReader();
  const decoder = new TextDecoder();
  let size = 0;
  let body = '';
  for (;;) {
    const { value, done } = await reader.read();
    if (done) break;
    size += value.byteLength;
    if (size > maxBodyBytes) {
      await reader.cancel();
      return null;
    }
    body += decoder.decode(value, { stream: true });
  }
  try {
    const data = JSON.parse(body + decoder.decode());
    if (typeof data.snapshot !== 'string') return null;
    const snapshot = JSON.parse(data.snapshot);
    if (![1, 2].includes(snapshot.version) || !Array.isArray(snapshot.expenses) ||
        !Object.hasOwn(snapshot, 'funds')) return null;
    return data;
  } catch {
    return null;
  }
}

function proxyAuth(request, path, env) {
  return handleAuthProxyRequest({
    request,
    path,
    baseUrl: env.NEON_AUTH_BASE_URL,
    cookieSecret: env.NEON_AUTH_COOKIE_SECRET,
  });
}

export async function handleApi(request, env, database) {
  const url = new URL(request.url);
  if (!env.DATABASE_URL || !env.NEON_AUTH_BASE_URL || !env.NEON_AUTH_COOKIE_SECRET) {
    return json({ message: 'Account service is unavailable.' }, 503);
  }
  if (request.method !== 'GET' &&
      (request.headers.get('origin') !== url.origin ||
       request.headers.get('content-type')?.split(';')[0] !== 'application/json')) {
    return json({ message: 'Request origin or content type is invalid.' }, 403);
  }
  try {
    if (url.pathname.startsWith('/api/auth/')) {
      const path = url.pathname.slice('/api/auth/'.length);
      if (authPaths.get(path) !== request.method) return json({ message: 'Not found.' }, 404);
      const response = await proxyAuth(request, path, env);
      if (!response.ok) {
        const body = await response.json().catch(() => ({}));
        return json({ code: body?.code, message: 'The account request could not be completed.' }, response.status, response.headers);
      }
      return json({}, 200, response.headers);
    }

    const isAccount = url.pathname === '/api/account' && request.method === 'GET';
    const isLedger = url.pathname === '/api/ledger' && ['GET', 'PUT'].includes(request.method);
    const isImport = url.pathname === '/api/ledger/import' && request.method === 'POST';
    if (!isAccount && !isLedger && !isImport) return json({ message: 'Not found.' }, 404);

    // Check the live Neon session on each ledger request, including after logout in another tab.
    const sessionHeaders = new Headers(request.headers);
    const cookies = (sessionHeaders.get('cookie') || '').split(';').map((cookie) => cookie.trim());
    sessionHeaders.set('cookie', cookies.filter((cookie) => !cookie.startsWith(`${NEON_AUTH_SESSION_DATA_COOKIE_NAME}=`)).join('; '));
    const sessionRequest = new Request(new URL('/api/auth/get-session', url), { headers: sessionHeaders });
    const sessionResponse = await proxyAuth(sessionRequest, 'get-session', env);
    if (!sessionResponse.ok) return json({ message: 'Could not verify this session.' }, 503);
    const session = await sessionResponse.json();
    const user = session?.user;
    const signedIn = typeof user?.id === 'string' && typeof user.email === 'string';
    const reply = (data, status) => json(data, status, sessionResponse.headers);
    if (isAccount) {
      return reply({ user: signedIn ? { id: user.id, email: user.email } : null });
    }
    if (!signedIn) return reply({ message: 'Sign in to access your ledger.' }, 401);
    if (request.headers.get('x-wmm-account') !== user.id) {
      return reply({ message: 'The signed-in account changed. Sign in again.' }, 401);
    }
    const store = database ?? neonLedger(env.DATABASE_URL);
    if (request.method === 'GET') return reply(await store.read(user.id));
    const data = await ledgerBody(request);
    if (!data || (!isImport && (!Number.isInteger(data.revision) || data.revision < 0 || data.revision >= 2147483647))) {
      return reply({ message: 'The ledger data is invalid or too large.' }, 400);
    }
    const saved = isImport
      ? await store.import(user.id, data.snapshot)
      : await store.write(user.id, data.revision, data.snapshot);
    return saved ? reply(saved) : reply({ message: 'This account already has a newer ledger.' }, 409);
  } catch {
    return json({ message: 'Account service is temporarily unavailable.' }, 503);
  }
}

export default {
  fetch(request, env) {
    return new URL(request.url).pathname.startsWith('/api/')
      ? handleApi(request, env)
      : env.ASSETS.fetch(request);
  },
};
