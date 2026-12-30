ALTER TABLE "User" ADD COLUMN "loginEmail" VARCHAR(254);
CREATE UNIQUE INDEX "User_loginEmail_key" ON "User"("loginEmail");
ALTER TABLE "User" DROP CONSTRAINT "User_phone_check";
ALTER TABLE "User"
  ADD CONSTRAINT "User_loginEmail_canonical_check" CHECK (
    "loginEmail" IS NULL OR ("loginEmail" = LOWER(BTRIM("loginEmail")) AND LENGTH("loginEmail") > 0)
  ),
  ADD CONSTRAINT "User_phone_check" CHECK (
    ("phone" IS NOT NULL AND "phone" ~ '^[+][1-9][0-9]{7,14}$')
    OR ("phone" IS NULL AND NOT "phoneVerified" AND ("loginEmail" IS NOT NULL OR "deletedAt" IS NOT NULL))
  );
