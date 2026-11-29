import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { dirname, resolve } from "node:path";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const read = (path) => readFileSync(resolve(root, path), "utf8");

const action = read("src/app/actions/business-catalog.ts");
const page = read("src/components/field-business-catalog-section.tsx");
const migration = read("db/migrations/0048_business_inventory_movement_idempotency.sql");
const integration = read("tests/postgres16/business-order-lifecycle-integration.sql");

const start = action.indexOf("export async function recordBusinessInventoryMovement");
assert.ok(start >= 0, "The active manual stock movement Server Action must exist.");
const actionBody = action.slice(start);
const actionTry = actionBody.indexOf("  try {");
const sqlCreation = actionBody.indexOf("const sql = getV9Sql()");
assert.ok(actionTry >= 0 && sqlCreation > actionTry, "Database configuration errors must stay inside the action failure boundary.");

assert.ok(
  actionBody.includes('formData.get("idempotency_key")') &&
  actionBody.includes("!validUuid(idempotencyKey)"),
  "Manual stock movement must require a server-validated UUID request key.",
);
assert.ok(
  actionBody.includes("source_reference, note, recorded_by, idempotency_key") &&
  actionBody.includes("${idempotencyKey}::uuid"),
  "The immutable movement ledger row must persist the form's idempotency key.",
);
assert.ok(
  actionBody.includes("business_inventory_movements_org_idempotency_key_uq") &&
  actionBody.includes("AND idempotency_key = ${idempotencyKey}::uuid") &&
  actionBody.includes("AND recorded_by = ${identity.userId}") &&
  actionBody.includes("const sameRequest =") &&
  actionBody.includes("const recoverySql = getV9Sql()"),
  "Duplicate retries must be recovered only after verifying the original business payload.",
);
assert.ok(
  actionBody.includes("prior.product_id === productId") &&
  actionBody.includes("prior.warehouse_id === warehouseId") &&
  actionBody.includes("prior.movement_type === movementType") &&
  actionBody.includes("Number(prior.quantity) === quantity"),
  "A reused request key with changed product, warehouse, movement type or quantity must not be treated as success.",
);

assert.ok(
  page.includes('import { randomUUID } from "node:crypto";') &&
  page.includes('name="idempotency_key"') &&
  page.includes("value={stockMovementIdempotencyKey}") &&
  page.includes("const stockMovementIdempotencyKey = randomUUID()"),
  "The server-rendered movement form must submit one stable key for the life of that form.",
);

assert.ok(
  migration.includes("ADD COLUMN IF NOT EXISTS idempotency_key uuid") &&
  migration.includes("SET DEFAULT gen_random_uuid()") &&
  migration.includes("CREATE UNIQUE INDEX IF NOT EXISTS business_inventory_movements_org_idempotency_key_uq") &&
  migration.includes("ON v9.business_inventory_movements (organization_id, idempotency_key)"),
  "The database must enforce request uniqueness per organization while retaining legacy immutable rows.",
);

assert.ok(
  integration.includes("$manual_stock_movement_idempotency$") &&
  integration.includes("unique_violation_seen") &&
  integration.includes("balance_after_retry <> balance_after_first") &&
  integration.includes("movement_count <> 1"),
  "PostgreSQL integration must prove duplicate retries do not change stock or create another ledger row.",
);

process.stdout.write("Manual business stock movement idempotency contract: PASS\\n");
