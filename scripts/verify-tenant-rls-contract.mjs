import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const read = (path) => readFileSync(new URL(path, import.meta.url), "utf8");
const db = read("../src/lib/db.ts");
const auth = read("../src/app/actions/auth.ts");
const interest = read("../src/app/actions/forms.ts");
const share = read("../src/app/api/files/share/[token]/route.ts");
const probe = read("../src/app/api/studio/diagnostics/database/route.ts");
const migration = read("../db/migrations/0044_tenant_row_level_security.sql");
const hardening = read("../db/migrations/0049_v9_default_privilege_hardening.sql");
const runner = read("../scripts/run-tenant-rls-postgres16.sh");

assert.match(db, /target\.transaction\(\[contextQuery, query\]\)/, "Every tagged query must share a transaction with its request context.");
assert.match(db, /process\.env\.V9_DATABASE_URL\?\.trim\(\)/, "The V9 runtime helper must read only the explicitly configured V9_DATABASE_URL.");
assert.match(db, /if \(!connectionString\) \{\s*throw new Error\("V9_DATABASE_URL is not configured\."\)/, "The V9 runtime helper must fail closed when its environment-specific database URL is missing.");
assert.doesNotMatch(db, /process\.env\.(?:DATABASE_URL|PREVIEW_DATABASE_URL)\b/, "The V9 runtime helper must not fall back to generic or alternate database URLs.");
assert.match(db, /set_config\('v9\.session_token_hash',[\s\S]*?, true\)/, "Session context must use transaction-local set_config.");
assert.match(db, /createHash\("sha256"\)/, "The session token must be hashed in the server runtime.");
assert.match(db, /jar\.get\(SESSION_COOKIE\)/, "The request context must read the existing opaque session cookie.");
assert.doesNotMatch(db, /\b(?:SET|RESET)\s+(?:ROLE|SESSION|search_path)\b/i, "Session-level SET/RESET is not permitted.");
assert.match(db, /getV9AuthenticatedLoginSql/, "Login writes must use the post-password-verification context.");
assert.match(auth, /getV9LoginSql\(loginContext\)/, "Credential lookup must use the isolated login scope.");
assert.match(auth, /getV9AuthenticatedLoginSql\(\{ \.\.\.loginContext, userId: account\.id \}\)/, "Session creation must be bound to the password-verified account.");
assert.match(interest, /getV9PublicInterestSql\(\{ name: rateName, phone: ratePhone \}\)/, "Public membership-interest writes must use their narrow context.");
assert.match(share, /getV9PublicShareSql\(sha256Hex\(token\)\)/, "Public file delivery must be bound to a single hashed share token.");
assert.match(probe, /VERCEL_ENV !== "preview"/, "Runtime database diagnostics must be Preview-only.");
assert.match(probe, /bypasses_rls|rolbypassrls/, "Runtime probe must report RLS bypass capability.");
assert.match(probe, /owns_tenant_tables/, "Runtime probe must report table ownership.");
assert.match(probe, /getV9LoginSql/, "Preview diagnostics must run two concurrent, isolated Neon HTTP transaction contexts.");
const probeBStart = probe.indexOf("probeB`");
const probeBEnd = probe.indexOf("`,", probeBStart);
assert.ok(probeBStart >= 0 && probeBEnd > probeBStart, "The second concurrent context probe must be present.");
assert.match(probe.slice(probeBStart, probeBEnd), /session_user::text AS session_user/, "Both concurrent context probes must compare the same runtime session identity.");
assert.match(probe, /requestSessionContextPresent/, "Diagnostics must label the authenticated request context distinctly from session-level leakage.");
assert.match(probe, /transactionContextIsolation/, "Preview diagnostics must return only the boolean result of context isolation.");
assert.match(probe, /neon_branch_id === "br-snowy-forest-b46i5pqx"/, "Tenant UAT safety must be bound to the expected sanitized Neon QA branch.");

const expectedTables = [
  "agriculture_cycles","agriculture_harvests","agriculture_plots","agriculture_visits",
  "audit_events","bootstrap_state","business_agreements","business_customers",
  "business_inventory_movements","business_milestones","business_opportunities",
  "business_order_items","business_order_payments","business_orders","business_partners",
  "business_product_stock","business_products","business_warehouses","field_activities",
  "field_applications","field_program_indicators","field_programs","field_tasks",
  "field_team_assignments","field_workplans","file_assets","file_share_links",
  "finance_accounts","finance_budget_lines","finance_budgets","finance_cash_accounts",
  "finance_contribution_allocations","finance_journal_lines","finance_journals",
  "finance_periods","login_rate_limits","member_community_replies",
  "member_community_reports","member_community_topics","membership_interests",
  "memberships","organization_units","organizations","outbox_events","people",
  "person_interests","role_assignments","schema_migrations","secretariat_document_files",
  "secretariat_document_generations","secretariat_documents","secretariat_letters",
  "secretariat_meeting_attendance","secretariat_meeting_decisions","secretariat_meetings",
  "secretariat_minutes","sessions","system_settings","training_assessments",
  "training_certificates","training_enrollments","training_sessions","user_accounts",
];
const tableList = migration.match(/FOREACH v_table IN ARRAY ARRAY\[([\s\S]*?)\] LOOP/);
assert.ok(tableList, "Migration must declare an explicit complete table inventory.");
const declaredTables = [...tableList[1].matchAll(/'([a-z_]+)'/g)].map((match) => match[1]).sort();
assert.deepEqual(declaredTables, [...expectedTables].sort(), "RLS inventory must contain exactly the audited 63 V9 tables.");
assert.match(migration, /ENABLE ROW LEVEL SECURITY/i, "RLS must be enabled.");
assert.match(migration, /FORCE ROW LEVEL SECURITY/i, "FORCE RLS must be explicitly evaluated and applied.");
assert.match(migration, /CREATE POLICY/i, "RLS policy definitions must be included.");
assert.match(migration, /External viewers have no database access to operational tenant tables/, "External viewer roles must remain deny-by-default until scoped grants exist.");
assert.match(migration, /actor\.role_key IN \('field_coordinator', 'field_staff'\)/, "Field coordinator/staff roles must be unit-scoped even when legacy scope_kind is organization.");
assert.match(migration, /IF actor\.scope_unit_id IS NULL THEN[\s\S]*?RETURN false;/, "Field roles without a valid assigned unit must fail closed.");

assert.match(migration, /government_viewer', 'ngo_viewer', 'partner_viewer/, "Government, NGO and partner viewer roles must be denied operational tenant policies.");
assert.match(migration, /CREATE OR REPLACE FUNCTION v9\.get_public_organization_id\(\)/, "Public settings and public intake must resolve the tenant through an allowlisted organization ID helper.");
assert.match(migration, /CREATE OR REPLACE FUNCTION v9\.get_public_organization\(\)/, "Public organization identity must be returned through a fixed projection.");
assert.match(migration, /id = \(SELECT actor\.organization_id/, "Organization base-table SELECT must be limited to an authenticated current actor or verified login context.");
assert.doesNotMatch(migration, /OR \(slug = 'srikandi-buana' AND status = 'active'\)/, "Anonymous access to the organizations base table must remain denied.");
assert.match(migration, /organization_id = v9\.get_public_organization_id\(\)/, "Public settings, membership intake and public events must resolve the organization through the security-definer helper.");

assert.match(migration, /CREATE OR REPLACE FUNCTION v9\.get_public_fields\(\)/, "Public field registry must be exposed via an allowlisted projection.");
assert.match(migration, /CREATE OR REPLACE FUNCTION v9\.get_public_products\(/, "Public product data must be projected through a fixed column allow-list.");
assert.match(migration, /CREATE OR REPLACE FUNCTION v9\.get_public_activities\(/, "Public activity data must be limited to explicitly open events.");
assert.match(migration, /CREATE OR REPLACE FUNCTION v9\.get_public_training_sessions\(/, "Public training data must expose aggregate counts only.");
assert.match(migration, /CREATE OR REPLACE FUNCTION v9\.get_public_documents\(/, "Public documents must be listed through a fixed projection.");
assert.match(migration, /CREATE OR REPLACE FUNCTION v9\.get_public_document_file\(/, "Public document download must use a fixed projection.");
assert.match(migration, /get_public_training_sessions\(boolean,integer\)/, "Public training projection execute privilege must be explicitly granted.");

assert.match(migration, /SECURITY DEFINER[\s\S]*SET search_path = pg_catalog, v9/i, "Policy helpers must pin search_path.");
assert.match(migration, /current_setting\('v9\.share_token_hash', true\)/, "Public share access must be token-scoped to the transaction-local hashed token.");
assert.match(migration, /_public_banner_asset/i, "Public banner access must be narrowly scoped.");
assert.match(migration, /_public_interest_context/i, "Public membership submissions must have a dedicated policy context.");
assert.match(migration, /login_page_content', 'public_policies/, "Public login copy and public policy documents must remain readable when explicitly public.");
assert.match(migration, /audit_events_insert_scope/, "Tenant-scoped audit inserts must remain available.");
assert.match(migration, /audit_events_read_scope/, "Audit reads must be restricted to authorized organization leadership.");
assert.match(migration, /file_share_links_public_token_read/, "Anonymous download counter updates need a matching token-scoped SELECT policy.");
assert.match(migration, /member_community_topics_published_read/, "Active members must retain read access to published community topics.");
assert.match(migration, /member_community_replies_published_read/, "Active members must retain read access to published community replies.");
assert.match(migration, /get_member_community_author_name/, "Community author display must use a minimal safe name projection, not broad people/account row access.");
assert.doesNotMatch(migration, /CREATE POLICY (memberships_community_author_read|people_community_author_read)/, "Community display must not expose membership or people rows to other members.");
assert.doesNotMatch(migration, /CREATE OR REPLACE FUNCTION v9\._account_row_visible|v9\._account_row_visible\(id\)/, "Organization admins must not read other users' password_hash rows.");
assert.match(migration, /DROP FUNCTION IF EXISTS v9\._account_row_visible\(uuid\)/, "Legacy account-row SECURITY DEFINER helper must be removed.");
assert.match(migration, /DROP FUNCTION IF EXISTS v9\._community_membership_visible\(uuid\)/, "Legacy membership-row SECURITY DEFINER helper must be removed.");
assert.match(migration, /DROP FUNCTION IF EXISTS v9\._community_person_visible\(uuid\)/, "Legacy person-row SECURITY DEFINER helper must be removed.");
assert.match(migration, /ON CONFLICT \(name\) DO UPDATE[\s\S]*SET checksum = EXCLUDED\.checksum/, "Reapplication must update the migration ledger checksum.");
assert.match(migration, /DROP FUNCTION IF EXISTS v9\._account_row_visible\(uuid\)/, "The migration must remove the legacy account visibility helper.");
assert.match(migration, /DROP FUNCTION IF EXISTS v9\._community_membership_visible\(uuid\)/, "The migration must remove the legacy community membership helper.");
assert.match(migration, /DROP FUNCTION IF EXISTS v9\._community_person_visible\(uuid\)/, "The migration must remove the legacy community person helper.");


assert.match(migration, /row_value\.source_field_key/, "Field-scoped secretariat document child access must retain the source field key.");
assert.match(migration, /_tenant_row_visible\(organization_id, source_field_key, NULL, created_by/, "Field-scoped secretariat document reads and writes must remain visible to their field.");


assert.match(hardening, /ALTER DEFAULT PRIVILEGES IN SCHEMA v9\\s+REVOKE ALL ON TABLES FROM v9_app/i, "Future V9 tables must not inherit automatic runtime CRUD grants.");
assert.match(hardening, /ALTER DEFAULT PRIVILEGES IN SCHEMA v9\\s+REVOKE ALL ON SEQUENCES FROM v9_app/i, "Future V9 sequences must require explicit runtime grants.");
assert.match(hardening, /ALTER DEFAULT PRIVILEGES\\s+REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC/i, "Future routines created by the migration role must not inherit PUBLIC EXECUTE.");
assert.match(hardening, /REVOKE ALL ON TABLE v9\\.bootstrap_state, v9\\.schema_migrations FROM v9_app/i, "Default-deny infrastructure tables must have no direct runtime grants.");
assert.match(runner, /0049_v9_default_privilege_hardening\\.sql[\\s\\S]*?0049_v9_default_privilege_hardening\\.sql/, "The PostgreSQL 16 runner must apply the ACL hardening twice after the legacy blanket grant to prove idempotency.");

console.log("PASS tenant RLS contract: 63-table inventory, transaction-bound context, login/public scopes, preview-only probe.");
