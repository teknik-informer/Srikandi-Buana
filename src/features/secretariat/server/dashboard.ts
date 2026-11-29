import "server-only";

import { getV9Sql, rowsFromResult } from "@/lib/db";
import { can, type AppIdentity } from "@/lib/identity";

export interface SecretariatDashboardOverview {
  inbound_pending_count: number;
  final_document_count: number;
  public_document_count: number;
  draft_document_count: number;
  upcoming_meeting_count: number;
}

export interface SecretariatDashboardLetter {
  id: string;
  reference_no: string;
  number: string | null;
  subject: string;
  counterpart: string;
  letter_date: string;
  status: "baru" | "diproses" | "selesai";
  assignee_label: string;
}

export interface SecretariatDashboardMeeting {
  id: string;
  reference_no: string;
  title: string;
  meeting_type: "pengurus" | "bidang" | "anggota";
  meeting_date: string;
  time_label: string | null;
  location: string | null;
  minutes_status: "draft" | "final" | null;
  attendance_count: number;
}

export interface SecretariatDashboardDocument {
  id: string;
  reference_no: string;
  title: string;
  category: string;
  document_date: string;
  visibility: "publik" | "internal" | "terbatas";
  status: "draft" | "final" | "arsip";
}

export interface SecretariatDashboardData {
  overview: SecretariatDashboardOverview | null;
  letters: SecretariatDashboardLetter[];
  meetings: SecretariatDashboardMeeting[];
  documents: SecretariatDashboardDocument[];
}

/**
 * Read model for the Secretariat workspace.
 *
 * Authorization is checked here as well as by the route layout. All database
 * reads are scoped to the organization derived from the authenticated server
 * identity. The view layer handles unavailable/empty states and user actions.
 */
export async function loadSecretariatDashboard(
  identity: AppIdentity,
): Promise<SecretariatDashboardData> {
  if (!can(identity, "secretariat:read")) {
    throw new Error("Secretariat dashboard access is not permitted.");
  }

  const sql = getV9Sql();
  const [overviewResult, lettersResult, meetingsResult, documentsResult] =
    await Promise.all([
      sql`
        SELECT
          (
            SELECT count(*)::int
            FROM v9.secretariat_letters
            WHERE organization_id = ${identity.organizationId}
              AND direction = 'masuk'
              AND status <> 'selesai'
          ) AS inbound_pending_count,
          (
            SELECT count(*)::int
            FROM v9.secretariat_documents
            WHERE organization_id = ${identity.organizationId}
              AND status = 'final'
          ) AS final_document_count,
          (
            SELECT count(*)::int
            FROM v9.secretariat_documents
            WHERE organization_id = ${identity.organizationId}
              AND status = 'final'
              AND visibility = 'publik'
          ) AS public_document_count,
          (
            SELECT count(*)::int
            FROM v9.secretariat_documents
            WHERE organization_id = ${identity.organizationId}
              AND status = 'draft'
          ) AS draft_document_count,
          (
            SELECT count(*)::int
            FROM v9.secretariat_meetings
            WHERE organization_id = ${identity.organizationId}
              AND status = 'scheduled'
              AND meeting_date >= (now() AT TIME ZONE 'Asia/Jakarta')::date
              AND meeting_date <= (now() AT TIME ZONE 'Asia/Jakarta')::date + 7
          ) AS upcoming_meeting_count
      `,
      sql`
        SELECT
          id::text AS id,
          reference_no,
          number,
          subject,
          counterpart,
          letter_date::text AS letter_date,
          status,
          assignee_label
        FROM v9.secretariat_letters
        WHERE organization_id = ${identity.organizationId}
          AND direction = 'masuk'
        ORDER BY letter_date DESC, created_at DESC
        LIMIT 6
      `,
      sql`
        SELECT
          meeting.id::text AS id,
          meeting.reference_no,
          meeting.title,
          meeting.meeting_type,
          meeting.meeting_date::text AS meeting_date,
          meeting.time_label,
          meeting.location,
          latest_minutes.status AS minutes_status,
          COALESCE(attendance.hadir_count, 0)::int AS attendance_count
        FROM v9.secretariat_meetings AS meeting
        LEFT JOIN LATERAL (
          SELECT minutes.status
          FROM v9.secretariat_minutes AS minutes
          WHERE minutes.meeting_id = meeting.id
          ORDER BY minutes.revision_no DESC
          LIMIT 1
        ) AS latest_minutes ON true
        LEFT JOIN LATERAL (
          SELECT count(*) FILTER (WHERE attendee.attendance_status = 'hadir') AS hadir_count
          FROM v9.secretariat_meeting_attendance AS attendee
          WHERE attendee.meeting_id = meeting.id
        ) AS attendance ON true
        WHERE meeting.organization_id = ${identity.organizationId}
          AND meeting.status = 'scheduled'
          AND meeting.meeting_date >= (now() AT TIME ZONE 'Asia/Jakarta')::date
        ORDER BY meeting.meeting_date ASC, meeting.created_at ASC
        LIMIT 5
      `,
      sql`
        SELECT
          id::text AS id,
          reference_no,
          title,
          category,
          document_date::text AS document_date,
          visibility,
          status
        FROM v9.secretariat_documents
        WHERE organization_id = ${identity.organizationId}
          AND status <> 'arsip'
        ORDER BY document_date DESC, created_at DESC
        LIMIT 5
      `,
    ]);

  return {
    overview:
      rowsFromResult<SecretariatDashboardOverview>(overviewResult)[0] ?? null,
    letters: rowsFromResult<SecretariatDashboardLetter>(lettersResult),
    meetings: rowsFromResult<SecretariatDashboardMeeting>(meetingsResult),
    documents: rowsFromResult<SecretariatDashboardDocument>(documentsResult),
  };
}
