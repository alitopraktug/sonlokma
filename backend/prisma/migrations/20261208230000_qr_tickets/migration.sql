CREATE TABLE "QrTicket" (
    "id" UUID NOT NULL,
    "orderId" UUID NOT NULL,
    "tokenDigest" CHAR(64) NOT NULL,
    "shortCodeDigest" CHAR(64) NOT NULL,
    "createdAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "expiresAt" TIMESTAMPTZ(3) NOT NULL,
    "usedAt" TIMESTAMPTZ(3),
    "revokedAt" TIMESTAMPTZ(3),
    CONSTRAINT "QrTicket_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "QrTicket_orderId_fkey"
        FOREIGN KEY ("orderId") REFERENCES "Order"("id")
        ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT "QrTicket_expiry_check"
        CHECK ("expiresAt" > "createdAt")
);

CREATE UNIQUE INDEX "QrTicket_tokenDigest_key"
    ON "QrTicket"("tokenDigest");

CREATE UNIQUE INDEX "QrTicket_shortCodeDigest_key"
    ON "QrTicket"("shortCodeDigest");

CREATE INDEX "QrTicket_orderId_idx"
    ON "QrTicket"("orderId");

CREATE INDEX "QrTicket_expiresAt_idx"
    ON "QrTicket"("expiresAt");

CREATE UNIQUE INDEX "QrTicket_one_active_per_order"
    ON "QrTicket"("orderId")
    WHERE "usedAt" IS NULL AND "revokedAt" IS NULL;

CREATE TABLE "QrVerificationLimit" (
    "userId" UUID NOT NULL,
    "windowStart" TIMESTAMPTZ(3) NOT NULL,
    "attempts" INTEGER NOT NULL DEFAULT 0,
    CONSTRAINT "QrVerificationLimit_pkey" PRIMARY KEY ("userId"),
    CONSTRAINT "QrVerificationLimit_attempts_check"
        CHECK ("attempts" >= 0)
);
