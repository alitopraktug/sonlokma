function otpIdentity(value) {
  const identity = value.trim();
  return identity.includes('@') ? { email: identity.toLowerCase() } : { phone: identity };
}

export function createSession(request = fetch) {
  let token;
  let generation = 0;
  function clear() {
    token = undefined;
    generation++;
  }
  async function call(path, body, admin = false) {
    const version = generation;
    if (admin && !token) throw new Error('401');
    const response = await request('/api/v1' + path, {
      method: body ? 'POST' : 'GET',
      headers: {
        ...(body && { 'Content-Type': 'application/json' }),
        ...(admin && { Authorization: 'Bearer ' + token })
      },
      body: body && JSON.stringify(body),
      credentials: 'omit', cache: 'no-store', redirect: 'error', mode: 'same-origin',
      signal: AbortSignal.timeout(15000)
    });
    const data = response.status === 200 ? await response.json() : null;
    if (version !== generation) throw new Error('401');
    if (!response.ok) {
      if ([401, 403].includes(response.status)) clear();
      throw new Error(String(response.status));
    }
    return data;
  }
  return {
    clear,
    send(identity) { clear(); return call('/auth/otp/send', otpIdentity(identity)); },
    async verify(value, code) {
      clear();
      const identity = otpIdentity(value);
      const data = await call('/auth/otp/verify', { ...identity, code });
      const verified = identity.email ? data?.user?.loginEmail === identity.email : data?.user?.phoneVerified;
      if (data?.user?.role !== 'ADMIN' || !verified || !data.accessToken) {
        throw new Error('403');
      }
      token = data.accessToken;
    },
    list(cursor) {
      return call('/admin/businesses/pending' + (cursor ? '?cursor=' + encodeURIComponent(cursor) : ''),
        undefined, true);
    },
    decide(id, decision) {
      if (!/^[0-9a-f-]{36}$/i.test(id) || !['APPROVED', 'REJECTED'].includes(decision)) {
        throw new Error('400');
      }
      return call('/admin/businesses/' + id + '/decision', { decision }, true);
    }
  };
}
