ALTER TABLE "User" ADD COLUMN "contactPhone" VARCHAR(13);
ALTER TABLE "User" ADD CONSTRAINT "User_contactPhone_format_check"
  CHECK ("contactPhone" IS NULL OR "contactPhone" ~ '^\+905[0-9]{9}$');
