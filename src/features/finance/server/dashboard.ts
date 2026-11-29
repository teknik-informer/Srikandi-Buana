import "server-only";

import { getV9Sql, rowsFromResult } from "@/lib/db";
import { can, type AppIdentity } from "@/lib/identity";

export type FinanceJournalStatus =
  | "draft"
  | "submitted"
  | "approved"
  | "posted"
  | "rejected";

export interface FinanceDashboardOverview {
  account_count: number;
  active_account_count: number;
  draft_journal_count: number;
  submitted_journal_count: number;
  approved_journal_count: number;
  posted_journal_count: number;
  posted_debit_total: string;
  posted_credit_total: string;
}

export interface FinanceDashboardRecentJournal {
  id: string;
  reference_no: string;
  journal_date: string;
  description: string;
  status: FinanceJournalStatus;
  total_debit: string;
  total_credit: string;
}

export interface FinanceDashboardData {
  overview: FinanceDashboardOverview;
  recent: FinanceDashboardRecentJournal[];
}

const EMPTY_OVERVIEW: FinanceDashboardOverview = {
  account_count: 0,
  active_account_count: 0,
  draft_journal_count: 0,
  submitted_journal_count: 0,
  approved_journal_count: 0,
  posted_journal_count: 0,
  posted_debit_total: "0",
  posted_credit_total: "0",
};

/**
 * Finance dashboard read model.
 *
 * The route remains responsible for resolving the signed-in identity. This
 * service repeats the permission check before issuing organization-scoped SQL,
 * keeping the data boundary explicit if the read model is reused elsewhere.
 */
export async function loadFinanceDashboard(
  identity: AppIdentity,
): Promise<FinanceDashboardData> {
  if (!can(identity, "finance:read")) {
    throw new Error("Finance dashboard access is not permitted.");
  }

  const sql = getV9Sql();
  const [overviewResult, recentResult] = await Promise.all([
    sql`
      SELECT
        (SELECT count(*)::int FROM v9.finance_accounts account
          WHERE account.organization_id = ${identity.organizationId}) AS account_count,
        (SELECT count(*)::int FROM v9.finance_accounts account
          WHERE account.organization_id = ${identity.organizationId}
            AND account.status = 'active') AS active_account_count,
        count(*) FILTER (WHERE status = 'draft')::int AS draft_journal_count,
        count(*) FILTER (WHERE status = 'submitted')::int AS submitted_journal_count,
        count(*) FILTER (WHERE status = 'approved')::int AS approved_journal_count,
        count(*) FILTER (WHERE status = 'posted')::int AS posted_journal_count,
        COALESCE(sum(total_debit) FILTER (WHERE status = 'posted'),0)::text AS posted_debit_total,
        COALESCE(sum(total_credit) FILTER (WHERE status = 'posted'),0)::text AS posted_credit_total
      FROM v9.finance_journals
      WHERE organization_id = ${identity.organizationId}
    `,
    sql`
      SELECT id::text AS id, reference_no, journal_date::text AS journal_date,
        description, status, total_debit::text AS total_debit, total_credit::text AS total_credit
      FROM v9.finance_journals
      WHERE organization_id = ${identity.organizationId}
      ORDER BY journal_date DESC, created_at DESC
      LIMIT 8
    `,
  ]);

  const overview =
    rowsFromResult<FinanceDashboardOverview>(overviewResult)[0] ?? EMPTY_OVERVIEW;
  const recent = rowsFromResult<FinanceDashboardRecentJournal>(recentResult);

  return { overview, recent };
}
