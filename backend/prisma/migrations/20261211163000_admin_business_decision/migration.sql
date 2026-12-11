CREATE TABLE "AdminBusinessDecision" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "actorId" UUID NOT NULL,
  "businessId" UUID NOT NULL,
  "previousStatus" "BusinessStatus" NOT NULL,
  "nextStatus" "BusinessStatus" NOT NULL,
  "createdAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "AdminBusinessDecision_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "AdminBusinessDecision_transition_check"
    CHECK ("previousStatus" = 'PENDING' AND "nextStatus" IN ('APPROVED', 'REJECTED')),
  CONSTRAINT "AdminBusinessDecision_actorId_fkey"
    FOREIGN KEY ("actorId") REFERENCES "User"("id") ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT "AdminBusinessDecision_businessId_fkey"
    FOREIGN KEY ("businessId") REFERENCES "Business"("id") ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE UNIQUE INDEX "AdminBusinessDecision_businessId_key" ON "AdminBusinessDecision"("businessId");

REVOKE ALL ON TABLE "AdminBusinessDecision" FROM PUBLIC;
ALTER TABLE "AdminBusinessDecision" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "AdminBusinessDecision" FORCE ROW LEVEL SECURITY;
CREATE POLICY "admin_decision_append" ON "AdminBusinessDecision" FOR INSERT WITH CHECK (true);
