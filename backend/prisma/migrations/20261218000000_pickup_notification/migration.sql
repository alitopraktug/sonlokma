CREATE TABLE "PickupNotification" (
    "id" UUID NOT NULL,
    "orderId" UUID NOT NULL,
    "deviceId" UUID NOT NULL,
    "recipientId" UUID NOT NULL,
    "createdAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "availableAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "attempts" INTEGER NOT NULL DEFAULT 0,
    "leaseId" UUID,

    CONSTRAINT "PickupNotification_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX "PickupNotification_orderId_deviceId_key" ON "PickupNotification"("orderId", "deviceId");
CREATE INDEX "PickupNotification_availableAt_id_idx" ON "PickupNotification"("availableAt", "id");
CREATE INDEX "PickupNotification_deviceId_idx" ON "PickupNotification"("deviceId");

ALTER TABLE "PickupNotification" ADD CONSTRAINT "PickupNotification_orderId_fkey"
    FOREIGN KEY ("orderId") REFERENCES "Order"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "PickupNotification" ADD CONSTRAINT "PickupNotification_deviceId_fkey"
    FOREIGN KEY ("deviceId") REFERENCES "PushDevice"("id") ON DELETE CASCADE ON UPDATE CASCADE;
