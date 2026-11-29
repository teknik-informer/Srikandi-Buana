-- Harden future V9 database objects to be deny-by-default.
-- Applied after the broad legacy compatibility grants and tenant RLS migration.
-- Existing operational tables retain their explicit runtime grants and RLS policies.
-- New tables, sequences and functions require deliberate grants in their migration.
--
-- PostgreSQL global default EXECUTE for PUBLIC cannot be revoked per-schema;
-- this command intentionally hardens future routines created by this migration role.

ALTER DEFAULT PRIVILEGES IN SCHEMA v9
  REVOKE ALL ON TABLES FROM v9_app;

ALTER DEFAULT PRIVILEGES IN SCHEMA v9
  REVOKE ALL ON SEQUENCES FROM v9_app;

ALTER DEFAULT PRIVILEGES
  REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;

-- These two infrastructure tables have no runtime RLS policy by design.
-- Remove direct privileges as an independent deny layer, not merely an
-- assumption that FORCE RLS will always be configured correctly.
REVOKE ALL ON TABLE v9.bootstrap_state, v9.schema_migrations FROM v9_app;

DO $least_privilege_postflight$
DECLARE
  runtime_role_oid oid;
  migration_role_oid oid;
BEGIN
  SELECT oid INTO runtime_role_oid FROM pg_roles WHERE rolname = 'v9_app';
  IF runtime_role_oid IS NULL THEN
    RAISE EXCEPTION 'Expected runtime role v9_app is missing.';
  END IF;

  SELECT oid INTO migration_role_oid FROM pg_roles WHERE rolname = current_user;
  IF migration_role_oid IS NULL THEN
    RAISE EXCEPTION 'Could not resolve the migration role.';
  END IF;

  IF has_table_privilege('v9_app', 'v9.bootstrap_state', 'SELECT')
     OR has_table_privilege('v9_app', 'v9.bootstrap_state', 'INSERT')
     OR has_table_privilege('v9_app', 'v9.bootstrap_state', 'UPDATE')
     OR has_table_privilege('v9_app', 'v9.bootstrap_state', 'DELETE')
     OR has_table_privilege('v9_app', 'v9.bootstrap_state', 'TRUNCATE')
     OR has_table_privilege('v9_app', 'v9.bootstrap_state', 'REFERENCES')
     OR has_table_privilege('v9_app', 'v9.bootstrap_state', 'TRIGGER')
     OR has_table_privilege('v9_app', 'v9.schema_migrations', 'SELECT')
     OR has_table_privilege('v9_app', 'v9.schema_migrations', 'INSERT')
     OR has_table_privilege('v9_app', 'v9.schema_migrations', 'UPDATE')
     OR has_table_privilege('v9_app', 'v9.schema_migrations', 'DELETE')
     OR has_table_privilege('v9_app', 'v9.schema_migrations', 'TRUNCATE')
     OR has_table_privilege('v9_app', 'v9.schema_migrations', 'REFERENCES')
     OR has_table_privilege('v9_app', 'v9.schema_migrations', 'TRIGGER') THEN
    RAISE EXCEPTION 'Runtime role still has direct privileges on default-deny system tables.';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_default_acl AS defaults
    INNER JOIN pg_namespace AS schema_namespace
      ON schema_namespace.oid = defaults.defaclnamespace
    CROSS JOIN LATERAL aclexplode(defaults.defaclacl) AS acl
    WHERE defaults.defaclrole = migration_role_oid
      AND schema_namespace.nspname = 'v9'
      AND defaults.defaclobjtype = 'r'
      AND acl.grantee = runtime_role_oid
  ) OR EXISTS (
    SELECT 1
    FROM pg_default_acl AS defaults
    INNER JOIN pg_namespace AS schema_namespace
      ON schema_namespace.oid = defaults.defaclnamespace
    CROSS JOIN LATERAL aclexplode(defaults.defaclacl) AS acl
    WHERE defaults.defaclrole = migration_role_oid
      AND schema_namespace.nspname = 'v9'
      AND defaults.defaclobjtype = 'S'
      AND acl.grantee = runtime_role_oid
  ) THEN
    RAISE EXCEPTION 'Future V9 tables or sequences would still receive automatic v9_app grants.';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_default_acl AS defaults
    CROSS JOIN LATERAL aclexplode(defaults.defaclacl) AS acl
    WHERE defaults.defaclrole = migration_role_oid
      AND defaults.defaclobjtype = 'f'
      AND acl.grantee = 0
      AND acl.privilege_type = 'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'Future routines created by the migration role would still be executable by PUBLIC.';
  END IF;
END
$least_privilege_postflight$;

INSERT INTO v9.schema_migrations (name, checksum)
VALUES (
  '0049_v9_default_privilege_hardening.sql',
  'sha256:v9-default-privilege-hardening-20261129'
)
ON CONFLICT (name) DO UPDATE
SET checksum = EXCLUDED.checksum;
