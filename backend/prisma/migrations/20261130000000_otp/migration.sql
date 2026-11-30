BEGIN;
CREATE TABLE "OtpChallenge" (
  "phoneKey" TEXT PRIMARY KEY,
  "digest" TEXT NOT NULL,
  "sentAt" TIMESTAMPTZ(3) NOT NULL,
  "expiresAt" TIMESTAMPTZ(3) NOT NULL,
  "failures" INTEGER NOT NULL DEFAULT 0 CHECK ("failures" BETWEEN 0 AND 5),
  "lockedUntil" TIMESTAMPTZ(3)
);
CREATE TABLE "RefreshSession" (
  "digest" TEXT PRIMARY KEY,
  "userId" UUID NOT NULL REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE,
  "expiresAt" TIMESTAMPTZ(3) NOT NULL
);
CREATE INDEX "RefreshSession_userId_idx" ON "RefreshSession" ("userId");
COMMIT;
