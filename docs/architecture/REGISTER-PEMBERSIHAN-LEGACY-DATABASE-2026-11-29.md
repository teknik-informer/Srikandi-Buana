# Register Pembersihan Legacy, Branch, Deployment, dan Database

Tanggal inventaris: 29 November 2026  
Baseline kode Production: `2b94f281ae834d23a8f618c28d002bcc5b65e0ea`  
Branch kerja: `rehab/operational-architecture-2026-11-29`

> Tujuan pembersihan adalah menghilangkan jalur dan kode yang benar-benar tidak digunakan Production. Nama lama atau umur file bukan bukti bahwa berkas aman dihapus. Register ini memisahkan bukti pemakaian, kandidat, dan dependensi yang belum selesai diverifikasi.

## 1. Kebijakan klasifikasi

| Status | Makna | Tindakan |
|---|---|---|
| `KEEP-PRODUCTION` | Dipakai pada jalur Production atau kontrak operasionalnya | Jangan hapus |
| `KEEP-HISTORY` | Histori migrasi, keputusan, audit, atau rollback | Simpan immutable |
| `LEGACY-CONNECTED` | Berisi pola lama/demo, tetapi masih memiliki consumer/referensi | Pisahkan dependensi dahulu |
| `CANDIDATE-REMOVE` | Tidak tampak pada jalur Production, tetapi harus lulus pemeriksaan referensi dan UAT | Hapus melalui PR terpisah |
| `HOLD-UNKNOWN` | Consumer, endpoint, atau kebutuhan pemulihan belum terpetakan | Jangan hapus |
| `QA-ONLY` | Hanya untuk uji/rehearsal keamanan atau migrasi | Jangan dipakai sebagai Production |

Penghapusan harus mengikuti tahapan: inventaris → dependency graph → backup/rollback → PR penghapusan → CI → Preview/UAT → release approval. Database branch yang mempunyai child tidak dapat dihapus dan branch parent tidak boleh dirusak.

## 2. Kandidat kode legacy pada snapshot Production

Pemeriksaan dilakukan terhadap tree commit Production, dengan 353 file tracked pada snapshot yang diaudit.

| Path | Bukti langsung | Status saat ini | Keputusan |
|---|---|---|---|
| `src/components/core-shell.tsx` | Shell aktif; tidak memasang browser demo StoreProvider | `KEEP-PRODUCTION` | Pertahankan |
| `src/components/app-shell.tsx` | Shell yang digunakan CoreShell Production | `KEEP-PRODUCTION` | Pertahankan |
| `src/lib/store.tsx` | Implementasi shared demo store; localStorage, seeded data, demo clock | `LEGACY-CONNECTED` | Jangan hapus sebelum semua consumer dipindahkan |
| `src/components/master-crud.tsx` | Mengimpor `useStore` dan `@/data/types` | `LEGACY-CONNECTED` | Telusuri apakah route aktif mengimpor komponen ini |
| `src/components/inventory-crud.tsx` | Mengimpor `useStore` dan `@/data/types` | `LEGACY-CONNECTED` | Telusuri apakah route aktif mengimpor komponen ini |
| `src/components/act.tsx` | File campuran: UI generik serta Toaster/DemoStateChip/ResetDemo yang memakai store | `LEGACY-CONNECTED` | Pecah komponen demo dari UI generik sebelum penghapusan |
| `src/lib/finance.ts` | Mengimpor jurnal/budget/COA statis dari `src/data` | `HOLD-UNKNOWN` | Periksa semua import caller; jangan campur dengan finance service server |
| `src/lib/ledger.ts` | Tipe dan perhitungan berasal dari data demo `src/data/types.ts` | `HOLD-UNKNOWN` | Periksa caller dan bedakan dari native finance/GL |
| `src/data/finance.ts`, `coa.ts`, `operations.ts`, `organization.ts` | Data seed yang dikonsumsi oleh store/komponen lama | `LEGACY-CONNECTED` | Kandidat setelah semua consumer diputus |
| `src/data/content.ts` | Berisi NEWS, GALLERY, FAQ, STUDIO_PAGES, MENU_DRAFT, DESIGN_PRESETS statis | `HOLD-UNKNOWN` | Konten publik aktif memakai layanan data V9; periksa caller Studio sebelum menghapus |
| `src/data/types.ts` | Dipakai oleh beberapa modul demo yang masih terlacak | `LEGACY-CONNECTED` | Jangan dihapus selama masih menjadi tipe consumer |
| `src/lib/site-settings.ts` | Mengimpor `DEFAULT_SITE_SETTINGS` dan `SiteSettings` dari store; menyimpan setting browser | `HOLD-UNKNOWN` | Audit apakah ada route/komponen aktif yang masih menggunakannya |

