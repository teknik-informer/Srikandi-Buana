import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { dirname, resolve } from "node:path";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const read = (path) => readFileSync(resolve(root, path), "utf8");

const action = read("src/app/actions/finance.ts");
const composer = read("src/components/finance-journal-composer.tsx");
const section = read("src/components/finance-journal-section.tsx");
const schema = read("db/migrations/0017_native_finance_journal_core.sql");

const createStart = action.indexOf("export async function createFinanceJournalDraft");
const createEnd = action.indexOf("export async function submitFinanceJournal", createStart);
assert.ok(createStart >= 0 && createEnd > createStart, "The new journal draft action must exist.");
const create = action.slice(createStart, createEnd);

assert.ok(
  create.includes('formData.get("idempotency_key")') &&
  create.includes("!validUuid(idempotencyKey)") &&
  create.includes("idempotency_key, status, created_by") &&
  create.includes("${idempotencyKey}") &&
  !create.includes("randomUUID()"),
  "Journal creation must use the stable, validated key issued with the form, not generate a new key per request.",
);

assert.ok(
  create.includes("AND created_by = ${identity.userId}") &&
  create.includes("AND idempotency_key = ${idempotencyKey}") &&
  create.includes("finance-journal-idempotency-recovery") &&
  create.includes('redirect(financePath("journal-created", existing.id))'),
  "A retried request must return the existing draft for the same organization, user, and idempotency key.",
);

assert.ok(
  composer.includes("idempotencyKey?: string") &&
  composer.includes('name="idempotency_key"') &&
  composer.includes("value={idempotencyKey}") &&
  composer.includes("!editing && idempotencyKey"),
  "Only a new-journal form must submit the idempotency key; editing an existing draft must not create a new journal.",
);

assert.ok(
  section.includes('import { randomUUID } from "node:crypto";') &&
  section.includes("idempotencyKey={randomUUID()}"),
  "The server-rendered new-journal form must receive one opaque key for its lifetime.",
);

assert.ok(
  schema.includes("UNIQUE (organization_id, idempotency_key)"),
  "The database must enforce idempotency within each organization.",
);

process.stdout.write("Finance journal form idempotency contract: PASS\\n");
