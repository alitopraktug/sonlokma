import { z } from 'zod';

const config = z.object({
  REVIEW_PHONE: z.string().regex(/^\+[1-9][0-9]{7,14}$/).optional(),
  REVIEW_EMAIL: z.string().trim().toLowerCase().pipe(z.email().max(254)).optional(),
  REVIEW_OTP: z.string().regex(/^[0-9]{6}$/),
  REVIEW_USER_ID: z.guid().transform(value => value.toLowerCase())
});

export function createReviewOtpConfig(env = process.env) {
  if (env.NODE_ENV !== 'production') return null;
  // Empty Compose variables count as absent. Exactly one identity is allowed.
  const parsed = config.safeParse({ ...env,
    REVIEW_PHONE: env.REVIEW_PHONE || undefined, REVIEW_EMAIL: env.REVIEW_EMAIL || undefined });
  if (!parsed.success) return null;
  const { REVIEW_PHONE: phone, REVIEW_EMAIL: email, REVIEW_OTP: code, REVIEW_USER_ID: userId } = parsed.data;
  if (Boolean(phone) === Boolean(email)) return null;
  return phone ? { phone, code, userId } : { email, code, userId, allowEmailOnly: env.APP_ENV === 'demo' };
}
