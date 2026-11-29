import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const read = (path) => readFileSync(resolve(root, path), "utf8");

const coreShell = read("src/components/core-shell.tsx");
const appShell = read("src/components/app-shell.tsx");
const appRegistry = read("src/config/apps.ts");
const fieldsRegistry = read("src/config/fields.ts");
const publicNavigation = read("src/config/navigation.ts");
const publicProfile = read("src/app/(public)/profil/page.tsx");
const fieldNavigation = read("src/config/field-nav.ts");
const launcher = read("src/app/app/(launcher)/page.tsx");
const pengurus = read("src/app/app/(area)/pengurus/page.tsx");
const sekretariat = read("src/app/app/(area)/sekretariat/page.tsx");
const sekretariatDashboardService = read("src/features/secretariat/server/dashboard.ts");
const financeDashboard = read("src/components/finance-dashboard-section.tsx");
const financeDashboardService = read("src/features/finance/server/dashboard.ts");
const financeJournal = read("src/components/finance-journal-section.tsx");
const financeLedger = read("src/components/finance-general-ledger-section.tsx");
const pos = read("src/app/app/(area)/pos/page.tsx");
const memberHome = read("src/app/app/(area)/anggota/page.tsx");
const memberService = read("src/lib/member-area.ts");
const fieldRoute = read("src/app/app/(area)/bidang/[field]/[section]/page.tsx");
const notificationPage = read("src/app/app/(launcher)/notifikasi/notifikasi-client.tsx");
const portal = read("src/app/portal/page.tsx");
const financeSettings = read("src/app/app/(area)/keuangan/pengaturan/page.tsx");

function check(condition, message) {
  assert.ok(condition, message);
  console.log(`✓ ${message}`);
}

// The active workspace shell must never mount the browser-only demo store.
check(
  !/@\/lib\/store|StoreProvider|useStore\(/.test(coreShell),
  "Active CoreShell does not mount or import browser demo operational state.",
);

// Navigation stays centralized and is filtered by server-resolved identity permissions.
check(
  appShell.includes('import { APPS, type AppKey } from "@/config/apps"') &&
    appShell.includes("canAccessApp(identity, candidate.key)") &&
    appShell.includes("canAccessAppHref(identity, item.href)"),
  "Application switcher and sidebar navigation use the central registry and permission filters.",
);

const requiredApps = [
  '"pengurus"',
  '"sekretariat"',
  '"keuangan"',
  '"organisasi"',
  '"pertanian"',
  '"pelatihan"',
  '"usaha"',
  '"anggota"',
  '"pos"',
  '"berkas"',
  '"studio"',
  '"portal"',
];
check(
  requiredApps.every((key) => appRegistry.includes(key)),
  "The central application registry contains the organization’s primary operational domains.",
);
check(
  publicProfile.includes("Aktif di aplikasi") &&
    publicProfile.includes("sampai ada data pengangkatan yang sah") &&
    publicProfile.includes("Sejarah organisasi"),
  "Public profile distinguishes technical registry status from formal appointments and approved history.",
);

check(
  !publicNavigation.includes("Sepuluh tahun tumbuh bersama") &&
    !publicNavigation.includes("Sembilan program prioritas") &&
    publicNavigation.includes("Riwayat pembentukan dan perkembangan yang tercatat secara resmi") &&
    publicNavigation.includes("Program dan kegiatan organisasi."),
  "Public navigation does not present unverified organizational history or program-count claims as facts.",
);

check(
  fieldsRegistry.includes('slug: "organisasi"') &&
    fieldsRegistry.includes('slug: "pertanian"') &&
    fieldsRegistry.includes('slug: "pelatihan"') &&
    fieldsRegistry.includes('slug: "usaha"') &&
    fieldNavigation.includes("export function fieldNav"),
  "Four field domains share one field registry and a common navigation builder.",
);

// The operational launcher must use server data rather than seeded demonstration records.
check(
  launcher.includes("getV9Sql()") &&
    launcher.includes("getIdentity()") &&
    ![
      "@/data/organization",
      "@/data/operations",
      "@/data/finance",
      "@/data/content",
      "useStore(",
    ].some((marker) => launcher.includes(marker)),
  "Application home reads permission-scoped operational data from the V9 server source.",
);

// These route pages are the active entry points; old client dashboard demos must not be reattached.
check(
  pengurus.includes('requireIdentity("organization:read")') &&
    pengurus.includes("getV9Sql()") &&
    !pengurus.includes("useStore(") &&
    !pengurus.includes("dashboard-client"),
  "Pengurus dashboard is server-backed and does not depend on the legacy demo dashboard.",
);
check(
  sekretariat.includes('requireIdentity("secretariat:read")') &&
    sekretariat.includes("loadSecretariatDashboard(identity)") &&
    !sekretariat.includes("@/lib/db") &&
    !sekretariat.includes("FROM v9.secretariat_") &&
    !sekretariat.includes("useStore(") &&
    !sekretariat.includes("dashboard-client") &&
    sekretariatDashboardService.includes("getV9Sql()") &&
    sekretariatDashboardService.includes('can(identity, "secretariat:read")') &&
    sekretariatDashboardService.includes("identity.organizationId"),
  "Secretariat dashboard delegates organization-scoped reads to a permission-checked server domain service.",
);

// Finance screens must resolve identity and query the V9 financial source.
check(
  financeDashboard.includes('requireIdentity("finance:read")') &&
    financeDashboard.includes("loadFinanceDashboard(identity)") &&
    !financeDashboard.includes("@/lib/db") &&
    !financeDashboard.includes("FROM v9.finance_journals") &&
    financeDashboardService.includes("getV9Sql()") &&
    financeDashboardService.includes('can(identity, "finance:read")') &&
    financeDashboardService.includes("identity.organizationId") &&
    financeJournal.includes("getV9Sql()") &&
    financeLedger.includes("getV9Sql()"),
  "Finance dashboard delegates its organization-scoped read model to a permission-checked server service; journal and ledger remain server-backed.",
);

// POS and member dashboards have explicit server-side identity boundaries.
check(
  pos.includes('requireIdentity("pos:sell")') && pos.includes("getV9Sql()"),
  "POS is gated by the cashier permission and loads operational order data from V9.",
);
check(
  memberHome.includes('requireIdentity("member:self")') &&
    memberHome.includes("loadMemberAreaData(identity)") &&
    memberService.includes("identity.organizationId"),
  "Member portal uses a dedicated server data service and self-scoped identity.",
);

// Field routes must preserve server authorization and use the shared field/domain registry.
check(
  fieldRoute.includes("requireIdentity(") &&
    fieldRoute.includes("FIELDS_BY_SLUG") &&
    fieldRoute.includes("FIELD_SECTION_KEYS") &&
    fieldRoute.includes("FieldBusinessOrdersSection"),
  "Field applications use the shared registry and role-scoped server route.",
);

// Incomplete capabilities must be communicated honestly rather than simulated locally.
check(
  notificationPage.includes("ComingSoonBadge") &&
    notificationPage.includes("Notifikasi operasional belum diaktifkan"),
  "Notification centre stays visibly locked until the server notification service is complete.",
);
check(
  portal.includes("requireRoles(") &&
    portal.includes("ComingSoonBadge") &&
    portal.includes("externalPortal"),
  "External data portal requires server role authorization and explicit feature gating.",
);
check(
  financeSettings.includes("ComingSoonBadge") &&
    financeSettings.includes("pendingControls"),
  "Unfinished advanced finance controls remain visibly identified as pending.",
);

console.log("\nOperational architecture boundary checks passed.");
