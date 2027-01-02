import assert from 'node:assert/strict';
import { createHmac, randomBytes, randomUUID } from 'node:crypto';
import { once } from 'node:events';
import { test } from 'node:test';
import express from 'express';
import { PrismaClient } from '@prisma/client';
import { createEmailConfig } from '../src/modules/auth/email-delivery.js';
import { createOtpService } from '../src/modules/auth/otp-service.js';
import { createOtpRouter } from '../src/modules/auth/otp-routes.js';
import { createAccessTokenMiddleware } from '../src/modules/auth/access-token.js';
import { createRefreshService } from '../src/modules/auth/session-service.js';
import { createUsersRouter } from '../src/modules/users/users-routes.js';

const integration = process.env.NODE_ENV === 'test' && Boolean(process.env.DATABASE_URL);
test('production email OTP, access and refresh require opt-in; disabling revokes email-only access',
  { skip: !integration }, async t => {
    const db = new PrismaClient();
    const env = { NODE_ENV: 'production', EMAIL_LOGIN_ENABLED: 'true', EMAIL_OTP_PROVIDER: 'smtp',
      SMTP_HOST: 'smtp.example.invalid', SMTP_PORT: '465', SMTP_USER: 'test',
      SMTP_PASSWORD: 'test-only', SMTP_FROM: 'sender@example.invalid' };
    const email = randomUUID() + '@example.invalid';
    const otpSecret = randomBytes(32).toString('hex'), jwtSecret = randomBytes(32).toString('hex');
    let code;
    const config = createEmailConfig(env, () => ({
      sendMail: async message => {
        code = /\d{6}/.exec(message.text)?.[0];
        return { accepted: [message.to] };
      },
      close() {}
    }));
    const service = createOtpService({ db, otpSecret, jwtSecret, sendEmail: config.sendEmail,
      emailTimeoutMs: config.timeoutMs });
    const app = express();
    app.use('/otp', createOtpRouter(service));
    app.use('/me', createUsersRouter(db, createAccessTokenMiddleware(db, () => jwtSecret, { env })));
    const server = app.listen(0, '127.0.0.1');
    await once(server, 'listening');
    t.after(async () => {
      server.closeAllConnections();
      await new Promise(resolve => server.close(resolve));
      try {
        await db.user.deleteMany({ where: { loginEmail: email } });
        await db.otpChallenge.deleteMany({ where: { phoneKey: createHmac('sha256', otpSecret)
          .update('email:' + email).digest('hex') } });
      } finally { await db.$disconnect(); }
    });
    const request = (path, data, token) => fetch('http://127.0.0.1:' + server.address().port + path,
      { method: data ? 'POST' : 'GET', headers: { 'Content-Type': 'application/json',
        ...(token && { Authorization: 'Bearer ' + token }) }, ...(data && { body: JSON.stringify(data) }) });
    assert.equal((await request('/otp/send', { email })).status, 204);
    assert.match(code, /^[0-9]{6}$/);
    const verified = await request('/otp/verify', { email, code, name: 'Synthetic', kvkkAccepted: true });
    assert.equal(verified.status, 200);
    const result = await verified.json();
    assert.equal(result.user.phoneVerified, false);
    assert.equal(result.user.loginEmail, email);
    assert.equal((await request('/me', null, result.accessToken)).status, 200);
    const refresh = createRefreshService({ db, jwtSecret, env });
    const rotated = await refresh({ refreshToken: result.refreshToken });
    assert.ok(rotated);
    env.EMAIL_LOGIN_ENABLED = 'false';
    assert.equal(createEmailConfig(env), null);
    assert.equal((await request('/me', null, rotated.accessToken)).status, 401);
    assert.equal(await refresh({ refreshToken: rotated.refreshToken }), null);
  });
