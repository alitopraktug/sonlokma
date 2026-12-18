\set ON_ERROR_STOP on
\getenv password RUNTIME_DB_PASSWORD
BEGIN;
DO $$
BEGIN
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'sonlokma_runtime') THEN
    CREATE ROLE sonlokma_runtime LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
  ELSIF EXISTS (SELECT FROM pg_roles WHERE rolname = 'sonlokma_runtime'
      AND (rolsuper OR rolcreatedb OR rolcreaterole OR rolreplication OR rolbypassrls OR NOT rolcanlogin))
    OR EXISTS (SELECT FROM pg_auth_members WHERE member = 'sonlokma_runtime'::regrole)
    OR EXISTS (SELECT FROM pg_class WHERE relowner = 'sonlokma_runtime'::regrole)
    OR has_database_privilege('sonlokma_runtime', current_database(), 'CREATE') THEN
    RAISE EXCEPTION 'Unsafe existing runtime role';
  END IF;
END $$;
ALTER ROLE sonlokma_runtime PASSWORD :'password';
REVOKE CREATE ON SCHEMA public FROM PUBLIC, sonlokma_runtime;
GRANT USAGE ON SCHEMA public TO sonlokma_runtime;
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM sonlokma_runtime;
GRANT SELECT, INSERT, UPDATE, DELETE ON
  "User", "Business", "Package", "Order", "SuspendedMeal", "OtpChallenge",
  "RefreshSession", "PushDevice", "ClaimNotification", "PickupNotification", "PaymentAttempt",
  "PaymentItem", "PaymentReversal", "QrTicket", "QrVerificationLimit"
  TO sonlokma_runtime;
GRANT SELECT ON "Neighborhood" TO sonlokma_runtime;
GRANT INSERT ("actorId", "businessId", "previousStatus", "nextStatus")
  ON "AdminBusinessDecision" TO sonlokma_runtime;
COMMIT;
