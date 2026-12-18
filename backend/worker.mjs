import {
  handleAuthProxyRequest,
  NEON_AUTH_SESSION_COOKIE_NAME,
  NEON_AUTH_SESSION_DATA_COOKIE_NAME,
} from '@neon/auth/server';
import { deleteAccount, deletionConfigured } from './account-deletion.mjs';
import { validSnapshot } from './generated/validate-ledger.mjs';
import { neonLedger } from './ledger.mjs';

const requestResetCode = 'email-otp/request-password-reset';
const verifyResetCode = 'email-otp/check-verification-otp';
const updatePassword = 'email-otp/reset-password';
const missingAccountCodes = new Set(['USER_NOT_FOUND', 'ACCOUNT_NOT_FOUND', 'EMAIL_NOT_FOUND']);
const rejectedCodeErrors = new Set(['INVALID_OTP', 'OTP_EXPIRED', 'TOO_MANY_ATTEMPTS']);
const authPaths = new Map([
  ['sign-in/email', 'POST'],
  ['sign-up/email', 'POST'],
  ['sign-out', 'POST'],
  ['email-otp/send-verification-otp', 'POST'],
  ['email-otp/verify-email', 'POST'],
  [requestResetCode, 'POST'],
  [verifyResetCode, 'POST'],
  [updatePassword, 'POST'],
]);
const maxLedgerBytes = 8 * 1024 * 1024;
const maxAuthBytes = 8 * 1024;
const signInPath = 'sign-in/email';

function json(data, status = 200, responseHeaders = new Headers()) {
  const headers = new Headers({
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff',
    'Referrer-Policy': 'no-referrer',
    'Strict-Transport-Security': 'max-age=31536000',
  });
  const retryAfter = responseHeaders.get('Retry-After');
  if (retryAfter) headers.set('Retry-After', retryAfter);
  for (const cookie of responseHeaders.getSetCookie()) {
    if (cookie.startsWith(`${NEON_AUTH_SESSION_DATA_COOKIE_NAME}=`)) continue;
    const sessionCookie = cookie.startsWith(`${NEON_AUTH_SESSION_COOKIE_NAME}=`);
    headers.append('Set-Cookie', sessionCookie && !/;\s*httponly(?:;|$)/i.test(cookie)
      ? `${cookie}; HttpOnly` : cookie);
  }
  return Response.json(data, { status, headers });
}

async function readBody(request, maxBytes) {
  if (!request.body) return { status: 400 };
  const reader = request.body.getReader();
  const decoder = new TextDecoder('utf-8', { fatal: true });
  let size = 0;
  let body = '';
  try {
    for (;;) {
      const { value, done } = await reader.read();
      if (done) break;
      size += value.byteLength;
      if (size > maxBytes) return { status: 413 };
      body += decoder.decode(value, { stream: true });
    }
    body += decoder.decode();
    const data = JSON.parse(body);
    if (data === null || typeof data !== 'object' || Array.isArray(data)) return { status: 400 };
    return { body, data };
  } catch {
    return { status: 400 };
  } finally {
    // Cancel an incomplete stream without waiting for a remote sender.
    reader.cancel().catch(() => {});
  }
}

function badBody(status) {
  return json({ message: status === 413 ? 'This request is too large.' : 'Invalid request data.' }, status);
}

function rateLimited() {
  return json({ message: 'Too many attempts. Try again shortly.' }, 429, new Headers({ 'Retry-After': '60' }));
}

