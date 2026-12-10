BEGIN;

DO $$
BEGIN
  IF current_database() <> 'sonlokma_loadtest' THEN
    RAISE EXCEPTION 'Use the sonlokma_loadtest database for benchmark fixtures.';
  END IF;
END $$;

INSERT INTO "Neighborhood" (id, name, district, city, lat, lng)
VALUES ('1173e935-c9ab-42e8-8217-5cbc64aa1158', 'Benchmark', 'Benchmark', 'Benchmark', 37, 35)
ON CONFLICT (id) DO NOTHING;

INSERT INTO "User" (id, phone, "phoneVerified", name, role)
VALUES ('74fd468b-5483-4b15-a058-0419bc418723', '+12025550124', true, 'Benchmark Business Owner', 'BUSINESS')
ON CONFLICT (id) DO NOTHING;

INSERT INTO "Business" (id, "ownerId", "neighborhoodId", name, category, address, lat, lng, status)
SELECT md5('sonlokma-loadtest-business-' || n)::uuid, '74fd468b-5483-4b15-a058-0419bc418723',
       '1173e935-c9ab-42e8-8217-5cbc64aa1158', 'Benchmark Business ' || n, 'BAKERY', 'Test address', 37, 35, 'APPROVED'
FROM generate_series(1, 10) AS n
ON CONFLICT (id) DO NOTHING;

INSERT INTO "Package" (id, "businessId", title, category, "originalPrice", price, quantity, available,
                       "pickupStart", "pickupEnd")
SELECT md5('sonlokma-loadtest-package-' || n)::uuid,
       md5('sonlokma-loadtest-business-' || ((n - 1) / 10 + 1))::uuid,
       'Benchmark Package ' || n, 'BAKERY', 2000, 1000, 20, 20, NOW(), NOW() + INTERVAL '1 day'
FROM generate_series(1, 100) AS n
ON CONFLICT (id) DO UPDATE
SET "pickupStart" = EXCLUDED."pickupStart", "pickupEnd" = EXCLUDED."pickupEnd";

COMMIT;
