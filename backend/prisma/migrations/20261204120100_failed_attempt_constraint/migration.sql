ALTER TABLE "PaymentAttempt"
  DROP CONSTRAINT "PaymentAttempt_state_shape",
  ADD CONSTRAINT "PaymentAttempt_state_shape" CHECK (
      ("state" = 'INITIALIZING' AND "tokenDigest" IS NULL AND "paymentId" IS NULL)
      OR ("state" IN ('OPEN', 'FAILED') AND "tokenDigest" IS NOT NULL AND "paymentId" IS NULL)
      OR ("state" IN ('APPLIED', 'REVERSAL_REQUIRED') AND "tokenDigest" IS NOT NULL AND "paymentId" IS NOT NULL)
    );
