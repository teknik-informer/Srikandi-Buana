# Administrator Onboarding — Preview UAT Gate

**Project:** Srikandi Buana V9.2  
**Target branch:** `arena/63969216-srikandi-buana`  
**Target account:** `kwt.srikandibuana@gmail.com`  
**Status:** BLOCKED — implementation and end-to-end UAT are not yet verified  
**Production:** out of scope; do not modify.

## Verified constraints and current findings

- Preserve `qa-admin@srikandibuana.test`; do not delete, demote, or overwrite it before the replacement administrator passes UAT.
- The target Gmail address is a new registration identity, not a recovery address for the QA account.
- SMTP environment keys reported for Preview: `GMAIL_USER` and `GMAIL_APP_PASSWORD`. Presence of keys is not proof of successful delivery.
- The Preview app database role is not a migration role. Never bypass RLS or grant DDL privileges to the runtime role.
- The existing bootstrap script is for an empty database and must not be used to add a second administrator.
- Existing migration history through `0049_v9_default_privilege_hardening.sql` was reported. Do not replay unrelated migrations or infer that they implement member onboarding.
- No production database, production environment variables, production domain, or production deployment may be changed as part of this work.

## Required implementation

1. Add an administrator invitation workflow restricted to an already-authorized organization administrator or a separately approved provisioning operator.
2. Generate a cryptographically random, single-use activation token. Store only its hash, bind it to the exact email and organization, and enforce a short expiry (maximum 48 hours).
3. Send the activation link using the existing SMTP transport. Derive the URL from a trusted Preview origin; do not trust request Host headers.
4. Make activation atomic: validate token hash, expiry, unused state, email binding, and organization; create/activate the account and consume the token in one transaction.
5. Assign `organization_admin` only through an explicit, audited provisioning action. Do not grant it from public self-registration or ordinary member activation.
6. Add rate limits, generic responses against account enumeration, CSRF/origin protections where applicable, and structured audit events. Never log passwords, raw tokens, SMTP secrets, or full activation URLs.
7. Keep the existing QA account unchanged until replacement UAT passes.

## Migration and deployment controls

- Use a dedicated Neon UAT migration credential via a Sensitive Vercel Preview variable scoped only to `arena/63969216-srikandi-buana`, if migrations are required.
- Do not use the application runtime database URL as a migration credential.
- Review migration SQL, table ownership, RLS policies, grants, rollback strategy, and backup/restore readiness before applying.
- Deploy only the Preview branch. Verify the deployment commit and environment scope after deployment.

## Mandatory UAT evidence

- SMTP test delivered to an authorized test inbox; record provider message ID and timestamp, never secret values.
- Valid activation succeeds exactly once.
- Expired, malformed, reused, and wrong-email tokens fail safely.
- Public registration cannot self-assign privileged roles.
- Target account has the expected organization membership and `organization_admin` assignment.
- Login succeeds; session cookie is secure, HttpOnly, SameSite-appropriate; logout/revocation works.
- Dashboard loads and each privileged route/API enforces authorization server-side.
- Existing QA account still works and retains its prior assignments.
- No production resources were modified.
- Build, lint, typecheck, migration checks, and security tests pass.

## Completion rule

Do not mark this work complete until code changes are committed to the target Preview branch, a new Preview deployment is READY, and the evidence above is recorded in this document and the release changelog. A page returning HTTP 200 is not proof of successful authentication.
