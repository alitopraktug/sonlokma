import { z } from 'zod';

const config = z.object({
  REVIEW_PHONE: z.string().regex(/^\+[1-9][0-9]{7,14}$/),
  REVIEW_OTP: z.string().regex(/^[0-9]{6}$/),
  REVIEW_USER_ID: z.guid().transform(value => value.toLowerCase())
});

export function createReviewOtpConfig(env = process.env) {
  if (env.NODE_ENV !== 'production') return null;
  const parsed = config.safeParse(env);
  if (!parsed.success) return null;
  const { REVIEW_PHONE: phone, REVIEW_OTP: code, REVIEW_USER_ID: userId } = parsed.data;
  return { phone, code, userId };
}
