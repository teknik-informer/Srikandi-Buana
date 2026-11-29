# QA Runbook — migration 0049 V9 default privilege hardening

Status: **Applied to QA only; awaiting independent review and authenticated application UAT.**

## 1. Scope and target

- Neon project: `holy-night-99324539`
- Branch: `br-snowy-forest-b46i5pqx` — `phase1-integration-rehearsal-20261116`
- Database: `neondb` (PostgreSQL 18.7)
- Migration role: `neondb_owner`
- Runtime role: `v9_app`
- Migration: `db/migrations/0049_v9_default_privilege_hardening.sql`
- Ledger checksum: `sha256:v9-default-privilege-hardening-20261129`

This runbook is QA-specific. It is not approval to apply the migration to Production, merge PR #92, change Vercel Production environment variables, or promote an application deployment.

## 2. Purpose

The prior QA state relied on policy-based deny for two infrastructure tables but still had direct CRUD privileges on them. It also inherited automatic runtime grants for future V9 tables and sequences, plus PostgreSQL's default PUBLIC EXECUTE for new functions created by the migration owner. Migration 0049 adds independent least-privilege controls so new objects do not silently become accessible to the runtime principal.

## 3. Preflight requirements

Before any reapplication, verify all of the following from the same database session:

1. Exact project, branch ID, branch name, database and environment are QA values shown above.
2. Branch is Ready, non-default and not the Production/root branch.
3. `current_user=session_user=neondb_owner` and database is `neondb`.
4. Runtime principal `v9_app` exists and remains a non-superuser, non-BYPASSRLS role without CREATEROLE/CREATEDB and is not a member of `neondb_owner`.
5. Baseline inventory is still 63 V9 tables, 63 RLS enabled, 63 FORCE RLS, 78 policies across 61 tables.
6. Inspect current ACL/default ACL and ledger state; stop on an unexpected owner or object count.

Do not fetch, print, place in comments or log any database password, connection URL or Vercel environment secret.

## 4. Migration behavior

The migration is an ordered set of SQL statements executed inside one database transaction:

1. `ALTER DEFAULT PRIVILEGES IN SCHEMA v9 REVOKE ALL ON TABLES FROM v9_app`.
2. `ALTER DEFAULT PRIVILEGES IN SCHEMA v9 REVOKE ALL ON SEQUENCES FROM v9_app`.
3. `ALTER DEFAULT PRIVILEGES REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC` for future routines created by this migration owner. The global function-default change is database-wide for future routines created by `neondb_owner`, because PostgreSQL global PUBLIC default revocations cannot be limited per schema. Existing functions are unchanged. Existing explicit per-schema grants such as the public schema's `authenticated` defaults are not modified.
4. Revoke all direct privileges from `v9_app` on `v9.bootstrap_state` and `v9.schema_migrations`.
5. Run assertions proving no direct rights or future default grants remain.
6. Insert/update the exact migration ledger entry.

No tenant/business records are inserted, updated or deleted by this migration. Existing table-level grants elsewhere in V9 are not revoked; RLS continues to constrain data rows.

## 5. Postflight assertions

Verify as the owner and, where noted, with an actual runtime connection:

- 63 tables; all have RLS and FORCE RLS.
- 78 policies on 61 tables, with only `bootstrap_state` and `schema_migrations` having no policy.
- `v9_app` has none of SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, or TRIGGER on either system table.
- A `SELECT` on each system table as `v9_app` fails with SQLSTATE 42501.
- There are no `neondb_owner` schema-`v9` default ACL entries granting runtime table or sequence rights.
- The global function default ACL for `neondb_owner` has no PUBLIC EXECUTE entry.
- `v9_app` remains non-superuser/non-BYPASSRLS/non-CREATEROLE/non-CREATEDB and is not a member of `neondb_owner`.
- Operational grants required by the app remain present: organizations/memberships SELECT, reviewed finance journal INSERT/UPDATE and USAGE on all 21 V9 sequences.
- `v9.schema_migrations` contains the exact name/checksum pair.

Do not consider a passing catalog assertion a substitute for route/action testing or RLS row visibility tests.

## 6. Recovery and rollback

The applied migration was committed atomically; there is no partially applied state. It did not alter operational data. No snapshot was created for this non-root QA branch because the project branch-limit restriction was present at the time. Do not claim that a restore point exists.

Rollback is **not an automatic operation**. Reverting it would restore direct access to bootstrap/schema ledger and recreate automatic grants to future runtime objects, undoing the security improvement. If a functional issue is attributed to the change, first identify the exact affected new table, sequence or function, then make a narrowly scoped explicit GRANT after security review. Do not restore blanket default privileges just to make a failing deployment pass. Any true rollback requires an independent change review and a separately approved QA change with precise target and postflight evidence.

## 7. Release boundary

- PR #92 remains Draft / open / unmerged.
- Do not merge, promote or deploy this change to Production.
- Production RLS, production roles/grants, production migrations and production Vercel environment are unchanged.
- Issue #90 remains open until full query/action inventory, applicable read/write/download/share/export/side-effect negative tests, authenticated UAT by legitimate personas, independent security review, and deployment/recovery controls have auditable proof.

## 8. Recorded QA evidence — 29 November 2026

- Exact code/test head tested: `a8fc6f40a5c09e69c094efbed17bcde79306588b`.
- GitHub Actions run #1230 (`46228929823`): all jobs success, including PostgreSQL 16 tenant integration, TypeScript and Next.js production build.
- Migration 0049 executed atomically on the QA target in section 1.
- Postflight: 63/63 RLS + FORCE RLS; 78 policies/61 policy tables; both system tables show no direct runtime privilege; runtime SELECT attempts against both tables denied with SQLSTATE 42501; schema-V9 default table/sequence grants absent; PUBLIC default function EXECUTE absent; 21/21 sequence USAGE and reviewed operational grants remain.
- Runtime identity checked directly: `current_user=session_user=v9_app`; superuser, BYPASSRLS, CREATEROLE, CREATEDB and membership in owner role all false.
