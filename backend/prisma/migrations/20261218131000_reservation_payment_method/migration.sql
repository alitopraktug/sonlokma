-- Legacy purchases and claims retain a null method; new purchases record the selection.
CREATE TYPE "PaymentMethod" AS ENUM ('CARD', 'BANK_TRANSFER');
ALTER TABLE "Order" ADD COLUMN "paymentMethod" "PaymentMethod";
