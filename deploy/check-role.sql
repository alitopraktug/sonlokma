\set ON_ERROR_STOP on
BEGIN;
INSERT INTO "User" (id, role, phone) VALUES ('00000000-0000-4000-8000-000000000001', 'ADMIN', '+12025550123');
INSERT INTO "Neighborhood" (id,name,district,city,lat,lng)
VALUES ('00000000-0000-4000-8000-000000000002','test','test','test',0,0);
INSERT INTO "Business" (id,"ownerId","neighborhoodId",name,category,address,lat,lng)
VALUES ('00000000-0000-4000-8000-000000000003','00000000-0000-4000-8000-000000000001',
  '00000000-0000-4000-8000-000000000002','test','CAFE','test',0,0);
SET LOCAL ROLE sonlokma_runtime;
INSERT INTO "AdminBusinessDecision" ("actorId","businessId","previousStatus","nextStatus")
VALUES ('00000000-0000-4000-8000-000000000001','00000000-0000-4000-8000-000000000003','PENDING','APPROVED');
DO $$
BEGIN
  IF NOT has_table_privilege(current_user, '"PickupNotification"', 'SELECT')
    OR NOT has_table_privilege(current_user, '"PickupNotification"', 'INSERT')
    OR NOT has_table_privilege(current_user, '"PickupNotification"', 'UPDATE')
    OR NOT has_table_privilege(current_user, '"PickupNotification"', 'DELETE') THEN
    RAISE EXCEPTION 'PickupNotification runtime privileges missing';
  END IF;
END $$;
DO $$
DECLARE stmt text;
BEGIN
  FOREACH stmt IN ARRAY ARRAY[
    'SELECT * FROM "AdminBusinessDecision"',
    'UPDATE "AdminBusinessDecision" SET "createdAt" = now()',
    'DELETE FROM "AdminBusinessDecision"',
    'TRUNCATE "AdminBusinessDecision"',
    'ALTER TABLE "AdminBusinessDecision" DISABLE ROW LEVEL SECURITY',
    'DELETE FROM "_prisma_migrations"'
  ] LOOP
    BEGIN
      EXECUTE stmt;
      RAISE EXCEPTION 'Unexpected permission: %', stmt;
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
  END LOOP;
END $$;
ROLLBACK;
