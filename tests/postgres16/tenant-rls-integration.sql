\set ON_ERROR_STOP on

DO $version$
BEGIN
  IF current_setting('server_version_num')::integer / 10000 <> 16 THEN
    RAISE EXCEPTION 'This integration suite requires PostgreSQL 16.';
  END IF;
END
$version$;

DO $inventory$
DECLARE
  table_count integer;
  rls_count integer;
  force_count integer;
  owned_by_runtime integer;
  runtime_superuser boolean;
  runtime_bypass boolean;
  runtime_create_role boolean;
  runtime_create_db boolean;
  owner_member boolean;
  view_count integer;
  sequence_count integer;
  trigger_function_count integer;
  trigger_count integer;
  policy_table_count integer;
  no_policy_tables text[];
  migration_checksum text;
  runtime_role_oid oid;
  migration_role_oid oid;
BEGIN
  SELECT count(*),
         count(*) FILTER (WHERE c.relrowsecurity),
         count(*) FILTER (WHERE c.relforcerowsecurity)
    INTO table_count, rls_count, force_count
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'v9' AND c.relkind = 'r';

  IF table_count <> 63 OR rls_count <> 63 OR force_count <> 63 THEN
    RAISE EXCEPTION 'Expected RLS and FORCE RLS on all 63 tables; got tables %, rls %, force %.',
      table_count, rls_count, force_count;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'v9.field_applications'::regclass
      AND conname = 'field_applications_pkey'
      AND contype = 'p'
      AND pg_get_constraintdef(oid) = 'PRIMARY KEY (organization_id, field_key)'
  ) THEN
    RAISE EXCEPTION 'Field application identity must be unique by organization and field key.';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'v9.field_applications'::regclass
      AND conname = 'field_applications_route_key'
      AND contype = 'u'
      AND pg_get_constraintdef(oid) = 'UNIQUE (route)'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'v9.field_applications'::regclass
      AND conname = 'field_applications_organization_id_route_key'
      AND contype = 'u'
      AND pg_get_constraintdef(oid) = 'UNIQUE (organization_id, route)'
  ) THEN
    RAISE EXCEPTION 'Field application routes must be unique within an organization, not globally.';
  END IF;

  SELECT count(*) INTO owned_by_runtime
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'v9' AND c.relkind IN ('r','p')
    AND c.relowner = (SELECT oid FROM pg_roles WHERE rolname='v9_app');

  SELECT rolsuper, rolbypassrls, rolcreaterole, rolcreatedb
    INTO runtime_superuser, runtime_bypass, runtime_create_role, runtime_create_db
  FROM pg_roles WHERE rolname = 'v9_app';

  SELECT pg_has_role('v9_app', 'postgres', 'MEMBER') INTO owner_member;

  SELECT count(*) INTO view_count
  FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname='v9' AND c.relkind IN ('v','m');

  SELECT count(*) INTO sequence_count
  FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname='v9' AND c.relkind='S';

  SELECT count(DISTINCT t.tgfoid), count(*)
    INTO trigger_function_count, trigger_count
  FROM pg_trigger t
  INNER JOIN pg_class c ON c.oid=t.tgrelid
  INNER JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname='v9' AND NOT t.tgisinternal;

  SELECT count(DISTINCT p.tablename),
         array_agg(DISTINCT c.relname ORDER BY c.relname) FILTER (WHERE p.tablename IS NULL)
    INTO policy_table_count, no_policy_tables
  FROM pg_class c
  INNER JOIN pg_namespace n ON n.oid=c.relnamespace
  LEFT JOIN pg_policies p
    ON p.schemaname=n.nspname AND p.tablename=c.relname
  WHERE n.nspname='v9' AND c.relkind='r'
  GROUP BY n.nspname;

  IF policy_table_count <> 61
     OR no_policy_tables IS DISTINCT FROM ARRAY['bootstrap_state','schema_migrations']::text[] THEN
    RAISE EXCEPTION 'Expected policies on 61 tenant tables and only two documented default-deny exceptions; covered %, exceptions %.',
      policy_table_count, no_policy_tables;
  END IF;

  IF trigger_function_count <> 21 OR trigger_count <> 22 THEN
    RAISE EXCEPTION 'Unexpected domain trigger inventory: functions %, triggers %.',
      trigger_function_count, trigger_count;
  END IF;

  SELECT checksum INTO migration_checksum
  FROM v9.schema_migrations
  WHERE name = '0044_tenant_row_level_security.sql';

  IF migration_checksum IS DISTINCT FROM
     'sha256:tenant-row-level-security-v2-transaction-context-privacy-policy-20261128' THEN
    RAISE EXCEPTION 'The V9 RLS migration ledger checksum was not upgraded; found %.', migration_checksum;
  END IF;

  SELECT checksum INTO migration_checksum
  FROM v9.schema_migrations
  WHERE name = '0045_tenant_scope_field_application_identity.sql';

  IF migration_checksum IS DISTINCT FROM
     'sha256:v9-tenant-scoped-field-application-identity-route-20261128' THEN
    RAISE EXCEPTION 'Tenant-scoped field application identity migration checksum is missing or unexpected; found %.', migration_checksum;
  END IF;

  SELECT checksum INTO migration_checksum
  FROM v9.schema_migrations
  WHERE name = '0049_v9_default_privilege_hardening.sql';

  IF migration_checksum IS DISTINCT FROM
     'sha256:v9-default-privilege-hardening-20261129' THEN
    RAISE EXCEPTION 'V9 default privilege hardening migration checksum is missing or unexpected; found %.', migration_checksum;
  END IF;

  IF to_regprocedure('v9._account_row_visible(uuid)') IS NOT NULL
     OR to_regprocedure('v9._community_membership_visible(uuid)') IS NOT NULL
     OR to_regprocedure('v9._community_person_visible(uuid)') IS NOT NULL THEN
    RAISE EXCEPTION 'Legacy broad-row SECURITY DEFINER helpers must be removed.';
  END IF;

  IF owned_by_runtime <> 0 OR runtime_superuser OR runtime_bypass
     OR runtime_create_role OR runtime_create_db OR owner_member THEN
    RAISE EXCEPTION 'Runtime role has owner/privilege escalation capability.';
  END IF;

  SELECT oid INTO runtime_role_oid FROM pg_roles WHERE rolname = 'v9_app';
  SELECT oid INTO migration_role_oid FROM pg_roles WHERE rolname = current_user;

  IF has_table_privilege('v9_app', 'v9.bootstrap_state', 'SELECT')
     OR has_table_privilege('v9_app', 'v9.bootstrap_state', 'INSERT')
     OR has_table_privilege('v9_app', 'v9.bootstrap_state', 'UPDATE')
     OR has_table_privilege('v9_app', 'v9.bootstrap_state', 'DELETE')
     OR has_table_privilege('v9_app', 'v9.bootstrap_state', 'TRUNCATE')
     OR has_table_privilege('v9_app', 'v9.schema_migrations', 'SELECT')
     OR has_table_privilege('v9_app', 'v9.schema_migrations', 'INSERT')
     OR has_table_privilege('v9_app', 'v9.schema_migrations', 'UPDATE')
     OR has_table_privilege('v9_app', 'v9.schema_migrations', 'DELETE')
     OR has_table_privilege('v9_app', 'v9.schema_migrations', 'TRUNCATE') THEN
    RAISE EXCEPTION 'v9_app must have no direct privileges on default-deny system tables.';
  END IF;

  IF NOT has_table_privilege('v9_app', 'v9.organizations', 'SELECT')
     OR NOT has_table_privilege('v9_app', 'v9.memberships', 'SELECT')
     OR NOT has_table_privilege('v9_app', 'v9.finance_journals', 'INSERT')
     OR NOT has_table_privilege('v9_app', 'v9.finance_journals', 'UPDATE') THEN
    RAISE EXCEPTION 'The hardening migration must preserve reviewed operational runtime grants.';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_default_acl AS defaults
    LEFT JOIN pg_namespace AS schema_namespace
      ON schema_namespace.oid = defaults.defaclnamespace
    CROSS JOIN LATERAL aclexplode(defaults.defaclacl) AS acl
    WHERE defaults.defaclrole = migration_role_oid
      AND (
        (defaults.defaclobjtype = 'r'
          AND schema_namespace.nspname = 'v9'
          AND acl.grantee = runtime_role_oid)
        OR
        (defaults.defaclobjtype = 'S'
          AND schema_namespace.nspname = 'v9'
          AND acl.grantee = runtime_role_oid)
        OR
        (defaults.defaclobjtype = 'f'
          AND acl.grantee IN (0, runtime_role_oid))
      )
  ) THEN
    RAISE EXCEPTION 'Future V9 objects still have automatic runtime or PUBLIC grants.';
  END IF;

  IF view_count <> 0 OR sequence_count <> 21 THEN
    RAISE EXCEPTION 'Unexpected V9 object inventory: views %, sequences %.', view_count, sequence_count;
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_sequences AS sequence_info
    WHERE sequence_info.schemaname = 'v9'
      AND NOT has_sequence_privilege(
        'v9_app',
        format('%I.%I', sequence_info.schemaname, sequence_info.sequencename),
        'USAGE'
      )
  ) THEN
    RAISE EXCEPTION 'v9_app is missing USAGE on a reference sequence.';
  END IF;
END
$inventory$;

-- Disposable CI-only integration principal. No Treasurer, member or external
-- operational account is created, and no fixture is written to Neon/Production.
INSERT INTO v9.organizations (
  id, slug, legal_name, short_name, status
) VALUES
  (v9.get_public_organization_id(), 'srikandi-buana', 'Srikandi Buana CI Tenant', 'Srikandi CI', 'active'),
  ('20000000-0000-4000-8000-000000000002', 'qa-other-tenant', 'Other Tenant CI', 'Other CI', 'active')
ON CONFLICT (slug) DO NOTHING;

INSERT INTO v9.people (id, full_name, status)
VALUES ('30000000-0000-4000-8000-000000000003', 'CI-only Organization Administrator', 'active')
ON CONFLICT (id) DO NOTHING;

