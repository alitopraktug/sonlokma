-- Sipariş anındaki normal (indirimsiz) birim fiyat. Eski siparişlerde bilinmediği için boş kalır;
-- tasarruf hesabı yalnız bu alanı dolu siparişleri sayar.
ALTER TABLE "Order" ADD COLUMN "originalUnitPrice" INTEGER;
ALTER TABLE "Order" ADD CONSTRAINT "Order_originalUnitPrice_check"
  CHECK ("originalUnitPrice" IS NULL OR "originalUnitPrice" >= 0);
