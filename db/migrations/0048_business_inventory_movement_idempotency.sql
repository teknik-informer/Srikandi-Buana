-- Request-level idempotency for manual stock movements.
-- Legacy ledger rows remain immutable and are not rewritten. New rows receive
-- a generated key by default; application forms provide their own stable key
-- so retries of the same submitted operation resolve to the same movement.
ALTER TABLE v9.business_inventory_movements
  ADD COLUMN IF NOT EXISTS idempotency_key uuid;

ALTER TABLE v9.business_inventory_movements
  ALTER COLUMN idempotency_key SET DEFAULT gen_random_uuid();

DO $idempotency_check$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'v9.business_inventory_movements'::regclass
      AND conname = 'business_inventory_movements_idempotency_key_not_null'
  ) THEN
    ALTER TABLE v9.business_inventory_movements
      ADD CONSTRAINT business_inventory_movements_idempotency_key_not_null
      CHECK (idempotency_key IS NOT NULL) NOT VALID;
  END IF;
END
$idempotency_check$;

CREATE UNIQUE INDEX IF NOT EXISTS business_inventory_movements_org_idempotency_key_uq
  ON v9.business_inventory_movements (organization_id, idempotency_key)
  WHERE idempotency_key IS NOT NULL;

INSERT INTO v9.schema_migrations (name, checksum)
VALUES (
  '0048_business_inventory_movement_idempotency.sql',
  'sha256:v9-business-inventory-movement-idempotency-20261129'
)
ON CONFLICT (name) DO NOTHING;
