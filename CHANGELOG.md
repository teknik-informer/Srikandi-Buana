# Changelog

All notable changes for Srikandi Buana V9.2 are recorded here.

## 2026-11-30 — Preview rehabilitation audit

### Documentation
- Recorded the current Preview UAT gate for administrator onboarding.
- Documented the exact Neon migration-ledger identity conflict against the same-numbered Git branch migration files.
- Added an explicit no-promotion/no-replay warning until an authorized database operator reconciles migration identities and checksums.
- Recorded the known Preview SMTP/origin configuration and clarified that configuration presence is not proof of delivery.

### Verified state
- Existing QA administrator remains active with an active organization-admin assignment and legacy authentication eligibility; its password and login were not tested or changed.
- Requested Gmail administrator account is not registered in the inspected Preview database.
- Preview database does not contain the member portal invitation table.
- No migration was applied, no DDL privilege was escalated, no privileged account was provisioned, and Production was not modified.

### Release gate
**BLOCKED — not UAT complete.** Resolve migration identity drift with a separately authorized Preview-only migration connection, implement audited administrator provisioning, test SMTP acceptance and activation, then complete login/authorization UAT before considering promotion.
