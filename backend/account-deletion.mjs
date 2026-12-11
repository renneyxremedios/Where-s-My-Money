import { NEON_AUTH_SESSION_COOKIE_NAME } from '@neon/auth/server';

export function deletionConfigured(env) {
  return Boolean(env.NEON_ACCOUNT_DELETE_KEY && env.NEON_PROJECT_ID && env.NEON_BRANCH_ID);
}

export async function deleteAccount(url, user, password, env, store, proxyAuth, json) {
  if (!deletionConfigured(env) || !await store.deletionReady()) {
    return json({ message: 'Account deletion is temporarily unavailable.' }, 503);
  }

  function authRequest(path, body, cookie) {
    const headers = new Headers({ Origin: url.origin, 'Content-Type': 'application/json' });
    if (cookie) headers.set('Cookie', cookie);
    return new Request(new URL(`/api/auth/${path}`, url), {
      headers, method: 'POST', body: JSON.stringify(body),
    });
  }

  const proof = await proxyAuth(authRequest('sign-in/email', {
    email: user.email, password, rememberMe: false,
  }), 'sign-in/email', env);
  if (!proof.ok) {
    if (proof.status === 429) return json({ message: 'Too many attempts. Try again shortly.' }, 429, proof.headers);
    if (proof.status >= 500) return json({ message: 'Could not verify your password right now.' }, 503);
    return json({ message: 'Check your current password.' }, 403);
  }

  const cookie = proof.headers.getSetCookie()
    .find((value) => value.startsWith(`${NEON_AUTH_SESSION_COOKIE_NAME}=`))?.split(';')[0];
  let deleted = false;
  try {
    const result = await proof.json();
    if (result?.user?.id !== user.id || !cookie) {
      return json({ message: 'Could not verify your account.' }, 403);
    }

    const [project, branch] = [env.NEON_PROJECT_ID, env.NEON_BRANCH_ID].map(encodeURIComponent);
    const authManagement = `https://console.neon.tech/api/v2/projects/${project}/branches/${branch}/auth`;
    const options = {
      headers: { Authorization: `Bearer ${env.NEON_ACCOUNT_DELETE_KEY}` },
      redirect: 'error',
      signal: AbortSignal.timeout(8000),
    };
    const configuration = await fetch(authManagement, options);
    const auth = configuration.ok ? await configuration.json() : null;
    // Ensure a branch restored from production cannot use the production deletion target.
    if (typeof auth?.base_url !== 'string' ||
        auth.base_url.replace(/\/+$/, '') !== env.NEON_AUTH_BASE_URL.replace(/\/+$/, '')) {
      return json({ message: 'Account deletion is temporarily unavailable.' }, 503);
    }
    const response = await fetch(`${authManagement}/users/${encodeURIComponent(user.id)}`, {
      ...options, method: 'DELETE',
    });
    if (!response.ok) return json({ message: 'Could not delete your account. Try again.' }, 503);
    deleted = true;
    // Neon removes the identity and its sessions. Postgres removes the ledger in the same delete.
    return json({}, 200, new Headers({
      'Set-Cookie': `${NEON_AUTH_SESSION_COOKIE_NAME}=; Path=/; Max-Age=0; Secure; HttpOnly; SameSite=Lax`,
    }));
  } finally {
    if (!deleted && cookie) {
      // Dispose of the server-only reauthentication session after a failed deletion.
      await proxyAuth(authRequest('sign-out', {}, cookie), 'sign-out', env).catch(() => {});
    }
  }
}