### Temuan penting tentang pembersihan kode

1. `CoreShell` Production tidak memasang `StoreProvider`, sehingga store demo bukan sumber data workspace operasional yang aktif.
2. Namun source tree masih memiliki komponen yang langsung mengimpor `useStore`, dan `site-settings.ts` mengimpor tipe/default dari store. Menghapus `src/lib/store.tsx` sekarang tanpa menata dependensi akan memutus build atau komponen terkait.
3. `src/components/act.tsx` mencampur kontrol UI generik dan kontrol demo. Tidak boleh dihapus seluruhnya tanpa memisahkan fungsi yang masih diperlukan.
4. Audit ini belum membuktikan seluruh route Production tidak mengimpor kandidat tersebut. Karena itu, kandidat belum dihapus.
5. Refaktor lanjutan perlu memisahkan schema/default type dari store demo, mengganti consumer yang masih diperlukan dengan layanan native, lalu menghapus komponen demo setelah import graph dan route coverage lulus.

## 3. Branch Git dan Preview deployment

| Branch/Deployment | Status | Tindakan |
|---|---|---|
| `feat/v9.2-production-integration` | Baseline Production | `KEEP-PRODUCTION` |
| `rehab/operational-architecture-2026-11-29` | PR #94, berbasis Production | `KEEP-WORKING` |
| `feat/issue-90-tenant-rls-qa-20261128` | QA tenant, 260 commit di depan Production, 61 file berubah | `QA-ONLY`; pertahankan sampai gerbang QA selesai |
| `arena/v9.2-preview` | Diverged: 6 ahead/710 behind, workspace demo | `CANDIDATE-REMOVE` setelah arsip/tag, PR reference, dan deployment consumer diperiksa |
| `integration/phase1-preview-2026-11-16` | Sejarah berbeda/tidak memiliki common ancestor dengan Production aktif | `HOLD-UNKNOWN`; pertahankan sebagai arsip sampai referensi PR/deployment diperiksa |
| `rehab/sop-spbe-sni-iso-2026-11-29` | Jalur dokumentasi/SOP terpisah | `KEEP-WORKING` sampai PR/issue terkait selesai |

Preview Arena lama memiliki deployment `dpl_djEHQTQM3xjwyq6tU3CLsu2z8FDb`; deployment QA tenant terbaru adalah `dpl_Ef2wbGtN8PK1JVto2z9rbqNrYxgm`. Keduanya tidak boleh dianggap sebagai Preview PR #94.

## 4. Inventaris branch database Neon

Project Neon: `holy-night-99324539`.

| Branch | ID | Parent | Status | Keputusan |
|---|---|---|---|---|
| `production` | `br-empty-hat-b4t6feq8` | — | Default/root | `KEEP-PRODUCTION` |
| `roles-activation-20261102` | `br-green-firefly-b4798dof` | production | Parent untuk enterprise V11 | `HOLD-UNKNOWN` |
| `srikandi-enterprise-v11-20261104` | `br-proud-union-b4lf7dic` | roles-activation | Leaf lama | `CANDIDATE-REMOVE` setelah mapping consumer |
| `srikandi-v12-migration-qa-20261106` | `br-rapid-hat-b4ootg4j` | production | Parent sanitized QA | `HOLD-UNKNOWN` |
| `srikandi-v12-sanitized-qa-20261106` | `br-mute-meadow-b4rhx1mn` | v12 migration QA | Parent phase1 rehearsal | `HOLD-UNKNOWN` |
| `phase1-integration-rehearsal-20261116` | `br-snowy-forest-b46i5pqx` | sanitized QA | QA schema dengan RLS/FORCE RLS | `QA-ONLY`; jangan hapus sebelum QA sign-off |
| `srikandi-v12-production-safety-copy-20261107` | `br-proud-mountain-b4iil876` | production | Safety copy | `KEEP-HISTORY` |
| `srikandi-production-safety-2026-11-10` | `br-round-bread-b43y0p1z` | production | Safety snapshot | `KEEP-HISTORY` sampai kebijakan retensi jelas |
| `srikandi-production-safety-copy-20261110` | `br-restless-cake-b46tsmvg` | production | Safety copy lain | `HOLD-UNKNOWN`; evaluasi duplikasi setelah recovery test |
| `v9.2-prod-data-rehearsal-20261127` | `br-shiny-mode-b45o8dci` | production | Rehearsal V9.2 terbaru | `HOLD-UNKNOWN`; jangan hapus sebelum Vercel endpoint mapping selesai |

