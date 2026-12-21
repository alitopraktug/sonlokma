BEGIN;

CREATE TYPE "PaymentAttemptState" AS ENUM ('INITIALIZING', 'OPEN', 'APPLIED', 'REVERSAL_REQUIRED');
CREATE TYPE "PaymentReversalState" AS ENUM ('REQUIRED', 'IN_PROGRESS', 'REVIEW', 'SUCCEEDED', 'FAILED');

CREATE TABLE "PaymentAttempt" (
    "id" UUID PRIMARY KEY,
    "orderId" UUID NOT NULL REFERENCES "Order"("id") ON DELETE RESTRICT ON UPDATE CASCADE,
    "state" "PaymentAttemptState" NOT NULL DEFAULT 'INITIALIZING',
    "amountKurus" INTEGER NOT NULL CHECK ("amountKurus" > 0),
    "tokenDigest" CHAR(64),
    "paymentId" VARCHAR(128),
    "createdAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "PaymentAttempt_state_shape" CHECK (
      ("state" = 'INITIALIZING' AND "tokenDigest" IS NULL AND "paymentId" IS NULL)
      OR ("state" = 'OPEN' AND "tokenDigest" IS NOT NULL AND "paymentId" IS NULL)
      OR ("state" IN ('APPLIED', 'REVERSAL_REQUIRED') AND "tokenDigest" IS NOT NULL AND "paymentId" IS NOT NULL)
    )
);
CREATE UNIQUE INDEX "PaymentAttempt_tokenDigest_key" ON "PaymentAttempt" ("tokenDigest");
CREATE UNIQUE INDEX "PaymentAttempt_paymentId_key" ON "PaymentAttempt" ("paymentId");
CREATE INDEX "PaymentAttempt_orderId_idx" ON "PaymentAttempt" ("orderId");
CREATE UNIQUE INDEX "PaymentAttempt_one_active_per_order" ON "PaymentAttempt" ("orderId")
    WHERE "state" IN ('INITIALIZING', 'OPEN');

CREATE TABLE "PaymentItem" (
    "paymentTransactionId" VARCHAR(128) PRIMARY KEY,
    "attemptId" UUID NOT NULL REFERENCES "PaymentAttempt"("id") ON DELETE RESTRICT ON UPDATE CASCADE,
    "itemId" VARCHAR(128) NOT NULL,
    "amountKurus" INTEGER NOT NULL CHECK ("amountKurus" > 0)
);
CREATE INDEX "PaymentItem_attemptId_idx" ON "PaymentItem" ("attemptId");

CREATE TABLE "PaymentReversal" (
    "attemptId" UUID PRIMARY KEY REFERENCES "PaymentAttempt"("id") ON DELETE RESTRICT ON UPDATE CASCADE,
    "state" "PaymentReversalState" NOT NULL DEFAULT 'REQUIRED',
    "createdAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX "PaymentReversal_state_idx" ON "PaymentReversal" ("state");

COMMIT;
