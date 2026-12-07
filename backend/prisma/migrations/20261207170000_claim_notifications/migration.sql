CREATE TABLE "PushDevice" (
    "id" UUID NOT NULL,
    "token" TEXT NOT NULL,
    "userId" UUID NOT NULL,
    CONSTRAINT "PushDevice_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "PushDevice_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE UNIQUE INDEX "PushDevice_token_key" ON "PushDevice"("token");
CREATE INDEX "PushDevice_userId_idx" ON "PushDevice"("userId");

CREATE TABLE "ClaimNotification" (
    "id" UUID NOT NULL,
    "claimOrderId" UUID NOT NULL,
    "deviceId" UUID NOT NULL,
    "recipientId" UUID NOT NULL,
    "availableAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "attempts" INTEGER NOT NULL DEFAULT 0,
    "leaseId" UUID,
    CONSTRAINT "ClaimNotification_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "ClaimNotification_claimOrderId_fkey" FOREIGN KEY ("claimOrderId") REFERENCES "Order"("id") ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT "ClaimNotification_deviceId_fkey" FOREIGN KEY ("deviceId") REFERENCES "PushDevice"("id") ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE UNIQUE INDEX "ClaimNotification_claimOrderId_deviceId_key" ON "ClaimNotification"("claimOrderId", "deviceId");
CREATE INDEX "ClaimNotification_availableAt_id_idx" ON "ClaimNotification"("availableAt", "id");
CREATE INDEX "ClaimNotification_deviceId_idx" ON "ClaimNotification"("deviceId");