INSERT INTO v9.user_accounts (
  id, person_id, email, password_hash, status, email_verified_at, legacy_auth_eligible
) VALUES (
  '40000000-0000-4000-8000-000000000004',
  '30000000-0000-4000-8000-000000000003',
  'tenant-rls-ci@invalid.example',
  'ci-only-unused-credential',
  'active',
  now(),
  false
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO v9.role_assignments (
  id, organization_id, user_id, role_key, scope_kind, is_active, valid_from
) VALUES (
  '50000000-0000-4000-8000-000000000005',
  v9.get_public_organization_id(),
  '40000000-0000-4000-8000-000000000004',
  'organization_admin',
  'organization',
  true,
  now() - interval '1 hour'
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO v9.sessions (
  id, user_id, token_hash, expires_at
) VALUES (
  '60000000-0000-4000-8000-000000000006',
  '40000000-0000-4000-8000-000000000004',
  repeat('a', 64),
  now() + interval '8 hours'
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO v9.people (id, full_name, status)
VALUES ('30000000-0000-4000-8000-000000000007', 'CI-only Other Tenant Administrator', 'active')
ON CONFLICT (id) DO NOTHING;

INSERT INTO v9.user_accounts (
  id, person_id, email, password_hash, status, email_verified_at, legacy_auth_eligible
) VALUES (
  '40000000-0000-4000-8000-000000000008',
  '30000000-0000-4000-8000-000000000007',
  'tenant-rls-other-ci@invalid.example',
  'ci-only-unused-credential',
  'active',
  now(),
  false
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO v9.role_assignments (
  id, organization_id, user_id, role_key, scope_kind, is_active, valid_from
) VALUES (
  '50000000-0000-4000-8000-000000000009',
  '20000000-0000-4000-8000-000000000002',
  '40000000-0000-4000-8000-000000000008',
  'organization_admin',
  'organization',
  true,
  now() - interval '1 hour'
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO v9.sessions (id, user_id, token_hash, expires_at)
VALUES (
  '60000000-0000-4000-8000-00000000000a',
  '40000000-0000-4000-8000-000000000008',
  repeat('b', 64),
  now() + interval '8 hours'
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO v9.system_settings (
  organization_id, setting_key, setting_value, visibility, updated_by
) VALUES
  (v9.get_public_organization_id(), 'qa_private', '{"tenant":"A"}'::jsonb, 'private', '40000000-0000-4000-8000-000000000004'),
  ('20000000-0000-4000-8000-000000000002', 'qa_private', '{"tenant":"B"}'::jsonb, 'private', NULL)
ON CONFLICT (organization_id, setting_key) DO NOTHING;

-- Finance fixtures intentionally use only organization_id scope; they do not
-- depend on field_applications.field_key (whose primary key is global).
INSERT INTO v9.finance_accounts (
  id, organization_id, account_code, account_name, account_type, normal_balance,
  group_label, is_postable, status, created_by
) VALUES
  ('b1000000-0000-4000-8000-00000000000b', v9.get_public_organization_id(), '910-001', 'QA Cash Asset A', 'aset', 'debit', 'QA fixture', true, 'active', '40000000-0000-4000-8000-000000000004'),
  ('b1000000-0000-4000-8000-00000000000c', v9.get_public_organization_id(), '910-002', 'QA Expense A', 'beban', 'debit', 'QA fixture', true, 'active', '40000000-0000-4000-8000-000000000004'),
  ('b2000000-0000-4000-8000-00000000000b', '20000000-0000-4000-8000-000000000002', '920-001', 'QA Cash Asset B', 'aset', 'debit', 'QA fixture', true, 'active', '40000000-0000-4000-8000-000000000004'),
  ('b2000000-0000-4000-8000-00000000000c', '20000000-0000-4000-8000-000000000002', '920-002', 'QA Expense B', 'beban', 'debit', 'QA fixture', true, 'active', '40000000-0000-4000-8000-000000000004')
ON CONFLICT (id) DO NOTHING;

INSERT INTO v9.finance_cash_accounts (
  id, organization_id, ledger_account_id, account_kind, display_name, status, created_by
) VALUES
  ('b3000000-0000-4000-8000-00000000000b', v9.get_public_organization_id(), 'b1000000-0000-4000-8000-00000000000b', 'cash', 'Kas QA Tenant A', 'draft', '40000000-0000-4000-8000-000000000004'),
  ('b4000000-0000-4000-8000-00000000000b', '20000000-0000-4000-8000-000000000002', 'b2000000-0000-4000-8000-00000000000b', 'cash', 'Kas QA Tenant B', 'draft', '40000000-0000-4000-8000-000000000004')
ON CONFLICT (id) DO NOTHING;

INSERT INTO v9.finance_budgets (
  id, organization_id, budget_code, title, fiscal_year, period_start, period_end, created_by
) VALUES
  ('b5000000-0000-4000-8000-00000000000b', v9.get_public_organization_id(), 'QA-BUD-A', 'QA Budget Tenant A', 2026, current_date, current_date + 30, '40000000-0000-4000-8000-000000000004'),
  ('b6000000-0000-4000-8000-00000000000b', '20000000-0000-4000-8000-000000000002', 'QA-BUD-B', 'QA Budget Tenant B', 2026, current_date, current_date + 30, '40000000-0000-4000-8000-000000000004')
ON CONFLICT (id) DO NOTHING;

INSERT INTO v9.finance_budget_lines (
  id, organization_id, budget_id, line_number, account_id, description, planned_amount
) VALUES
  ('b7000000-0000-4000-8000-00000000000b', v9.get_public_organization_id(), 'b5000000-0000-4000-8000-00000000000b', 1, 'b1000000-0000-4000-8000-00000000000c', 'QA expense budget line A', 1000),
  ('b8000000-0000-4000-8000-00000000000b', '20000000-0000-4000-8000-000000000002', 'b6000000-0000-4000-8000-00000000000b', 1, 'b2000000-0000-4000-8000-00000000000c', 'QA expense budget line B', 2000)
ON CONFLICT (id) DO NOTHING;

INSERT INTO v9.finance_journals (
  id, organization_id, reference_no, journal_date, description, source_type, idempotency_key, created_by
) VALUES
  ('b9000000-0000-4000-8000-00000000000b', v9.get_public_organization_id(), 'QA-FIN-A-001', current_date, 'QA tenant isolation journal A', 'manual', 'qa-finance-tenant-a-001', '40000000-0000-4000-8000-000000000004'),
  ('ba000000-0000-4000-8000-00000000000b', '20000000-0000-4000-8000-000000000002', 'QA-FIN-B-001', current_date, 'QA tenant isolation journal B', 'manual', 'qa-finance-tenant-b-001', '40000000-0000-4000-8000-000000000004')
ON CONFLICT (id) DO NOTHING;

INSERT INTO v9.finance_journal_lines (
  id, organization_id, journal_id, account_id, line_number, memo, debit, credit
) VALUES
  ('bb000000-0000-4000-8000-00000000000b', v9.get_public_organization_id(), 'b9000000-0000-4000-8000-00000000000b', 'b1000000-0000-4000-8000-00000000000b', 1, 'QA line A', 100, 0),
  ('bc000000-0000-4000-8000-00000000000b', '20000000-0000-4000-8000-000000000002', 'ba000000-0000-4000-8000-00000000000b', 'b2000000-0000-4000-8000-00000000000b', 1, 'QA line B', 100, 0)
ON CONFLICT (id) DO NOTHING;

INSERT INTO v9.organization_units (
  id, organization_id, unit_key, name, unit_type, mandate
) VALUES
  ('70000000-0000-4000-8000-000000000007', v9.get_public_organization_id(), 'ci-pertanian', 'Bidang Pertanian CI', 'field', 'CI fixture only'),
  ('80000000-0000-4000-8000-000000000008', v9.get_public_organization_id(), 'ci-usaha', 'Bidang Usaha CI', 'field', 'CI fixture only'),
  ('81000000-0000-4000-8000-000000000011', '20000000-0000-4000-8000-000000000002', 'qa-usaha', 'Bidang Usaha Tenant B', 'field', 'Tenant B fixture only')
ON CONFLICT (id) DO NOTHING;

INSERT INTO v9.field_applications (
  field_key, organization_id, unit_id, name, short_name, route, mandate, display_order
) VALUES
  ('ci-pertanian', v9.get_public_organization_id(), '70000000-0000-4000-8000-000000000007', 'Pertanian CI', 'Pertanian', '/ci/pertanian', 'CI fixture only', 1),
  ('ci-usaha', v9.get_public_organization_id(), '80000000-0000-4000-8000-000000000008', 'Usaha CI', 'Usaha', '/ci/usaha', 'CI fixture only', 2),
  ('usaha', v9.get_public_organization_id(), '80000000-0000-4000-8000-000000000008', 'Usaha Tenant A', 'Usaha', '/app/bidang/usaha', 'CI tenant-scoped field application', 3),
  ('usaha', '20000000-0000-4000-8000-000000000002', '81000000-0000-4000-8000-000000000011', 'Usaha Tenant B', 'Usaha', '/app/bidang/usaha', 'CI tenant-scoped field application', 3)
ON CONFLICT (field_key, organization_id) DO NOTHING;

-- Same fixed field_key is provisioned independently for both CI tenants.
INSERT INTO v9.business_products (
  id, organization_id, field_key, reference_no, sku, slug, product_name,
  product_kind, unit_label, selling_price, status, publication_status, track_stock, created_by, updated_by
) VALUES
  ('c1000000-0000-4000-8000-000000000001', v9.get_public_organization_id(), 'usaha', 'QA-PRD-A-001', 'QA-BIZ-A-001', 'qa-product-tenant-a', 'QA Product Tenant A', 'physical', 'pcs', 10000, 'active', 'private', true, '40000000-0000-4000-8000-000000000004', '40000000-0000-4000-8000-000000000004'),
  ('c2000000-0000-4000-8000-000000000002', '20000000-0000-4000-8000-000000000002', 'usaha', 'QA-PRD-B-001', 'QA-BIZ-B-001', 'qa-product-tenant-b', 'QA Product Tenant B', 'physical', 'pcs', 20000, 'active', 'private', true, '40000000-0000-4000-8000-000000000008', '40000000-0000-4000-8000-000000000008')
ON CONFLICT (id) DO NOTHING;

INSERT INTO v9.business_warehouses (
  id, organization_id, field_key, reference_no, warehouse_code, warehouse_name, status, created_by, updated_by
) VALUES
  ('c3000000-0000-4000-8000-000000000003', v9.get_public_organization_id(), 'usaha', 'QA-WH-A-001', 'QA-WH-A', 'QA Warehouse Tenant A', 'active', '40000000-0000-4000-8000-000000000004', '40000000-0000-4000-8000-000000000004'),
  ('c4000000-0000-4000-8000-000000000004', '20000000-0000-4000-8000-000000000002', 'usaha', 'QA-WH-B-001', 'QA-WH-B', 'QA Warehouse Tenant B', 'active', '40000000-0000-4000-8000-000000000008', '40000000-0000-4000-8000-000000000008')
ON CONFLICT (id) DO NOTHING;

INSERT INTO v9.business_product_stock (product_id, warehouse_id, organization_id, field_key, on_hand, reserved, updated_by)
VALUES
  ('c1000000-0000-4000-8000-000000000001', 'c3000000-0000-4000-8000-000000000003', v9.get_public_organization_id(), 'usaha', 10, 2, '40000000-0000-4000-8000-000000000004'),
  ('c2000000-0000-4000-8000-000000000002', 'c4000000-0000-4000-8000-000000000004', '20000000-0000-4000-8000-000000000002', 'usaha', 20, 3, '40000000-0000-4000-8000-000000000008')
ON CONFLICT (product_id, warehouse_id) DO NOTHING;

INSERT INTO v9.business_customers (
  id, organization_id, field_key, reference_no, customer_type, customer_name, status, created_by, updated_by
) VALUES
  ('c5000000-0000-4000-8000-000000000005', v9.get_public_organization_id(), 'usaha', 'QA-CUS-A-001', 'individual', 'QA Customer Tenant A', 'active', '40000000-0000-4000-8000-000000000004', '40000000-0000-4000-8000-000000000004'),
  ('c6000000-0000-4000-8000-000000000006', '20000000-0000-4000-8000-000000000002', 'usaha', 'QA-CUS-B-001', 'individual', 'QA Customer Tenant B', 'active', '40000000-0000-4000-8000-000000000008', '40000000-0000-4000-8000-000000000008')
ON CONFLICT (id) DO NOTHING;

INSERT INTO v9.business_orders (
  id, organization_id, field_key, reference_no, customer_id, customer_name_snapshot,
  warehouse_id, order_channel, status, subtotal, delivery_fee, total_amount,
  created_by, updated_by, confirmed_by, confirmed_at, fulfilled_by, fulfilled_at
) VALUES
  ('c7000000-0000-4000-8000-000000000007', v9.get_public_organization_id(), 'usaha', 'QA-ORD-A-001', 'c5000000-0000-4000-8000-000000000005', 'QA Customer Tenant A', 'c3000000-0000-4000-8000-000000000003', 'pos', 'fulfilled', 10000, 0, 10000, '40000000-0000-4000-8000-000000000004', '40000000-0000-4000-8000-000000000004', '40000000-0000-4000-8000-000000000004', now(), '40000000-0000-4000-8000-000000000004', now()),
  ('c8000000-0000-4000-8000-000000000008', '20000000-0000-4000-8000-000000000002', 'usaha', 'QA-ORD-B-001', 'c6000000-0000-4000-8000-000000000006', 'QA Customer Tenant B', 'c4000000-0000-4000-8000-000000000004', 'pos', 'fulfilled', 10000, 0, 10000, '40000000-0000-4000-8000-000000000008', '40000000-0000-4000-8000-000000000008', '40000000-0000-4000-8000-000000000008', now(), '40000000-0000-4000-8000-000000000008', now())
ON CONFLICT (id) DO NOTHING;

-- Order items and receipts are seeded under the disposable fixture owner. The
-- runtime checks below then exercise the same relations as v9_app.
INSERT INTO v9.business_order_items (
  id, organization_id, field_key, order_id, product_id,
  sku_snapshot, product_name_snapshot, unit_snapshot,
  quantity, unit_price, line_total, stock_reserved
) VALUES
  ('c9000000-0000-4000-8000-000000000009', v9.get_public_organization_id(), 'usaha', 'c7000000-0000-4000-8000-000000000007', 'c1000000-0000-4000-8000-000000000001', 'QA-BIZ-A-001', 'QA Product Tenant A', 'pcs', 1, 10000, 10000, 0),
  ('ca000000-0000-4000-8000-00000000000a', '20000000-0000-4000-8000-000000000002', 'usaha', 'c8000000-0000-4000-8000-000000000008', 'c2000000-0000-4000-8000-000000000002', 'QA-BIZ-B-001', 'QA Product Tenant B', 'pcs', 1, 10000, 10000, 0)
ON CONFLICT (id) DO NOTHING;

-- A payment receipt is valid only for a fulfilled order and an active cash
-- register mapped to an active, postable, debit-normal asset account.
UPDATE v9.finance_cash_accounts
SET status = 'active', updated_by = created_by, updated_at = now()
WHERE id IN (
  'b3000000-0000-4000-8000-00000000000b',
  'b4000000-0000-4000-8000-00000000000b'
);

INSERT INTO v9.business_order_payments (
  id, organization_id, field_key, order_id, cash_account_id,
  amount, received_by, idempotency_key
) VALUES
  ('cb000000-0000-4000-8000-00000000000b', v9.get_public_organization_id(), 'usaha', 'c7000000-0000-4000-8000-000000000007', 'b3000000-0000-4000-8000-00000000000b', 5000, '40000000-0000-4000-8000-000000000004', 'd1000000-0000-4000-8000-000000000001'),
  ('cc000000-0000-4000-8000-00000000000c', '20000000-0000-4000-8000-000000000002', 'usaha', 'c8000000-0000-4000-8000-000000000008', 'b4000000-0000-4000-8000-00000000000b', 5000, '40000000-0000-4000-8000-000000000008', 'd2000000-0000-4000-8000-000000000002')
ON CONFLICT (id) DO NOTHING;

INSERT INTO v9.business_inventory_movements (
  id, organization_id, field_key, product_id, warehouse_id, movement_type,
  quantity, on_hand_before, on_hand_delta, on_hand_after, source_reference, note, recorded_by
) VALUES
  ('d5000000-0000-4000-8000-000000000005', v9.get_public_organization_id(), 'usaha', 'c1000000-0000-4000-8000-000000000001', 'c3000000-0000-4000-8000-000000000003', 'receipt', 1, 0, 1, 1, 'QA-RLS-A', 'Tenant A immutable movement fixture', '40000000-0000-4000-8000-000000000004'),
  ('d6000000-0000-4000-8000-000000000006', '20000000-0000-4000-8000-000000000002', 'usaha', 'c2000000-0000-4000-8000-000000000002', 'c4000000-0000-4000-8000-000000000004', 'receipt', 1, 0, 1, 1, 'QA-RLS-B', 'Tenant B immutable movement fixture', '40000000-0000-4000-8000-000000000008')
ON CONFLICT (id) DO NOTHING;

INSERT INTO v9.field_programs (
  id, organization_id, field_key, reference_no, title, objective,
  period_start, period_end, status, created_by
) VALUES
  ('90000000-0000-4000-8000-000000000009', v9.get_public_organization_id(), 'ci-pertanian', 'CI-PROG-001', 'Program Pertanian QA', 'Scope test', current_date, current_date + 30, 'planned', '40000000-0000-4000-8000-000000000004'),
  ('a0000000-0000-4000-8000-00000000000a', v9.get_public_organization_id(), 'ci-usaha', 'CI-PROG-002', 'Program Usaha QA', 'Scope test', current_date, current_date + 30, 'planned', '40000000-0000-4000-8000-000000000004')
ON CONFLICT (id) DO NOTHING;

INSERT INTO v9.audit_events (
  organization_id, actor_user_id, action, entity_type, entity_id
) VALUES (
  v9.get_public_organization_id(),
  '40000000-0000-4000-8000-000000000004',
  'qa.seed',
  'qa_fixture',
  'tenant-a'
);

-- A user may have multiple active roles. Match the application's deterministic
-- precedence: organization_admin outranks chair; only the resolved role is
-- used by the database context and by src/lib/session.ts.
INSERT INTO v9.role_assignments (
  id, organization_id, user_id, role_key, scope_kind, is_active, valid_from
) VALUES (
  '51000000-0000-4000-8000-000000000051',
  v9.get_public_organization_id(),
  '40000000-0000-4000-8000-000000000004',
  'chair',
  'organization',
  true,
  now() - interval '30 minutes'
)
ON CONFLICT (id) DO NOTHING;

-- Pre-authentication lookup and password-verified login context. The SQL
-- test verifies database policy boundaries; password verification remains in
-- the server action before login_user_id is ever supplied.
BEGIN;
SET LOCAL ROLE v9_app;
SELECT set_config('v9.auth_flow', 'login', true);
SELECT set_config('v9.login_email', 'tenant-rls-ci@invalid.example', true);
SELECT set_config('v9.login_subject_hash', repeat('e',64), true);
SELECT set_config('v9.login_ip_hash', repeat('f',64), true);
DO $login_scope$
DECLARE
  visible_count integer;
BEGIN
  SELECT count(*) INTO visible_count
  FROM v9.user_accounts
  WHERE lower(email) = 'tenant-rls-ci@invalid.example';
  IF visible_count <> 1 THEN
    RAISE EXCEPTION 'Pre-authentication lookup should see exactly the matching account.';
  END IF;

  SELECT count(*) INTO visible_count FROM v9.role_assignments;
  IF visible_count <> 0 THEN
    RAISE EXCEPTION 'Role assignments must remain hidden until password verification supplies login_user_id.';
  END IF;

  INSERT INTO v9.login_rate_limits (subject_hash, ip_hash, attempt_count)
  VALUES (repeat('e',64), repeat('f',64), 0);

  SELECT count(*) INTO visible_count
  FROM v9.login_rate_limits
  WHERE subject_hash=repeat('e',64) AND ip_hash=repeat('f',64);
  IF visible_count <> 1 THEN
    RAISE EXCEPTION 'Login rate-limit context should see only its email/IP pair.';
  END IF;

  PERFORM set_config('v9.login_user_id', '40000000-0000-4000-8000-000000000004', true);

  IF v9._login_user_id() IS DISTINCT FROM '40000000-0000-4000-8000-000000000004'::uuid THEN
    RAISE EXCEPTION 'Password-verified login context resolver returned an unexpected account identifier.';
  END IF;

  SELECT count(*) INTO visible_count
  FROM v9.role_assignments
  WHERE user_id='40000000-0000-4000-8000-000000000004';
  IF visible_count <> 2 THEN
    RAISE EXCEPTION 'Password-verified login context should see both active role assignments on its own account.';
  END IF;

  INSERT INTO v9.sessions (user_id, token_hash, expires_at)
  VALUES (
    '40000000-0000-4000-8000-000000000004',
    repeat('9',64),
    now() + interval '8 hours'
  );

  UPDATE v9.user_accounts
  SET last_login_at=now()
  WHERE id='40000000-0000-4000-8000-000000000004';
  GET DIAGNOSTICS visible_count = ROW_COUNT;
  IF visible_count <> 1 THEN
    RAISE EXCEPTION 'Password-verified login should update only its own account last_login_at.';
  END IF;

  DELETE FROM v9.login_rate_limits
  WHERE subject_hash=repeat('e',64) AND ip_hash=repeat('f',64);
END
$login_scope$;
COMMIT;

-- Organization scope: positive on tenant A, negative on tenant B for SELECT,
-- INSERT, UPDATE, DELETE, and audit side effects.
BEGIN;
SET LOCAL ROLE v9_app;
SELECT set_config('v9.session_token_hash', repeat('a', 64), true);

DO $organization_scope$
DECLARE
  visible_count integer;
  changed_count integer;
BEGIN
  IF current_user <> 'v9_app' THEN
    RAISE EXCEPTION 'The test query is not executing as v9_app.';
  END IF;

  IF (SELECT actor.role_key FROM v9._request_actor() AS actor LIMIT 1) <> 'organization_admin' THEN
    RAISE EXCEPTION 'Database role resolution must match application precedence for multiple active roles.';
  END IF;

  SELECT count(*) INTO visible_count
  FROM v9.system_settings WHERE setting_key='qa_private';
  IF visible_count <> 1 THEN
    RAISE EXCEPTION 'Organization A should see exactly one private setting; saw %.', visible_count;
  END IF;

  SELECT count(*) INTO visible_count
  FROM v9.organizations WHERE slug='qa-other-tenant';
  IF visible_count <> 0 THEN
    RAISE EXCEPTION 'Organization A must not read organization B.';
  END IF;

  UPDATE v9.system_settings
  SET setting_value='{"changed":true}'::jsonb
  WHERE organization_id='20000000-0000-4000-8000-000000000002'
    AND setting_key='qa_private';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 0 THEN
    RAISE EXCEPTION 'Cross-tenant UPDATE unexpectedly affected % rows.', changed_count;
  END IF;

  DELETE FROM v9.system_settings
  WHERE organization_id='20000000-0000-4000-8000-000000000002'
    AND setting_key='qa_private';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 0 THEN
    RAISE EXCEPTION 'Cross-tenant DELETE unexpectedly affected % rows.', changed_count;
  END IF;

  BEGIN
    INSERT INTO v9.system_settings (
      organization_id, setting_key, setting_value, visibility, updated_by
    ) VALUES (
      '20000000-0000-4000-8000-000000000002', 'qa_intrusion', '{"attempt":true}', 'private',
      '40000000-0000-4000-8000-000000000004'
    );
    RAISE EXCEPTION 'Cross-tenant INSERT was not rejected by RLS.';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  INSERT INTO v9.system_settings (
    organization_id, setting_key, setting_value, visibility, updated_by
  ) VALUES (
    v9.get_public_organization_id(), 'qa_allowed_insert', '{"ok":true}', 'private',
    '40000000-0000-4000-8000-000000000004'
  );

  UPDATE v9.system_settings
  SET setting_value='{"updated":true}'::jsonb
  WHERE organization_id=v9.get_public_organization_id()
    AND setting_key='qa_private';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 1 THEN
    RAISE EXCEPTION 'Same-tenant UPDATE should affect one row; affected %.', changed_count;
  END IF;

  INSERT INTO v9.audit_events (
    organization_id, actor_user_id, action, entity_type, entity_id
  ) VALUES (
    v9.get_public_organization_id(),
    '40000000-0000-4000-8000-000000000004',
    'qa.test',
    'qa_fixture',
    'same-tenant'
  );

  BEGIN
    INSERT INTO v9.audit_events (
      organization_id, actor_user_id, action, entity_type, entity_id
    ) VALUES (
      '20000000-0000-4000-8000-000000000002',
      '40000000-0000-4000-8000-000000000004',
      'qa.test',
      'qa_fixture',
      'cross-tenant'
    );
    RAISE EXCEPTION 'Cross-tenant audit insert was not rejected by RLS.';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
  -- Field application and business domain share the fixed field_key 'usaha'.
  -- Both tenants must resolve their own application and business records.
  SELECT count(*) INTO visible_count FROM v9.field_applications WHERE field_key = 'usaha';
  IF visible_count <> 1 THEN
    RAISE EXCEPTION 'Tenant A should see only its own usaha field application; saw %.', visible_count;
  END IF;
  SELECT count(*) INTO visible_count FROM v9.business_products
  WHERE sku IN ('QA-BIZ-A-001', 'QA-BIZ-B-001');
  IF visible_count <> 1 THEN RAISE EXCEPTION 'Tenant A should see only its business product; saw %.', visible_count; END IF;
  SELECT count(*) INTO visible_count FROM v9.business_warehouses
  WHERE warehouse_code IN ('QA-WH-A', 'QA-WH-B');
  IF visible_count <> 1 THEN RAISE EXCEPTION 'Tenant A should see only its warehouse; saw %.', visible_count; END IF;
  SELECT count(*) INTO visible_count FROM v9.business_product_stock
  WHERE product_id IN ('c1000000-0000-4000-8000-000000000001', 'c2000000-0000-4000-8000-000000000002');
  IF visible_count <> 1 THEN RAISE EXCEPTION 'Tenant A should see only its stock record; saw %.', visible_count; END IF;
  SELECT count(*) INTO visible_count FROM v9.business_customers
  WHERE reference_no IN ('QA-CUS-A-001', 'QA-CUS-B-001');
  IF visible_count <> 1 THEN RAISE EXCEPTION 'Tenant A should see only its customer; saw %.', visible_count; END IF;
  SELECT count(*) INTO visible_count FROM v9.business_orders
  WHERE reference_no IN ('QA-ORD-A-001', 'QA-ORD-B-001');
  IF visible_count <> 1 THEN RAISE EXCEPTION 'Tenant A should see only its order; saw %.', visible_count; END IF;
  SELECT count(*) INTO visible_count FROM v9.business_order_items
  WHERE id IN ('c9000000-0000-4000-8000-000000000009', 'ca000000-0000-4000-8000-00000000000a');
  IF visible_count <> 1 THEN RAISE EXCEPTION 'Tenant A should see only its order item; saw %.', visible_count; END IF;
  SELECT count(*) INTO visible_count FROM v9.business_order_payments
  WHERE id IN ('cb000000-0000-4000-8000-00000000000b', 'cc000000-0000-4000-8000-00000000000c');
  IF visible_count <> 1 THEN RAISE EXCEPTION 'Tenant A should see only its payment receipt; saw %.', visible_count; END IF;
  SELECT count(*) INTO visible_count FROM v9.business_inventory_movements
  WHERE id IN ('d5000000-0000-4000-8000-000000000005', 'd6000000-0000-4000-8000-000000000006');
  IF visible_count <> 1 THEN RAISE EXCEPTION 'Tenant A should see only its stock movement; saw %.', visible_count; END IF;

  UPDATE v9.business_products SET product_name = 'Unauthorized product change'
  WHERE organization_id = '20000000-0000-4000-8000-000000000002' AND sku = 'QA-BIZ-B-001';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 0 THEN RAISE EXCEPTION 'Cross-tenant product UPDATE affected % rows.', changed_count; END IF;
  DELETE FROM v9.business_product_stock
  WHERE organization_id = '20000000-0000-4000-8000-000000000002' AND product_id = 'c2000000-0000-4000-8000-000000000002';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 0 THEN RAISE EXCEPTION 'Cross-tenant stock DELETE affected % rows.', changed_count; END IF;
  UPDATE v9.business_warehouses SET warehouse_name = 'Unauthorized warehouse change'
  WHERE organization_id = '20000000-0000-4000-8000-000000000002' AND warehouse_code = 'QA-WH-B';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 0 THEN RAISE EXCEPTION 'Cross-tenant warehouse UPDATE affected % rows.', changed_count; END IF;
  UPDATE v9.business_customers SET customer_name = 'Unauthorized customer change'
  WHERE organization_id = '20000000-0000-4000-8000-000000000002' AND reference_no = 'QA-CUS-B-001';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 0 THEN RAISE EXCEPTION 'Cross-tenant customer UPDATE affected % rows.', changed_count; END IF;
  UPDATE v9.business_orders SET customer_note = 'Unauthorized order change'
  WHERE organization_id = '20000000-0000-4000-8000-000000000002' AND reference_no = 'QA-ORD-B-001';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 0 THEN RAISE EXCEPTION 'Cross-tenant order UPDATE affected % rows.', changed_count; END IF;
  DELETE FROM v9.business_orders
  WHERE organization_id = '20000000-0000-4000-8000-000000000002' AND reference_no = 'QA-ORD-B-001';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 0 THEN RAISE EXCEPTION 'Cross-tenant order DELETE affected % rows.', changed_count; END IF;
  UPDATE v9.business_order_items
  SET quantity = 2, line_total = 20000
  WHERE organization_id = '20000000-0000-4000-8000-000000000002'
    AND id = 'ca000000-0000-4000-8000-00000000000a';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 0 THEN RAISE EXCEPTION 'Cross-tenant order-item UPDATE affected % rows.', changed_count; END IF;
  DELETE FROM v9.business_order_items
  WHERE organization_id = '20000000-0000-4000-8000-000000000002'
    AND id = 'ca000000-0000-4000-8000-00000000000a';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 0 THEN RAISE EXCEPTION 'Cross-tenant order-item DELETE affected % rows.', changed_count; END IF;
  UPDATE v9.business_order_payments SET note = 'Unauthorized receipt change'
  WHERE organization_id = '20000000-0000-4000-8000-000000000002'
    AND id = 'cc000000-0000-4000-8000-00000000000c';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 0 THEN RAISE EXCEPTION 'Cross-tenant payment UPDATE affected % rows.', changed_count; END IF;
  DELETE FROM v9.business_order_payments
  WHERE organization_id = '20000000-0000-4000-8000-000000000002'
    AND id = 'cc000000-0000-4000-8000-00000000000c';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 0 THEN RAISE EXCEPTION 'Cross-tenant payment DELETE affected % rows.', changed_count; END IF;
  UPDATE v9.business_inventory_movements SET note = 'Unauthorized stock movement edit'
  WHERE organization_id = '20000000-0000-4000-8000-000000000002'
    AND id = 'd6000000-0000-4000-8000-000000000006';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 0 THEN RAISE EXCEPTION 'Cross-tenant stock movement UPDATE affected % rows.', changed_count; END IF;
  DELETE FROM v9.business_inventory_movements
  WHERE organization_id = '20000000-0000-4000-8000-000000000002'
    AND id = 'd6000000-0000-4000-8000-000000000006';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 0 THEN RAISE EXCEPTION 'Cross-tenant stock movement DELETE affected % rows.', changed_count; END IF;
  BEGIN
    INSERT INTO v9.business_inventory_movements (
      organization_id, field_key, product_id, warehouse_id, movement_type,
      quantity, on_hand_before, on_hand_delta, on_hand_after, recorded_by
    ) VALUES (
      '20000000-0000-4000-8000-000000000002', 'usaha',
      'c2000000-0000-4000-8000-000000000002', 'c4000000-0000-4000-8000-000000000004',
      'adjustment_in', 1, 0, 1, 1, '40000000-0000-4000-8000-000000000004'
    );
    RAISE EXCEPTION 'Cross-tenant inventory movement INSERT was not rejected by RLS.';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  BEGIN
    INSERT INTO v9.business_products (organization_id, field_key, sku, slug, product_name, unit_label, status, publication_status, track_stock, created_by, updated_by)
    VALUES ('20000000-0000-4000-8000-000000000002', 'usaha', 'QA-BIZ-UNAUTH', 'qa-product-unauthorized', 'Unauthorized business product', 'pcs', 'draft', 'private', true, '40000000-0000-4000-8000-000000000004', '40000000-0000-4000-8000-000000000004');
    RAISE EXCEPTION 'Cross-tenant business product INSERT was not rejected by RLS.';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    INSERT INTO v9.business_orders (
      organization_id, field_key, customer_id, customer_name_snapshot, warehouse_id,
      order_channel, created_by, updated_by
    ) VALUES (
      '20000000-0000-4000-8000-000000000002', 'usaha',
      'c6000000-0000-4000-8000-000000000006', 'QA Customer Tenant B',
      'c4000000-0000-4000-8000-000000000004', 'pos',
      '40000000-0000-4000-8000-000000000004', '40000000-0000-4000-8000-000000000004'
    );
    RAISE EXCEPTION 'Cross-tenant business order INSERT was not rejected by RLS.';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    INSERT INTO v9.business_order_items (
      organization_id, field_key, order_id, product_id, sku_snapshot,
      product_name_snapshot, unit_snapshot, quantity, unit_price, line_total
    ) VALUES (
      '20000000-0000-4000-8000-000000000002', 'usaha',
      'c8000000-0000-4000-8000-000000000008',
      'c2000000-0000-4000-8000-000000000002',
      'QA-BIZ-B-001', 'QA Product Tenant B', 'pcs', 1, 20000, 20000
    );
    RAISE EXCEPTION 'Cross-tenant order-item INSERT was not rejected by RLS.';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  UPDATE v9.business_products SET product_name = 'QA Product Tenant A Updated'
  WHERE organization_id = v9.get_public_organization_id() AND sku = 'QA-BIZ-A-001';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 1 THEN RAISE EXCEPTION 'Same-tenant product UPDATE should affect one row; affected %.', changed_count; END IF;
  UPDATE v9.business_product_stock SET on_hand = 12
  WHERE organization_id = v9.get_public_organization_id() AND product_id = 'c1000000-0000-4000-8000-000000000001';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 1 THEN RAISE EXCEPTION 'Same-tenant stock UPDATE should affect one row; affected %.', changed_count; END IF;
  UPDATE v9.business_customers SET customer_name = 'QA Customer Tenant A Updated'
  WHERE organization_id = v9.get_public_organization_id() AND reference_no = 'QA-CUS-A-001';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 1 THEN RAISE EXCEPTION 'Same-tenant customer UPDATE should affect one row; affected %.', changed_count; END IF;
  UPDATE v9.business_orders SET customer_note = 'Tenant A internal note'
  WHERE organization_id = v9.get_public_organization_id() AND reference_no = 'QA-ORD-A-001';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 1 THEN RAISE EXCEPTION 'Same-tenant order UPDATE should affect one row; affected %.', changed_count; END IF;
  UPDATE v9.business_order_items
  SET quantity = 2, line_total = 20000
  WHERE organization_id = v9.get_public_organization_id()
    AND id = 'c9000000-0000-4000-8000-000000000009';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 1 THEN RAISE EXCEPTION 'Same-tenant order-item UPDATE should affect one row; affected %.', changed_count; END IF;
  INSERT INTO v9.business_order_payments (
    organization_id, field_key, order_id, cash_account_id, amount, received_by, idempotency_key
  ) VALUES (
    v9.get_public_organization_id(), 'usaha',
    'c7000000-0000-4000-8000-000000000007',
    'b3000000-0000-4000-8000-00000000000b',
    1000, '40000000-0000-4000-8000-000000000004',
    'd3000000-0000-4000-8000-000000000003'
  );
  BEGIN
    UPDATE v9.business_inventory_movements SET note = 'Unauthorized own-row edit'
    WHERE id = 'd5000000-0000-4000-8000-000000000005';
    RAISE EXCEPTION 'Inventory movement immutability trigger did not reject an update.';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'Inventory movements are immutable. Record a correcting movement instead.' THEN
      RAISE;
    END IF;
  END;

  BEGIN
    DELETE FROM v9.business_inventory_movements
    WHERE id = 'd5000000-0000-4000-8000-000000000005';
    RAISE EXCEPTION 'Inventory movement immutability trigger did not reject a delete.';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'Inventory movements are immutable. Record a correcting movement instead.' THEN
      RAISE;
    END IF;
  END;

  INSERT INTO v9.business_inventory_movements (
    organization_id, field_key, product_id, warehouse_id, movement_type,
    quantity, on_hand_before, on_hand_delta, on_hand_after, source_reference, note, recorded_by
  ) VALUES (
    v9.get_public_organization_id(), 'usaha',
    'c1000000-0000-4000-8000-000000000001', 'c3000000-0000-4000-8000-000000000003',
    'sale', 1, 2, -1, 1, 'QA-ORD-A-001', 'Tenant A sale movement fixture',
    '40000000-0000-4000-8000-000000000004'
  );

  BEGIN
    INSERT INTO v9.business_order_payments (
      organization_id, field_key, order_id, cash_account_id, amount, received_by, idempotency_key
    ) VALUES (
      v9.get_public_organization_id(), 'usaha',
      'c7000000-0000-4000-8000-000000000007',
      'b3000000-0000-4000-8000-00000000000b',
      5000, '40000000-0000-4000-8000-000000000004',
      'd4000000-0000-4000-8000-000000000004'
    );
    RAISE EXCEPTION 'Overpayment guard did not reject a receipt above the remaining order balance.';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'Total received payment cannot exceed the order total.' THEN
      RAISE;
    END IF;
  END;

  BEGIN
    UPDATE v9.business_order_payments
    SET note = 'Unauthorized post-recording edit'
    WHERE id = 'cb000000-0000-4000-8000-00000000000b';
    RAISE EXCEPTION 'Payment receipt immutability guard did not reject an update.';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'Payment receipt details are immutable after recording.' THEN
      RAISE;
    END IF;
  END;

  BEGIN
    DELETE FROM v9.business_order_payments
    WHERE id = 'cb000000-0000-4000-8000-00000000000b';
    RAISE EXCEPTION 'Payment receipt retention guard did not reject a delete.';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'Business payment receipts are retained for audit and cannot be deleted.' THEN
      RAISE;
    END IF;
  END;

  -- Finance domain: verify organization boundary across six joined ledger/register
  -- tables using the same runtime principal, without field-app scope dependencies.
  SELECT count(*) INTO visible_count FROM v9.finance_accounts
  WHERE account_code IN ('910-001', '910-002', '920-001', '920-002');
  IF visible_count <> 2 THEN
    RAISE EXCEPTION 'Tenant A should see only its two finance accounts; saw %.', visible_count;
  END IF;
  SELECT count(*) INTO visible_count FROM v9.finance_cash_accounts
  WHERE display_name IN ('Kas QA Tenant A', 'Kas QA Tenant B');
  IF visible_count <> 1 THEN
    RAISE EXCEPTION 'Tenant A should see only its cash register; saw %.', visible_count;
  END IF;
  SELECT count(*) INTO visible_count FROM v9.finance_budgets
  WHERE budget_code IN ('QA-BUD-A', 'QA-BUD-B');
  IF visible_count <> 1 THEN
    RAISE EXCEPTION 'Tenant A should see only its budget; saw %.', visible_count;
  END IF;
  SELECT count(*) INTO visible_count FROM v9.finance_budget_lines
  WHERE id IN ('b7000000-0000-4000-8000-00000000000b', 'b8000000-0000-4000-8000-00000000000b');
  IF visible_count <> 1 THEN
    RAISE EXCEPTION 'Tenant A should see only its budget line; saw %.', visible_count;
  END IF;
  SELECT count(*) INTO visible_count FROM v9.finance_journals
  WHERE reference_no IN ('QA-FIN-A-001', 'QA-FIN-B-001');
  IF visible_count <> 1 THEN
    RAISE EXCEPTION 'Tenant A should see only its journal; saw %.', visible_count;
  END IF;
  SELECT count(*) INTO visible_count FROM v9.finance_journal_lines
  WHERE id IN ('bb000000-0000-4000-8000-00000000000b', 'bc000000-0000-4000-8000-00000000000b');
  IF visible_count <> 1 THEN
    RAISE EXCEPTION 'Tenant A should see only its journal line; saw %.', visible_count;
  END IF;

  UPDATE v9.finance_accounts SET account_name = 'Intrusion' 
  WHERE organization_id = '20000000-0000-4000-8000-000000000002' AND account_code = '920-001';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 0 THEN RAISE EXCEPTION 'Cross-tenant finance account UPDATE affected % rows.', changed_count; END IF;
  UPDATE v9.finance_cash_accounts SET display_name = 'Intrusion'
  WHERE organization_id = '20000000-0000-4000-8000-000000000002' AND id = 'b4000000-0000-4000-8000-00000000000b';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 0 THEN RAISE EXCEPTION 'Cross-tenant cash register UPDATE affected % rows.', changed_count; END IF;
  UPDATE v9.finance_journals SET description = 'Intrusion'
  WHERE organization_id = '20000000-0000-4000-8000-000000000002' AND reference_no = 'QA-FIN-B-001';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 0 THEN RAISE EXCEPTION 'Cross-tenant finance journal UPDATE affected % rows.', changed_count; END IF;
  UPDATE v9.finance_budgets SET title = 'Intrusion'
  WHERE organization_id = '20000000-0000-4000-8000-000000000002' AND budget_code = 'QA-BUD-B';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 0 THEN RAISE EXCEPTION 'Cross-tenant finance budget UPDATE affected % rows.', changed_count; END IF;
  DELETE FROM v9.finance_budgets
  WHERE organization_id = '20000000-0000-4000-8000-000000000002' AND budget_code = 'QA-BUD-B';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 0 THEN RAISE EXCEPTION 'Cross-tenant finance budget DELETE affected % rows.', changed_count; END IF;
  DELETE FROM v9.finance_cash_accounts
  WHERE organization_id = '20000000-0000-4000-8000-000000000002' AND id = 'b4000000-0000-4000-8000-00000000000b';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 0 THEN RAISE EXCEPTION 'Cross-tenant cash register DELETE affected % rows.', changed_count; END IF;
  UPDATE v9.finance_budget_lines SET planned_amount = 999999
  WHERE organization_id = '20000000-0000-4000-8000-000000000002' AND id = 'b8000000-0000-4000-8000-00000000000b';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 0 THEN RAISE EXCEPTION 'Cross-tenant budget-line UPDATE affected % rows.', changed_count; END IF;
  DELETE FROM v9.finance_budget_lines
  WHERE organization_id = '20000000-0000-4000-8000-000000000002' AND id = 'b8000000-0000-4000-8000-00000000000b';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 0 THEN RAISE EXCEPTION 'Cross-tenant budget-line DELETE affected % rows.', changed_count; END IF;
  UPDATE v9.finance_journal_lines SET memo = 'Intrusion'
  WHERE organization_id = '20000000-0000-4000-8000-000000000002' AND id = 'bc000000-0000-4000-8000-00000000000b';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 0 THEN RAISE EXCEPTION 'Cross-tenant journal-line UPDATE affected % rows.', changed_count; END IF;
  DELETE FROM v9.finance_journal_lines
  WHERE organization_id = '20000000-0000-4000-8000-000000000002' AND id = 'bc000000-0000-4000-8000-00000000000b';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 0 THEN RAISE EXCEPTION 'Cross-tenant journal-line DELETE affected % rows.', changed_count; END IF;

  BEGIN
    INSERT INTO v9.finance_accounts (organization_id, account_code, account_name, account_type, normal_balance, group_label, status, created_by)
    VALUES ('20000000-0000-4000-8000-000000000002', 'QB-999', 'Unauthorized account', 'aset', 'debit', 'QA fixture', 'active', '40000000-0000-4000-8000-000000000004');
    RAISE EXCEPTION 'Cross-tenant finance account INSERT was not rejected by RLS.';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    INSERT INTO v9.finance_journals (organization_id, journal_date, description, source_type, idempotency_key, created_by)
    VALUES ('20000000-0000-4000-8000-000000000002', current_date, 'Unauthorized journal', 'manual', 'qa-cross-tenant-journal', '40000000-0000-4000-8000-000000000004');
    RAISE EXCEPTION 'Cross-tenant finance journal INSERT was not rejected by RLS.';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  UPDATE v9.finance_accounts SET account_name = 'QA Cash Asset A Updated'
  WHERE organization_id = v9.get_public_organization_id() AND account_code = '910-001';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 1 THEN RAISE EXCEPTION 'Same-tenant finance account UPDATE should affect one row; affected %.', changed_count; END IF;
  UPDATE v9.finance_journals SET description = 'QA tenant isolation journal A updated'
  WHERE organization_id = v9.get_public_organization_id() AND reference_no = 'QA-FIN-A-001';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 1 THEN RAISE EXCEPTION 'Same-tenant finance journal UPDATE should affect one row; affected %.', changed_count; END IF;
  UPDATE v9.finance_budget_lines SET planned_amount = 1200
  WHERE organization_id = v9.get_public_organization_id() AND id = 'b7000000-0000-4000-8000-00000000000b';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 1 THEN RAISE EXCEPTION 'Same-tenant finance budget-line UPDATE should affect one row; affected %.', changed_count; END IF;
  UPDATE v9.finance_cash_accounts SET display_name = 'Kas QA Tenant A Updated'
  WHERE organization_id = v9.get_public_organization_id() AND id = 'b3000000-0000-4000-8000-00000000000b';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 1 THEN RAISE EXCEPTION 'Same-tenant cash register UPDATE should affect one row; affected %.', changed_count; END IF;
  UPDATE v9.finance_budgets SET title = 'QA Budget Tenant A Updated'
  WHERE organization_id = v9.get_public_organization_id() AND budget_code = 'QA-BUD-A';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 1 THEN RAISE EXCEPTION 'Same-tenant finance budget UPDATE should affect one row; affected %.', changed_count; END IF;
  UPDATE v9.finance_journal_lines SET memo = 'QA line A updated'
  WHERE organization_id = v9.get_public_organization_id() AND id = 'bb000000-0000-4000-8000-00000000000b';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 1 THEN RAISE EXCEPTION 'Same-tenant finance journal-line UPDATE should affect one row; affected %.', changed_count; END IF;
END
$organization_scope$;
COMMIT;

BEGIN;
SET LOCAL ROLE v9_app;
SELECT set_config('v9.session_token_hash', repeat('b', 64), true);
DO $other_organization_scope$
DECLARE visible_count integer; changed_count integer;
BEGIN
  IF (SELECT actor.organization_id FROM v9._request_actor() AS actor LIMIT 1)
     <> '20000000-0000-4000-8000-000000000002'::uuid THEN
    RAISE EXCEPTION 'Second CI administrator did not resolve to organization B.';
  END IF;
  SELECT count(*) INTO visible_count FROM v9.field_applications WHERE field_key = 'usaha';
  IF visible_count <> 1 THEN RAISE EXCEPTION 'Tenant B should see only its own usaha field application; saw %.', visible_count; END IF;
  SELECT count(*) INTO visible_count FROM v9.business_products WHERE sku IN ('QA-BIZ-A-001', 'QA-BIZ-B-001');
  IF visible_count <> 1 THEN RAISE EXCEPTION 'Tenant B should see only its business product; saw %.', visible_count; END IF;
  SELECT count(*) INTO visible_count FROM v9.business_orders WHERE reference_no IN ('QA-ORD-A-001', 'QA-ORD-B-001');
  IF visible_count <> 1 THEN RAISE EXCEPTION 'Tenant B should see only its order; saw %.', visible_count; END IF;
  SELECT count(*) INTO visible_count FROM v9.business_order_items
  WHERE id IN ('c9000000-0000-4000-8000-000000000009', 'ca000000-0000-4000-8000-00000000000a');
  IF visible_count <> 1 THEN RAISE EXCEPTION 'Tenant B should see only its order item; saw %.', visible_count; END IF;
  SELECT count(*) INTO visible_count FROM v9.business_order_payments
  WHERE id IN ('cb000000-0000-4000-8000-00000000000b', 'cc000000-0000-4000-8000-00000000000c');
  IF visible_count <> 1 THEN RAISE EXCEPTION 'Tenant B should see only its payment receipt; saw %.', visible_count; END IF;
  SELECT count(*) INTO visible_count FROM v9.business_inventory_movements
  WHERE id IN ('d5000000-0000-4000-8000-000000000005', 'd6000000-0000-4000-8000-000000000006');
  IF visible_count <> 1 THEN RAISE EXCEPTION 'Tenant B should see only its stock movement; saw %.', visible_count; END IF;
  UPDATE v9.business_products SET product_name = 'QA Product Tenant B Updated'
  WHERE organization_id = '20000000-0000-4000-8000-000000000002' AND sku = 'QA-BIZ-B-001';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 1 THEN RAISE EXCEPTION 'Tenant B same-tenant product UPDATE should affect one row; affected %.', changed_count; END IF;
  UPDATE v9.business_products SET product_name = 'Unauthorized tenant A change'
  WHERE organization_id = v9.get_public_organization_id() AND sku = 'QA-BIZ-A-001';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 0 THEN RAISE EXCEPTION 'Tenant B cross-tenant product UPDATE affected % rows.', changed_count; END IF;
END
$other_organization_scope$;

COMMIT;

DELETE FROM v9.role_assignments
WHERE id='51000000-0000-4000-8000-000000000051';

-- Member role regression: the legacy role import sets scope_kind='organization'
-- even for members. Database RLS must still enforce self scope.
INSERT INTO v9.people (id, full_name, status)
VALUES ('35000000-0000-4000-8000-000000000035', 'CI-only Other Member', 'active')
ON CONFLICT (id) DO NOTHING;

INSERT INTO v9.people (id, full_name, status)
VALUES ('43000000-0000-4000-8000-000000000043', 'CI-only Other Tenant Person', 'active')
ON CONFLICT (id) DO NOTHING;

INSERT INTO v9.user_accounts (
  id, person_id, email, password_hash, status, email_verified_at,
  must_change_password, legacy_auth_eligible
) VALUES
  ('41000000-0000-4000-8000-000000000041',
   '35000000-0000-4000-8000-000000000035',
   'community-author@invalid.example',
   'ci-only-unused-credential',
   'active', now(), false, false),
  ('42000000-0000-4000-8000-000000000042',
   '43000000-0000-4000-8000-000000000043',
   'other-tenant-author@invalid.example',
   'ci-only-unused-credential',
   'active', now(), false, false)
ON CONFLICT (id) DO NOTHING;

INSERT INTO v9.memberships (
  id, organization_id, person_id, member_number, status, valid_from
) VALUES
  ('36000000-0000-4000-8000-000000000036',
   v9.get_public_organization_id(),
   '30000000-0000-4000-8000-000000000003',
   'CI-MEMBER-001', 'active', current_date),
  ('37000000-0000-4000-8000-000000000037',
   v9.get_public_organization_id(),
   '35000000-0000-4000-8000-000000000035',
   'CI-MEMBER-002', 'active', current_date)
ON CONFLICT (id) DO NOTHING;

INSERT INTO v9.memberships (
  id, organization_id, person_id, member_number, status, valid_from
) VALUES (
  '44000000-0000-4000-8000-000000000044',
  '20000000-0000-4000-8000-000000000002',
  '43000000-0000-4000-8000-000000000043',
  'CI-OTHER-001', 'active', current_date
)
ON CONFLICT (id) DO NOTHING;

-- Create a real pending community topic for the second active member. The
-- owner/migration fixture inserts it; the authorized organization moderator
-- then publishes it using the existing transition trigger.
INSERT INTO v9.member_community_topics (
  id, organization_id, membership_id, author_user_id, updated_by,
  title, body, status
) VALUES (
  '45000000-0000-4000-8000-000000000045',
  v9.get_public_organization_id(),
  '37000000-0000-4000-8000-000000000037',
  '41000000-0000-4000-8000-000000000041',
  '41000000-0000-4000-8000-000000000041',
  'Topik Komunitas CI',
  'Isi topik komunitas khusus untuk uji kebijakan tenant dan tampilan nama.',
  'pending'
)
ON CONFLICT (id) DO NOTHING;

BEGIN;
SET LOCAL ROLE v9_app;
SELECT set_config('v9.session_token_hash', repeat('a', 64), true);
UPDATE v9.member_community_topics
SET status='published',
    moderated_by='40000000-0000-4000-8000-000000000004',
    moderated_at=now(),
    updated_by='40000000-0000-4000-8000-000000000004'
WHERE id='45000000-0000-4000-8000-000000000045';
COMMIT;

UPDATE v9.role_assignments
SET role_key='member', scope_kind='organization', scope_unit_id=NULL
WHERE id='50000000-0000-4000-8000-000000000005';

BEGIN;
SET LOCAL ROLE v9_app;
SELECT set_config('v9.session_token_hash', repeat('a', 64), true);
DO $member_scope$
DECLARE
  membership_count integer;
  person_count integer;
  changed_count integer;
BEGIN
  SELECT count(*) INTO membership_count FROM v9.memberships;
  IF membership_count <> 1 THEN
    RAISE EXCEPTION 'A member with legacy organization scope must see only own membership; saw %.', membership_count;
  END IF;

  SELECT count(*) INTO person_count FROM v9.people;
  IF person_count <> 1 THEN
    RAISE EXCEPTION 'A member must not read another member personal record; saw % people.', person_count;
  END IF;

  SELECT count(*) INTO person_count
  FROM v9.user_accounts
  WHERE id <> '40000000-0000-4000-8000-000000000004';
  IF person_count <> 0 THEN
    RAISE EXCEPTION 'A member must not read another account or password hash; saw % rows.', person_count;
  END IF;

  SELECT count(*) INTO person_count
  FROM v9.member_community_topics
  WHERE id='45000000-0000-4000-8000-000000000045'
    AND status='published';
  IF person_count <> 1 THEN
    RAISE EXCEPTION 'Active members must retain read access to published community topics.';
  END IF;

  IF v9.get_member_community_author_name('41000000-0000-4000-8000-000000000041')
      IS DISTINCT FROM 'CI-only Other Member' THEN
    RAISE EXCEPTION 'Community author projection should return only the same-tenant published author name.';
  END IF;

  IF v9.get_member_community_author_name('42000000-0000-4000-8000-000000000042') IS NOT NULL THEN
    RAISE EXCEPTION 'Community author projection must not resolve an account from another organization.';
  END IF;

  UPDATE v9.memberships
  SET position_title='Unauthorized edit'
  WHERE id='37000000-0000-4000-8000-000000000037';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 0 THEN
    RAISE EXCEPTION 'A member modified another member record.';
  END IF;
END
$member_scope$;
COMMIT;

-- External viewer roles have portal:read at the application layer but
-- must remain default-deny for operational tenant tables until a dataset grant
-- registry exists. The CI administrator also has an independent membership;
-- temporarily deactivate that membership so this assertion tests NGO-only
-- access rather than the separate member community policy.
UPDATE v9.memberships
SET status='inactive'
WHERE id='36000000-0000-4000-8000-000000000036';

UPDATE v9.role_assignments
SET role_key='ngo_viewer', scope_kind='organization', scope_unit_id=NULL
WHERE id='50000000-0000-4000-8000-000000000005';

BEGIN;
SET LOCAL ROLE v9_app;
SELECT set_config('v9.session_token_hash', repeat('a', 64), true);
DO $external_scope$
DECLARE
  private_settings integer;
  programs integer;
  memberships integer;
  table_name text;
  visible_rows bigint;
  domain_tables text[] := ARRAY[
    'agriculture_cycles','agriculture_harvests','agriculture_plots','agriculture_visits',
    'audit_events','business_agreements','business_customers','business_inventory_movements',
    'business_milestones','business_opportunities','business_order_items','business_order_payments',
    'business_orders','business_partners','business_product_stock','business_products',
    'business_warehouses','field_activities','field_applications','field_program_indicators',
    'field_programs','field_tasks','field_team_assignments','field_workplans','file_assets',
    'file_share_links','finance_accounts','finance_budget_lines','finance_budgets',
    'finance_cash_accounts','finance_contribution_allocations','finance_journal_lines',
    'finance_journals','finance_periods','login_rate_limits','member_community_replies',
    'member_community_reports','member_community_topics','membership_interests','memberships',
    'organization_units','organizations','outbox_events','people','person_interests',
    'role_assignments','secretariat_document_files','secretariat_document_generations',
    'secretariat_documents','secretariat_letters','secretariat_meeting_attendance',
    'secretariat_meeting_decisions','secretariat_meetings','secretariat_minutes','sessions',
    'system_settings','training_assessments','training_certificates','training_enrollments',
    'training_sessions','user_accounts'
  ];
BEGIN
  SELECT count(*) INTO private_settings
  FROM v9.system_settings WHERE setting_key='qa_private';
  IF private_settings <> 0 THEN
    RAISE EXCEPTION 'NGO viewer must not read private organization settings.';
  END IF;

  SELECT count(*) INTO programs FROM v9.field_programs;
  IF programs <> 0 THEN
    RAISE EXCEPTION 'NGO viewer must not read operational field programs.';
  END IF;

  SELECT count(*) INTO memberships FROM v9.memberships;
  IF memberships <> 0 THEN
    RAISE EXCEPTION 'NGO viewer must not read operational member records.';
  END IF;

  IF cardinality(domain_tables) <> 61 THEN
    RAISE EXCEPTION 'External viewer denial inventory must include exactly 61 domain tables.';
  END IF;

  FOREACH table_name IN ARRAY domain_tables LOOP
    IF table_name = 'organizations' THEN
      -- The portal viewer may see its assigned organization profile, but no
      -- other tenant's organization row.
      EXECUTE 'SELECT count(*) FROM v9.organizations WHERE id <> v9.get_public_organization_id()'
        INTO visible_rows;
      IF visible_rows <> 0 THEN
        RAISE EXCEPTION 'External viewer can read % other-tenant organization row(s).', visible_rows;
      END IF;
      EXECUTE 'SELECT count(*) FROM v9.organizations WHERE id = v9.get_public_organization_id()'
        INTO visible_rows;
      IF visible_rows <> 1 THEN
        RAISE EXCEPTION 'External viewer must read exactly its assigned organization profile.';
      END IF;
    ELSIF table_name = 'people' THEN
      -- A user can read their own identity record even when their role is an
      -- external portal viewer; other personal records must remain hidden.
      EXECUTE 'SELECT count(*) FROM v9.people WHERE id <> ''30000000-0000-4000-8000-000000000003'''
        INTO visible_rows;
      IF visible_rows <> 0 THEN
        RAISE EXCEPTION 'External viewer can read % other personal record(s).', visible_rows;
      END IF;
      EXECUTE 'SELECT count(*) FROM v9.people WHERE id = ''30000000-0000-4000-8000-000000000003'''
        INTO visible_rows;
      IF visible_rows <> 1 THEN
        RAISE EXCEPTION 'External viewer must retain access to exactly their own identity record.';
      END IF;
    ELSIF table_name = 'sessions' THEN
      -- Both the current browser session and the fixture's secondary session
      -- belong to this same user. No other account's session may be exposed.
      EXECUTE 'SELECT count(*) FROM v9.sessions WHERE user_id <> ''40000000-0000-4000-8000-000000000004'''
        INTO visible_rows;
      IF visible_rows <> 0 THEN
        RAISE EXCEPTION 'External viewer can read % other-user session row(s).', visible_rows;
      END IF;
      EXECUTE 'SELECT count(*) FROM v9.sessions WHERE user_id = ''40000000-0000-4000-8000-000000000004'''
        INTO visible_rows;
      IF visible_rows <> 2 THEN
        RAISE EXCEPTION 'External viewer should see only its two own session rows in this CI fixture.';
      END IF;
    ELSIF table_name = 'user_accounts' THEN
      -- The account policy permits the authenticated actor to read only its
      -- own account row; passwords/other users' account rows remain hidden.
      EXECUTE 'SELECT count(*) FROM v9.user_accounts WHERE id <> ''40000000-0000-4000-8000-000000000004'''
        INTO visible_rows;
      IF visible_rows <> 0 THEN
        RAISE EXCEPTION 'External viewer can read % other-user account row(s).', visible_rows;
      END IF;
      EXECUTE 'SELECT count(*) FROM v9.user_accounts WHERE id = ''40000000-0000-4000-8000-000000000004'''
        INTO visible_rows;
      IF visible_rows <> 1 THEN
        RAISE EXCEPTION 'External viewer must see exactly its own account row.';
      END IF;
    ELSE
      EXECUTE format('SELECT count(*) FROM v9.%I', table_name)
        INTO visible_rows;
      IF visible_rows <> 0 THEN
        RAISE EXCEPTION 'External viewer can read % row(s) from v9.%', visible_rows, table_name;
      END IF;
    END IF;
  END LOOP;
END
$external_scope$;
COMMIT;

UPDATE v9.memberships
SET status='active'
WHERE id='36000000-0000-4000-8000-000000000036';

-- Field coordinator role uses the schema-valid unit scope and cannot
-- read or write another field in the same organization.
UPDATE v9.role_assignments
SET role_key='field_coordinator',
    scope_kind='unit',
    scope_unit_id='70000000-0000-4000-8000-000000000007'
WHERE id='50000000-0000-4000-8000-000000000005';

BEGIN;
SET LOCAL ROLE v9_app;
SELECT set_config('v9.session_token_hash', repeat('a', 64), true);
DO $unit_scope$
DECLARE
  visible_count integer;
  changed_count integer;
BEGIN
  SELECT count(*) INTO visible_count FROM v9.field_programs;
  IF visible_count <> 1 THEN
    RAISE EXCEPTION 'Field coordinator should see only one assigned-field program; saw %.', visible_count;
  END IF;

  UPDATE v9.field_programs
  SET title='Unauthorized field edit'
  WHERE id='a0000000-0000-4000-8000-00000000000a';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 0 THEN
    RAISE EXCEPTION 'Field coordinator changed a program outside the assigned unit.';
  END IF;

  BEGIN
    INSERT INTO v9.field_programs (
      organization_id, field_key, reference_no, title,
      period_start, period_end, status, created_by
    ) VALUES (
      v9.get_public_organization_id(), 'ci-usaha', 'CI-PROG-003',
      'Unauthorized cross-field program', current_date, current_date+1,
      'planned', '40000000-0000-4000-8000-000000000004'
    );
    RAISE EXCEPTION 'Cross-field INSERT was not rejected by RLS.';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END
$unit_scope$;
COMMIT;

-- Public member-interest intake: narrow organization, consent, status/source,
-- normalized name/phone duplicate-check context, and outbox INSERT only.
BEGIN;
SET LOCAL ROLE v9_app;
SELECT set_config('v9.auth_flow', 'public-interest', true);
SELECT set_config('v9.public_interest_name', 'ci applicant', true);
SELECT set_config('v9.public_interest_phone', '628123456789', true);
DO $public_interest$
DECLARE
  visible_count integer;
BEGIN
  INSERT INTO v9.membership_interests (
    organization_id, applicant_name, phone, address, interest_area,
    experience_level, status, consent_version, consented_at, source
  ) VALUES (
    v9.get_public_organization_id(),
    'CI Applicant',
    '08123456789',
    'Alamat QA khusus pengujian',
    'pertanian',
    'baru',
    'submitted',
    'ci-privacy-consent-v1',
    now(),
    'website'
  );

  INSERT INTO v9.outbox_events (
    organization_id, event_type, dedupe_key, payload
  ) VALUES (
    v9.get_public_organization_id(),
    'membership.interest.submitted',
    'membership-interest:ci-qa',
    '{"source":"ci"}'::jsonb
  );

  SELECT count(*) INTO visible_count
  FROM v9.membership_interests
  WHERE lower(btrim(applicant_name))='ci applicant';
  IF visible_count <> 1 THEN
    RAISE EXCEPTION 'Public duplicate-throttle context should see its matching submission.';
  END IF;

  SELECT count(*) INTO visible_count
  FROM v9.membership_interests
  WHERE lower(btrim(applicant_name))='unrelated applicant';
  IF visible_count <> 0 THEN
    RAISE EXCEPTION 'Public duplicate-throttle context can see unrelated submissions.';
  END IF;

  BEGIN
    INSERT INTO v9.membership_interests (
      organization_id, applicant_name, phone, address, status,
      consent_version, consented_at, source
    ) VALUES (
      '20000000-0000-4000-8000-000000000002',
      'Cross Tenant Applicant',
      '081234500000',
      'Alamat tenant lain',
      'submitted',
      'ci-privacy-consent-v1',
      now(),
      'website'
    );
    RAISE EXCEPTION 'Public intake must not insert into another organization.';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END
$public_interest$;
ROLLBACK;

-- Public file-share token: one matching token may see the eligible final/public
-- document and file, and may increment its own download counter only.
INSERT INTO v9.secretariat_documents (
  id, organization_id, reference_no, title, category, document_date,
  owner_label, visibility, status, created_by, finalized_by, finalized_at
) VALUES (
  'b0000000-0000-4000-8000-00000000000b',
  v9.get_public_organization_id(),
  'CI-DOC-PUBLIC-01',
  'Dokumen publik CI',
  'Publikasi',
  current_date,
  'Sekretariat CI',
  'publik',
  'final',
  '40000000-0000-4000-8000-000000000004',
  '40000000-0000-4000-8000-000000000004',
  now()
);

INSERT INTO v9.file_assets (
  id, organization_id, uploaded_by, category, scope_kind, file_name,
  mime_type, size_bytes, sha256, cloudinary_asset_id, cloudinary_public_id,
  cloudinary_resource_type, cloudinary_delivery_type, cloudinary_version, status
) VALUES (
  'c0000000-0000-4000-8000-00000000000c',
  v9.get_public_organization_id(),
  '40000000-0000-4000-8000-000000000004',
  'secretariat-document',
  'organization',
  'dokumen-ci.pdf',
  'application/pdf',
  128,
  repeat('c',64),
  'ci-asset-share',
  'ci/tenant-rls/share',
  'raw',
  'authenticated',
  1,
  'active'
);

INSERT INTO v9.secretariat_document_files (
  id, document_id, revision_no, file_name, mime_type, size_bytes,
  sha256, file_data, uploaded_by, asset_id
) VALUES (
  'd0000000-0000-4000-8000-00000000000d',
  'b0000000-0000-4000-8000-00000000000b',
  1,
  'dokumen-ci.pdf',
  'application/pdf',
  128,
  repeat('d',64),
  NULL,
  '40000000-0000-4000-8000-000000000004',
  'c0000000-0000-4000-8000-00000000000c'
);

INSERT INTO v9.file_share_links (
  id, file_asset_id, organization_id, created_by, token_hash,
  expires_at, max_downloads, download_count
) VALUES (
  'e0000000-0000-4000-8000-00000000000e',
  'c0000000-0000-4000-8000-00000000000c',
  v9.get_public_organization_id(),
  '40000000-0000-4000-8000-000000000004',
  repeat('b',64),
  now() + interval '1 day',
  2,
  0
);

BEGIN;
SET LOCAL ROLE v9_app;
SELECT set_config('v9.share_token_hash', repeat('b',64), true);
DO $public_share$
DECLARE
  visible_count integer;
  changed_count integer;
BEGIN
  SELECT count(*) INTO visible_count
  FROM v9.secretariat_documents
  WHERE id='b0000000-0000-4000-8000-00000000000b';
  IF visible_count <> 1 THEN
    RAISE EXCEPTION 'Valid share token should read only its final public document.';
  END IF;

  SELECT count(*) INTO visible_count
  FROM v9.secretariat_document_files
  WHERE asset_id='c0000000-0000-4000-8000-00000000000c';
  IF visible_count <> 1 THEN
    RAISE EXCEPTION 'Valid share token should read its linked file revision.';
  END IF;

  UPDATE v9.file_share_links AS link
  SET download_count = link.download_count + 1
  FROM v9.file_assets AS asset
  WHERE link.file_asset_id = asset.id
    AND link.token_hash = repeat('b',64)
    AND asset.id='c0000000-0000-4000-8000-00000000000c';
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 1 THEN
    RAISE EXCEPTION 'Valid token should consume exactly one download.';
  END IF;

  SELECT count(*) INTO visible_count
  FROM v9.file_assets
  WHERE id='c0000000-0000-4000-8000-00000000000c';
  IF visible_count <> 1 THEN
    RAISE EXCEPTION 'Valid share token should expose the linked asset only.';
  END IF;
END
$public_share$;
COMMIT;

-- Public data projections expose only published/public fields and aggregate
-- counts; direct table reads by an anonymous v9_app session remain default-deny.
INSERT INTO v9.field_activities (
  id, organization_id, field_key, reference_no, title, activity_date,
  status, open_to_public, created_by
) VALUES
  ('a1000000-0000-4000-8000-0000000000a1',
   v9.get_public_organization_id(),
   'ci-pertanian', 'CI-ACT-PUBLIC', 'Kegiatan publik QA',
   current_date + 3, 'scheduled', true, '40000000-0000-4000-8000-000000000004'),
  ('a2000000-0000-4000-8000-0000000000a2',
   v9.get_public_organization_id(),
   'ci-pertanian', 'CI-ACT-PRIVATE', 'Kegiatan internal QA',
   current_date + 4, 'scheduled', false, '40000000-0000-4000-8000-000000000004');

INSERT INTO v9.business_products (
  id, organization_id, field_key, sku, slug, product_name,
  category_label, product_kind, unit_label, selling_price, status,
  publication_status, track_stock, created_by, published_by, published_at
) VALUES
  ('a3000000-0000-4000-8000-0000000000a3',
   v9.get_public_organization_id(),
   'usaha', 'CI-PRODUCT-PUBLIC', 'produk-publik-qa', 'Produk publik QA',
   'Hortikultura', 'physical', 'kg', 15000, 'active',
   'published', true, '40000000-0000-4000-8000-000000000004',
   '40000000-0000-4000-8000-000000000004', now()),
  ('a4000000-0000-4000-8000-0000000000a4',
   v9.get_public_organization_id(),
   'usaha', 'CI-PRODUCT-PRIVATE', 'produk-private-qa', 'Produk internal QA',
   'Hortikultura', 'physical', 'kg', 999999, 'draft',
   'private', true, '40000000-0000-4000-8000-000000000004',
   NULL, NULL);

INSERT INTO v9.training_sessions (
  id, organization_id, field_key, reference_no, title,
  session_date, status, created_by
) VALUES
  ('a5000000-0000-4000-8000-0000000000a5',
   v9.get_public_organization_id(),
   'pelatihan', 'CI-TRAINING-OPEN', 'Pelatihan publik QA',
   current_date + 5, 'registration_open', '40000000-0000-4000-8000-000000000004');

INSERT INTO v9.training_sessions (
  id, organization_id, field_key, reference_no, title,
  session_date, status, completed_at, created_by
) VALUES (
  'a6000000-0000-4000-8000-0000000000a6',
  v9.get_public_organization_id(),
  'pelatihan', 'CI-TRAINING-COMPLETE', 'Pelatihan selesai QA',
  current_date - 5, 'completed', now(), '40000000-0000-4000-8000-000000000004'
);

INSERT INTO v9.training_enrollments (
  id, organization_id, field_key, session_id, participant_name,
  registration_status, attendance_status, recorded_by,
  attendance_recorded_by, attendance_recorded_at
) VALUES
  ('a8000000-0000-4000-8000-0000000000a8',
   v9.get_public_organization_id(),
   'pelatihan', 'a5000000-0000-4000-8000-0000000000a5',
   'CI PRIVATE PARTICIPANT OPEN', 'confirmed', 'not_marked',
   '40000000-0000-4000-8000-000000000004', NULL, NULL),
  ('a9000000-0000-4000-8000-0000000000a9',
   v9.get_public_organization_id(),
   'pelatihan', 'a6000000-0000-4000-8000-0000000000a6',
   'CI PRIVATE PARTICIPANT COMPLETED', 'confirmed', 'hadir',
   '40000000-0000-4000-8000-000000000004',
   '40000000-0000-4000-8000-000000000004', now());

BEGIN;
SET LOCAL ROLE v9_app;
DO $public_projections$
DECLARE
  field_count integer;
  activity_count integer;
  product_count integer;
  training_count integer;
  registered integer;
  present integer;
  document_count integer;
  file_count integer;
  direct_rows integer;
  result_columns text;
BEGIN
  SELECT count(*) INTO field_count
  FROM v9.get_public_organization();
  IF field_count <> 1 THEN
    RAISE EXCEPTION 'Public organization projection should return one active identity record.';
  END IF;

  SELECT count(*) INTO field_count FROM v9.organizations;
  IF field_count <> 0 THEN
    RAISE EXCEPTION 'Anonymous runtime must not directly SELECT the organizations base table.';
  END IF;

  SELECT count(*) INTO field_count
  FROM v9.get_public_fields()
  WHERE field_key='ci-pertanian';
  IF field_count <> 1 THEN
    RAISE EXCEPTION 'Public field projection should return one active CI field.';
  END IF;

  SELECT count(*) INTO activity_count
  FROM v9.get_public_activities('ci-pertanian', false, 100)
  WHERE id='a1000000-0000-4000-8000-0000000000a1';
  IF activity_count <> 1 THEN
    RAISE EXCEPTION 'Public activity projection should return the explicitly open activity.';
  END IF;

  SELECT count(*) INTO activity_count
  FROM v9.get_public_activities('ci-pertanian', false, 100)
  WHERE id='a2000000-0000-4000-8000-0000000000a2';
  IF activity_count <> 0 THEN
    RAISE EXCEPTION 'Public activity projection leaked an internal activity.';
  END IF;

  SELECT count(*) INTO product_count
  FROM v9.get_public_products(NULL, NULL, NULL, 200)
  WHERE id='a3000000-0000-4000-8000-0000000000a3';
  IF product_count <> 1 THEN
    RAISE EXCEPTION 'Public product projection should return a published product.';
  END IF;

  SELECT count(*) INTO product_count
  FROM v9.get_public_products(NULL, NULL, NULL, 200)
  WHERE id='a4000000-0000-4000-8000-0000000000a4';
  IF product_count <> 0 THEN
    RAISE EXCEPTION 'Public product projection leaked a draft/private product.';
  END IF;

  SELECT registered_count INTO registered
  FROM v9.get_public_training_sessions(false, 50)
  WHERE id='a5000000-0000-4000-8000-0000000000a5';
  IF registered <> 1 THEN
    RAISE EXCEPTION 'Public training projection should expose only an aggregate registration count.';
  END IF;

  SELECT present_count INTO present
  FROM v9.get_public_training_sessions(true, 20)
  WHERE id='a6000000-0000-4000-8000-0000000000a6';
  IF present <> 1 THEN
    RAISE EXCEPTION 'Public completed training projection should expose only an aggregate attendance count.';
  END IF;

  SELECT pg_get_function_result('v9.get_public_training_sessions(boolean,integer)'::regprocedure)
    INTO result_columns;
  IF result_columns LIKE '%participant_name%' OR result_columns LIKE '%membership_id%' THEN
    RAISE EXCEPTION 'Public training projection schema must not contain personal participant fields.';
  END IF;

  SELECT count(*) INTO document_count
  FROM v9.get_public_documents(NULL, 200)
  WHERE document_id='b0000000-0000-4000-8000-00000000000b';
  IF document_count <> 1 THEN
    RAISE EXCEPTION 'Public document projection should list the final public document.';
  END IF;

  SELECT count(*) INTO file_count
  FROM v9.get_public_document_file('b0000000-0000-4000-8000-00000000000b');
  IF file_count <> 1 THEN
    RAISE EXCEPTION 'Public document file projection should return its latest public revision.';
  END IF;

  SELECT count(*) INTO direct_rows FROM v9.business_products;
  IF direct_rows <> 0 THEN
    RAISE EXCEPTION 'Anonymous runtime must not directly SELECT the product base table.';
  END IF;

  SELECT count(*) INTO direct_rows FROM v9.training_enrollments;
  IF direct_rows <> 0 THEN
    RAISE EXCEPTION 'Anonymous runtime must not directly SELECT training enrolments.';
  END IF;

  SELECT count(*) INTO direct_rows FROM v9.secretariat_documents;
  IF direct_rows <> 0 THEN
    RAISE EXCEPTION 'Anonymous runtime must not directly SELECT secretariat documents.';
  END IF;
END
$public_projections$;
COMMIT;

-- Public banner projection: only the exact active banner referenced by an
-- explicitly public public-site setting is visible without a tenant session.
INSERT INTO v9.file_assets (
  id, organization_id, uploaded_by, category, scope_kind, file_name,
  mime_type, size_bytes, sha256, cloudinary_asset_id, cloudinary_public_id,
  cloudinary_resource_type, cloudinary_delivery_type, cloudinary_version, status
) VALUES (
  'f0000000-0000-4000-8000-00000000000f',
  v9.get_public_organization_id(),
  '40000000-0000-4000-8000-000000000004',
  'public-site-banner',
  'organization',
  'banner-ci.png',
  'image/png',
  128,
  repeat('f',64),
  'ci-asset-banner',
  'ci/tenant-rls/banner',
  'image',
  'authenticated',
  1,
  'active'
);

INSERT INTO v9.system_settings (
  organization_id, setting_key, setting_value, visibility, updated_by
) VALUES (
  v9.get_public_organization_id(),
  'public_site',
  jsonb_build_object('hero', jsonb_build_object('imageAssetId','f0000000-0000-4000-8000-00000000000f')),
  'public',
  '40000000-0000-4000-8000-000000000004'
)
ON CONFLICT (organization_id, setting_key)
DO UPDATE SET setting_value=EXCLUDED.setting_value, visibility='public';
INSERT INTO v9.system_settings (
  organization_id, setting_key, setting_value, visibility, updated_by
) VALUES
  (v9.get_public_organization_id(), 'login_page_content', '{"schemaVersion":1}'::jsonb, 'public', '40000000-0000-4000-8000-000000000004'),
  (v9.get_public_organization_id(), 'public_policies', '{"enabled":true}'::jsonb, 'public', '40000000-0000-4000-8000-000000000004')
ON CONFLICT (organization_id, setting_key)
DO UPDATE SET setting_value=EXCLUDED.setting_value, visibility='public';

-- A portal-only external viewer may consume explicitly public site settings
-- and the configured public banner, but must not gain operational row access.
UPDATE v9.memberships
SET status='inactive'
WHERE id='36000000-0000-4000-8000-000000000036';

UPDATE v9.role_assignments
SET role_key='ngo_viewer', scope_kind='organization', scope_unit_id=NULL
WHERE id='50000000-0000-4000-8000-000000000005';

BEGIN;
SET LOCAL ROLE v9_app;
SELECT set_config('v9.session_token_hash', repeat('a',64), true);
DO $external_public_projection$
DECLARE
  public_setting_count integer;
  asset_count integer;
  operational_count integer;
BEGIN
  SELECT count(*) INTO public_setting_count
  FROM v9.system_settings
  WHERE setting_key IN ('public_site','login_page_content','public_policies')
    AND visibility='public'
    AND organization_id=v9.get_public_organization_id();
  IF public_setting_count <> 3 THEN
    RAISE EXCEPTION 'External viewer should read exactly the three explicitly public site settings.';
  END IF;

  SELECT count(*) INTO public_setting_count FROM v9.system_settings;
  IF public_setting_count <> 3 THEN
    RAISE EXCEPTION 'External viewer must not read private or non-public settings.';
  END IF;

  SELECT count(*) INTO asset_count FROM v9.file_assets;
  IF asset_count <> 1 THEN
    RAISE EXCEPTION 'External viewer should read only the configured public banner asset.';
  END IF;

  SELECT count(*) INTO operational_count FROM v9.business_products;
  IF operational_count <> 0 THEN
    RAISE EXCEPTION 'External viewer must not read operational product records.';
  END IF;

  SELECT count(*) INTO operational_count FROM v9.secretariat_documents;
  IF operational_count <> 0 THEN
    RAISE EXCEPTION 'External viewer must not directly read Secretariat records.';
  END IF;

  SELECT count(*) INTO operational_count FROM v9.finance_journals;
  IF operational_count <> 0 THEN
    RAISE EXCEPTION 'External viewer must not read finance records.';
  END IF;

  SELECT count(*) INTO operational_count FROM v9.memberships;
  IF operational_count <> 0 THEN
    RAISE EXCEPTION 'External viewer must not read membership records.';
  END IF;
END
$external_public_projection$;
COMMIT;

UPDATE v9.memberships
SET status='active'
WHERE id='36000000-0000-4000-8000-000000000036';

UPDATE v9.role_assignments
SET role_key='field_coordinator',
    scope_kind='unit',
    scope_unit_id='70000000-0000-4000-8000-000000000007'
WHERE id='50000000-0000-4000-8000-000000000005';

BEGIN;
SET LOCAL ROLE v9_app;
DO $public_banner$
DECLARE
  banner_count integer;
  private_asset_count integer;
BEGIN
  SELECT count(*) INTO banner_count
  FROM v9.file_assets
  WHERE id='f0000000-0000-4000-8000-00000000000f';
  IF banner_count <> 1 THEN
    RAISE EXCEPTION 'Configured public banner should be visible.';
  END IF;

  SELECT count(*) INTO private_asset_count
  FROM v9.file_assets
  WHERE id='c0000000-0000-4000-8000-00000000000c';
  IF private_asset_count <> 0 THEN
    RAISE EXCEPTION 'An ordinary private asset must not be visible without its share token.';
  END IF;

  SELECT count(*) INTO private_asset_count
  FROM v9.system_settings
  WHERE setting_key='qa_private';
  IF private_asset_count <> 0 THEN
    RAISE EXCEPTION 'Private organization settings must not be visible without a tenant session.';
  END IF;

  SELECT count(*) INTO private_asset_count
  FROM v9.system_settings
  WHERE setting_key IN ('login_page_content','public_policies')
    AND visibility='public';
  IF private_asset_count <> 2 THEN
    RAISE EXCEPTION 'Explicitly public login and policy settings should remain readable.';
  END IF;
END
$public_banner$;
COMMIT;

-- Logout can revoke exactly the current cookie-bound session. The same
-- public session context cannot rewrite expiry or owner columns.
BEGIN;
SET LOCAL ROLE v9_app;
SELECT set_config('v9.session_token_hash', repeat('a',64), true);
DO $session_revoke$
DECLARE
  changed_count integer;
BEGIN
  UPDATE v9.sessions
  SET revoked_at = now()
  WHERE token_hash = repeat('a',64);
  GET DIAGNOSTICS changed_count = ROW_COUNT;
  IF changed_count <> 1 THEN
    RAISE EXCEPTION 'Current session revocation should update exactly one row; changed %.', changed_count;
  END IF;

  BEGIN
    UPDATE v9.sessions
    SET expires_at = now() + interval '30 days'
    WHERE token_hash = repeat('a',64);
    RAISE EXCEPTION 'Runtime must not be able to rewrite session expiry.';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END
$session_revoke$;
COMMIT;

-- A share token can increment only its own counter, not change its expiry.
BEGIN;
SET LOCAL ROLE v9_app;
SELECT set_config('v9.share_token_hash', repeat('b',64), true);
DO $share_column_guard$
BEGIN
  BEGIN
    UPDATE v9.file_share_links
    SET expires_at = now() + interval '30 days'
    WHERE token_hash = repeat('b',64);
    RAISE EXCEPTION 'Public share token must not rewrite link expiry.';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END
$share_column_guard$;
COMMIT;

-- A transaction-local context must disappear when a transaction ends.
BEGIN;
SET LOCAL ROLE v9_app;
SELECT set_config('v9.session_token_hash', repeat('a',64), true);
COMMIT;
DO $context_reset$
BEGIN
  IF NULLIF(current_setting('v9.session_token_hash', true), '') IS NOT NULL THEN
    RAISE EXCEPTION 'Transaction-local session context leaked into the next transaction.';
  END IF;
END
$context_reset$;

-- Every tenant/domain table must fail closed without an authenticated request context.
-- This is a broad anonymous read check across the complete 61-table policy inventory.
BEGIN;
SET LOCAL ROLE v9_app;
SELECT
  set_config('v9.session_token_hash', '', true),
  set_config('v9.auth_flow', '', true),
  set_config('v9.login_email', '', true),
  set_config('v9.login_subject_hash', '', true),
  set_config('v9.login_ip_hash', '', true),
  set_config('v9.login_user_id', '', true),
  set_config('v9.share_token_hash', '', true),
  set_config('v9.public_interest_name', '', true),
  set_config('v9.public_interest_phone', '', true);

DO $anonymous_domain_read_denial$
DECLARE
  table_name text;
  visible_rows bigint;
  domain_tables text[] := ARRAY[
    'agriculture_cycles','agriculture_harvests','agriculture_plots','agriculture_visits',
    'audit_events','business_agreements','business_customers','business_inventory_movements',
    'business_milestones','business_opportunities','business_order_items','business_order_payments',
    'business_orders','business_partners','business_product_stock','business_products',
    'business_warehouses','field_activities','field_applications','field_program_indicators',
    'field_programs','field_tasks','field_team_assignments','field_workplans','file_assets',
    'file_share_links','finance_accounts','finance_budget_lines','finance_budgets',
    'finance_cash_accounts','finance_contribution_allocations','finance_journal_lines',
    'finance_journals','finance_periods','login_rate_limits','member_community_replies',
    'member_community_reports','member_community_topics','membership_interests','memberships',
    'organization_units','organizations','outbox_events','people','person_interests',
    'role_assignments','secretariat_document_files','secretariat_document_generations',
    'secretariat_documents','secretariat_letters','secretariat_meeting_attendance',
    'secretariat_meeting_decisions','secretariat_meetings','secretariat_minutes','sessions',
    'system_settings','training_assessments','training_certificates','training_enrollments',
    'training_sessions','user_accounts'
  ];
BEGIN
  IF cardinality(domain_tables) <> 61 THEN
    RAISE EXCEPTION 'Anonymous denial inventory must include exactly 61 domain tables.';
  END IF;

  FOREACH table_name IN ARRAY domain_tables LOOP
    IF table_name = 'file_assets' THEN
      -- The sole intentionally public direct row is the exact active banner
      -- referenced by the public_site setting; every other asset stays private.
      EXECUTE 'SELECT count(*) FROM v9.file_assets WHERE id <> ''f0000000-0000-4000-8000-00000000000f'''
        INTO visible_rows;
      IF visible_rows <> 0 THEN
        RAISE EXCEPTION 'Unauthenticated v9_app can read % non-banner asset row(s).', visible_rows;
      END IF;
      EXECUTE 'SELECT count(*) FROM v9.file_assets WHERE id = ''f0000000-0000-4000-8000-00000000000f'''
        INTO visible_rows;
      IF visible_rows <> 1 THEN
        RAISE EXCEPTION 'Unauthenticated v9_app must see exactly the configured public banner asset.';
      END IF;
    ELSIF table_name = 'system_settings' THEN
      EXECUTE $query$
        SELECT count(*) FROM v9.system_settings
        WHERE NOT (
          setting_key IN ('public_site','login_page_content','public_policies')
          AND visibility='public'
          AND organization_id=v9.get_public_organization_id()
        )
      $query$ INTO visible_rows;
      IF visible_rows <> 0 THEN
        RAISE EXCEPTION 'Unauthenticated v9_app can read % private/non-public setting row(s).', visible_rows;
      END IF;
      EXECUTE $query$
        SELECT count(*) FROM v9.system_settings
        WHERE setting_key IN ('public_site','login_page_content','public_policies')
          AND visibility='public'
          AND organization_id=v9.get_public_organization_id()
      $query$ INTO visible_rows;
      IF visible_rows <> 3 THEN
        RAISE EXCEPTION 'Unauthenticated v9_app must see exactly the three explicitly public site settings.';
      END IF;
    ELSE
      EXECUTE format('SELECT count(*) FROM v9.%I', table_name)
        INTO visible_rows;
      IF visible_rows <> 0 THEN
        RAISE EXCEPTION 'Unauthenticated v9_app can read % row(s) from v9.%', visible_rows, table_name;
      END IF;
    END IF;
  END LOOP;
END
$anonymous_domain_read_denial$;
COMMIT;

SELECT 'PASS PostgreSQL 16 tenant RLS integration: 63/63 FORCE RLS, organization isolation, unit scope, audit, public intake, share token, banner, transaction-local reset, 61-table unauthenticated read denial.' AS result;