const accountEmail = /^[^@.\s\x00-\x1f\x7f]+(?:\.[^@.\s\x00-\x1f\x7f]+)*@(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/i;

function validAccountEmail(value) {
  return typeof value === 'string' && value.trim().length <= 254 &&
    value.trim().indexOf('@') <= 64 && accountEmail.test(value.trim());
}

async function allowsEmail(env, email, group) {
  const limiter = (group === 'send-code' && env.AUTH_SEND_LIMIT) || env.AUTH_EMAIL_LIMIT;
  if (!limiter || typeof email !== 'string') return true;
  const address = new TextEncoder().encode(email.trim().toLowerCase());
  const digest = new Uint8Array(await crypto.subtle.digest('SHA-256', address));
  const key = Array.from(digest, (byte) => byte.toString(16).padStart(2, '0')).join('');
  return (await limiter.limit({ key: `${group}:${key}` })).success;
}

function authGroup(path) {
  if (path === 'sign-up/email' || path === requestResetCode || path === 'email-otp/send-verification-otp') return 'send-code';
  if ([verifyResetCode, updatePassword, 'email-otp/verify-email'].includes(path)) return 'verify-code';
  return path;
}

function proxyAuth(request, path, env) {
  return handleAuthProxyRequest({
    request,
    path,
    baseUrl: env.NEON_AUTH_BASE_URL,
    cookieSecret: env.NEON_AUTH_COOKIE_SECRET,
  });
}

async function resetPassword(url, { email, otp, password }, env) {
  if (typeof otp !== 'string' || !otp || typeof password !== 'string' || !password) {
    return badBody(400);
  }
  // Isolate verification from the caller's current session.
  function post(path, body, cookie) {
    const headers = new Headers({ Origin: url.origin, 'Content-Type': 'application/json' });
    if (cookie) headers.set('Cookie', cookie);
    return proxyAuth(new Request(new URL(`/api/auth/${path}`, url), {
      method: 'POST', headers, body: JSON.stringify(body),
    }), path, env);
  }
  const verified = await post(verifyResetCode, { email, otp, type: 'forget-password' });
  if (!verified.ok) return verified;
  if ((await verified.json())?.success !== true) {
    return json({ code: 'INVALID_OTP' }, 400);
  }
  const proof = await post(signInPath, { email, password, rememberMe: false });
  if (proof.ok) {
    const cookie = proof.headers.getSetCookie()
      .find((value) => value.startsWith(`${NEON_AUTH_SESSION_COOKIE_NAME}=`))?.split(';')[0];
    if (cookie) await post('sign-out', {}, cookie).catch(() => {});
    return json({ code: 'PASSWORD_REUSED' }, 400);
  }
  if (proof.status === 429) return rateLimited();
  const error = await proof.json().catch(() => null);
  if (proof.status !== 401 || error?.code !== 'INVALID_EMAIL_OR_PASSWORD') {
    return json({ message: 'Password check unavailable.' }, 503);
  }
  return post(updatePassword, { email, otp, password });
}

export async function handleApi(request, env, database) {
  const url = new URL(request.url);
  const loopback = url.hostname === '127.0.0.1' || url.hostname === 'localhost';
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
      if (path !== 'sign-out' && !await allowsIp(request, env)) return rateLimited();
      const { body, data, status } = await readBody(request, maxAuthBytes);
      if (status) return badBody(status);
      if (path !== 'sign-out' && !validAccountEmail(data.email)) {
        return json({ code: 'INVALID_EMAIL', message: 'Enter a valid email.' }, 400);
      }
      if (!await allowsEmail(env, data.email, authGroup(path))) return rateLimited();
      const response = path === updatePassword
        ? await resetPassword(url, data, env)
        : await proxyAuth(new Request(url, { method: request.method, headers: request.headers, body }), path, env);
      if (!response.ok) {
        const body = await response.json().catch(() => ({}));
        const code = body?.code;
        if (path === updatePassword && code === 'PASSWORD_REUSED') {
          return json({ code, message: 'Choose a different password from your current one.' }, 400);
        }
        if (path === requestResetCode && missingAccountCodes.has(code)) {
          return json({});
        }
        if ((path === verifyResetCode || path === updatePassword) &&
            (missingAccountCodes.has(code) || rejectedCodeErrors.has(code))) {
          return json({ code: 'INVALID_OTP', message: 'The reset code is invalid or expired.' }, 400);
        }
        return json({ code, message: 'The account request could not be completed.' }, response.status, response.headers);
      }
      if (!loopback && path === signInPath) {
        const result = await response.json();
        if (result?.user?.emailVerified !== true) {
          return json({ code: 'EMAIL_NOT_VERIFIED', message: 'Verify your email to sign in.' }, 403);
        }
      }
      if (path === requestResetCode) return json({});
      return json({}, 200, response.headers);
    }

    const isAccount = url.pathname === '/api/account' && request.method === 'GET';
    const isDeletion = url.pathname === '/api/account' && request.method === 'DELETE';
    const isLedger = url.pathname === '/api/ledger' && ['GET', 'PUT'].includes(request.method);
    const isImport = url.pathname === '/api/ledger/import' && request.method === 'POST';
    if (!isAccount && !isDeletion && !isLedger && !isImport) return json({ message: 'Not found.' }, 404);
    if (isDeletion && !await allowsIp(request, env)) return rateLimited();

    // Check the live Neon session on each ledger request, including after logout in another tab.
    const sessionHeaders = new Headers(request.headers);
    const cookies = (sessionHeaders.get('cookie') || '').split(';').map((cookie) => cookie.trim());
    sessionHeaders.set('cookie', cookies.filter((cookie) => !cookie.startsWith(`${NEON_AUTH_SESSION_DATA_COOKIE_NAME}=`)).join('; '));
    const sessionRequest = new Request(new URL('/api/auth/get-session?disableCookieCache=true', url), { headers: sessionHeaders });
    const sessionResponse = await proxyAuth(sessionRequest, 'get-session', env);
    if (!sessionResponse.ok) return json({ message: 'Could not verify this session.' }, 503);
    const session = await sessionResponse.json();
    const user = session?.user;
    const signedIn = typeof user?.id === 'string' && typeof user.email === 'string' &&
      (loopback || user.emailVerified === true);
    const reply = (data, status) => json(data, status, sessionResponse.headers);
    if (isAccount) {
      return reply({ user: signedIn ? { id: user.id, email: user.email } : null,
        ...(signedIn && deletionConfigured(env) ? { canDeleteAccount: true } : {}) });
    }
    if (!signedIn) return reply({ message: 'Sign in to access your ledger.' }, 401);
    if (request.headers.get('x-wmm-account') !== user.id) {
      return reply({ message: 'The signed-in account changed. Sign in again.' }, 401);
    }
    const store = database ?? neonLedger(env.DATABASE_URL);
    if (isDeletion) {
      const { data, status } = await readBody(request, maxAuthBytes);
      if (status) return badBody(status);
      if (typeof data.password !== 'string' || !data.password) return badBody(400);
      // Reauthentication shares the same address limit as a normal sign-in.
      if (!await allowsEmail(env, user.email, signInPath)) return rateLimited();
      return await deleteAccount(url, user, data.password, env, store, proxyAuth, json);
    }
    if (request.method === 'GET') return reply(await store.read(user.id));
    const { data, status } = await readBody(request, maxLedgerBytes);
    if (status) return badBody(status);
    if (typeof data.snapshot !== 'string' || !validSnapshot(data.snapshot) ||
        (!isImport && (!Number.isInteger(data.revision) || data.revision < 0 || data.revision >= 2147483647))) {
      return reply({ message: 'The ledger has invalid data or exceeds the record limit.' }, 400);
    }
    const saved = isImport
      ? await store.import(user.id, data.snapshot)
      : await store.write(user.id, data.revision, data.snapshot);
    return saved ? reply(saved) : reply({ message: 'This account already has a newer ledger.' }, 409);
  } catch {
    return json({ message: 'Account service is temporarily unavailable.' }, 503);
  }
}

async function allowsIp(request, env) {
  if (!env.AUTH_IP_LIMIT) return true;
  const ip = request.headers.get('CF-Connecting-IP') || 'preview';
  return (await env.AUTH_IP_LIMIT.limit({ key: ip })).success;
}

export default {
  fetch(request, env) {
    const url = new URL(request.url);
    if (url.protocol === 'http:') {
      if (request.method !== 'GET' && request.method !== 'HEAD') {
        return json({ message: 'HTTPS is required.' }, 403);
      }
      url.protocol = 'https:';
      return Response.redirect(url, 308);
    }
    return url.pathname.startsWith('/api/')
      ? handleApi(request, env)
      : env.ASSETS.fetch(request);
  },
};