### 4.1 Hasil katalog database (read-only)

Query dijalankan pada `neondb`, memakai role audit `neondb_owner`; query hanya membaca katalog PostgreSQL.

| Branch | Jumlah tabel `v9` | RLS aktif | FORCE RLS |
|---|---:|---:|---:|
| production | 63 | 0 | 0 |
| v9.2-prod-data-rehearsal | 64 | 0 | 0 |
| phase1-integration-rehearsal | 63 | 63 | 63 |
| v12-sanitized-qa | 0 | 0 | 0 |

Hasil berbeda karena snapshot branch berbeda. Role audit `neondb_owner` bukan bukti identitas runtime aplikasi. Environment Vercel diperiksa dengan `decrypt=false`; pemetaan setiap connection string ke branch Neon belum terbukti.

### 4.2 Kebijakan database

- Jangan pernah menghapus branch default/root `production`.
- Jangan menghapus branch parent selama masih memiliki child branch.
- Jangan menghapus safety copy tanpa retention policy, backup yang terbukti, dan recovery test.
- Jangan menghapus branch yang mungkin menjadi target Preview/QA sebelum mapping endpoint environment diselesaikan.
- Jangan menghapus schema, tabel, record, role, function, policy, migration ledger, atau menjalankan reset database sebagai bagian dari cleanup berkas.
- Migration `0001`–`0043` pada baseline Production adalah histori skema; jangan dihapus atau digabung ulang.
- Migration `0044`–`0049` dari jalur QA tenant harus tetap pada branch/PR QA sampai gerbang keamanan terselesaikan; jangan dipromosikan atau dihapus karena belum masuk Production.

## 5. Pekerjaan pembersihan berikutnya

1. Buat import graph lengkap untuk seluruh route Production dan entry points; setiap file calon hapus harus punya bukti zero consumer atau pengganti yang sudah lulus.
2. Pecah `act.tsx` menjadi UI generik dan demo-only.
3. Pisahkan tipe/default setting dari `src/lib/store.tsx`; pindahkan state situs ke sumber konfigurasi yang benar jika ternyata masih dipakai.
4. Verifikasi apakah `master-crud`, `inventory-crud`, `finance.ts`, `ledger.ts`, dan `src/data/*` masih memiliki caller aktif.
5. Tag/arsipkan `arena/v9.2-preview`, cek open PR dan deployment reference, baru hapus branch yang telah disetujui.
6. Hubungkan setiap Vercel Preview branch ke Neon endpoint yang benar melalui pemeriksaan aman tanpa menampilkan secret.
7. Tetapkan daftar database branch untuk dipertahankan sebagai rollback dan daftar leaf branch yang memang boleh dihapus. Jalankan cleanup satu per satu dan verifikasi recovery.

## 6. Catatan tindakan

Pada commit dokumentasi ini **tidak ada penghapusan** file, Git branch, deployment, database branch, schema, tabel, atau record. Ini disengaja: dependency map source dan pemetaan database endpoint belum cukup untuk menjamin penghapusan aman. Menghapus data atau jalur yang masih menjadi parent/safety source justru akan menambah risiko regresi yang sedang kita perbaiki.


## 7. Hasil pembersihan terkendali — 29 November 2026

Bagian ini menggantikan status kandidat pada snapshot audit sebelumnya untuk item yang sudah dihapus.

### 7.1 File yang telah dihapus dari branch rehabilitasi

| Path | Status akhir | Dasar |
|---|---|---|
| `src/app/app/(area)/pengurus/dashboard-client.tsx` | `REMOVED` | Route Pengurus Production menggunakan halaman server-side `page.tsx`; client demo tidak diimpor |
| `src/app/app/(area)/sekretariat/dashboard-client.tsx` | `REMOVED` | Route Sekretariat Production menggunakan halaman server-side |
| `src/app/app/(area)/sekretariat/dokumen/dokumen-client.tsx` | `REMOVED` | Route dokumen server-side; client lama hanya memakai store demo |
| `src/components/master-crud.tsx` | `REMOVED` | Hanya dikonsumsi oleh client dokumen lama |
| `src/components/inventory-crud.tsx` | `REMOVED` | Tidak ditemukan consumer route aktif; seluruh CRUD memakai browser demo store |
| `src/components/data-table.tsx` | `REMOVED` | Hanya dipakai oleh dua CRUD demo lama di atas |
| `src/lib/store.tsx` | `REMOVED` | Store localStorage/seed; tidak dipasang oleh CoreShell Production dan semua consumer legacy pada branch ini dihapus/diputus |
| `src/lib/site-settings.ts` | `REMOVED` | Bridge setting footer berbasis localStorage; jalur publik aktif memakai `public-site-settings.ts` dan `site-settings-schema.ts` |
| `src/lib/finance.ts` | `REMOVED` | Kalkulator berbasis jurnal seed; tidak dikonsumsi route Finance server |
| `src/lib/ledger.ts` | `REMOVED` | Tidak ada consumer pada source route aktif |
| `src/data/coa.ts` | `MOVED` | Konfigurasi COA yang masih dipakai server action dipindah ke `src/features/finance/chart-of-accounts.ts` |
| `src/data/types.ts` | `REPLACED` | Tipe Account yang dibutuhkan COA dipindah ke `src/features/finance/types.ts`; tipe seed lain tidak lagi dibutuhkan |
| `src/data/content.ts` | `REMOVED` | Data publik seed lama tidak dipakai jalur halaman publik aktif |
| `src/data/finance.ts` | `REMOVED` | Data jurnal/anggaran contoh tidak menjadi sumber Finance server |
| `src/data/operations.ts` | `REMOVED` | Dataset operasi contoh lama tidak dipakai modul operasional V9 |
| `src/data/organization.ts` | `REMOVED` | Dataset keanggotaan/surat/rapat contoh tidak dipakai route server aktif |
| `scripts/check-finance.ts` | `REMOVED` | Pemeriksaan lama membaca jurnal/statement contoh dan tidak terdaftar dalam scripts quality gate |

### 7.2 Kode bersama yang dipertahankan

`src/components/act.tsx` tetap dipakai oleh client operasional untuk tombol, modal, field, input, pencarian, filter, dan empty state. Komponen demo `Toaster`, `DemoStateChip`, `ResetDemo` dan import store telah dilepas; kontrol bersama sekarang tidak membawa state operasional browser.

Chart of Accounts dipertahankan sebagai konfigurasi domain Finance di `src/features/finance/chart-of-accounts.ts`. Perubahan import server action Finance telah dibuat untuk memakai path baru. Tidak ada penghapusan konfigurasi akun aktif tersebut.

### 7.3 Neon branch yang telah dihapus

| Branch | ID | Status |
|---|---|---|
| `srikandi-enterprise-v11-20261104` | `br-proud-union-b4lf7dic` | Delete berhasil; tidak lagi muncul dalam inventory branch |
| `roles-activation-20261102` | `br-green-firefly-b4798dof` | Delete berhasil setelah child dihapus; tidak lagi muncul dalam inventory branch |

Keduanya bukan default/root, bukan Production, tidak menjadi target Vercel `V9_DATABASE_URL` yang diaudit, dan tidak memiliki child saat dihapus.

### 7.4 Sumber database yang masih dipertahankan

1. `production` — data operasional aktif; tidak disentuh.
2. `phase1-integration-rehearsal-20261116` dan ancestor-nya — QA chain yang dipakai konfigurasi Preview V9.2/tenant.
3. `v9.2-prod-data-rehearsal-20261127` — Preview profile/content.
4. Tiga safety branches — tetap disimpan sebagai salinan pemulihan; belum ada retention/recovery approval untuk menghapusnya.

### 7.5 Pembersihan administratif yang belum dapat dilakukan melalui konektor

- Git branch `arena/v9.2-preview` masih ada; tidak tersedia aksi delete Git ref pada konektor GitHub yang aktif.
- Empat deployment historis Arena masih tercatat di Vercel; tidak tersedia aksi delete deployment pada konektor Vercel yang aktif.
- Status ini tidak mengubah domain alias Production dan tidak menjadikan branch/deployment tersebut sumber UAT. Hapus melalui pengelolaan GitHub/Vercel secara langsung apabila pemilik repo menghendaki penghapusan administratif.

### 7.6 CI setelah cleanup

Cleanup code commit: `7e141ba87affc6356f787b8032272301564480d8`. Import COA telah diperbarui pada commit `7500d2b271d119f1588916de50feb3df488f37de`. Workflow `V9.2 quality gate` pada exact head `2f4fb98a5822593a095bbd75b3f9de06aacf7a8d` telah **success** pada run [46251976102](https://github.com/teknik-informer/Srikandi-Buana/actions/runs/46251976102). Organization reporting regression checks, core workspace shell contract checks, TypeScript validation, dan Next.js production build seluruhnya lulus. Preview dan browser UAT masih pending.

Tidak ada perubahan ke Production data, schema, accounts, roles, runtime secrets, environment variables, domain, deployment alias, atau release.
