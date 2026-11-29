# Changelog

Semua catatan di bawah merupakan perubahan repository yang dapat ditelusuri. Status `Unreleased` berarti belum digabungkan atau dipromosikan ke Production.

## [Unreleased] — 2026-11-29

### Added
- README proyek yang mengikuti baseline Production V9.2 dan menjelaskan model satu platform dengan beberapa aplikasi kerja mandiri yang terintegrasi.
- Changelog sebagai register perubahan berurutan.
- Addendum audit yang membedakan sumber Preview, branch Git, deployment Vercel, dan snapshot database Neon.
- Register pembersihan legacy dan database dengan status perlindungan, kandidat, serta prasyarat penghapusan.

### Verified
- Domain Production dilayani deployment `dpl_dhE3PRt4Xx8BhHf9pTUAJfdVB6fV`, branch `feat/v9.2-production-integration`, commit `2b94f281ae834d23a8f618c28d002bcc5b65e0ea`.
- Preview lama `arena/v9.2-preview` berbeda jalur dari Production dan masih memuat workspace demo; tidak valid untuk UAT terhadap Production.
- Preview QA tenant `feat/issue-90-tenant-rls-qa-20261128` mempunyai ruang lingkup perubahan luas dan bukan Preview khusus rehabilitasi tampilan.
- PR #94 berbasis langsung pada commit Production, tetapi belum memiliki deployment Preview sendiri saat audit.
- Snapshot Neon yang berbeda menghasilkan jumlah tabel/status RLS berbeda. Setiap hasil kini dicatat per branch, bukan disatukan menjadi satu angka umum.
- Dashboard Sekretariat dan Keuangan telah mempunyai service read-model pada branch rehabilitasi.

### Cleanup executed on rehabilitation branch
- Removed disconnected browser-demo/localStorage operational store `src/lib/store.tsx` and the retired seed-data modules that only fed that store and the legacy dashboards.
- Removed obsolete, unmounted Pengurus/Sekretariat dashboard clients, the legacy Secretariat document client, CRUD components tied to the demo store, and the unused browser-local site-settings bridge.
- Removed the disconnected finance/ledger demo calculators and the standalone seeded finance checker. The live Chart of Accounts was retained and moved under `src/features/finance/`.
- Simplified shared `act.tsx` interaction primitives so active forms/search controls no longer import demo store hooks or expose demo reset/toast state.
- Updated the core-shell quality contract to guard against reintroducing the retired legacy modules.
- Deleted Neon branch `srikandi-enterprise-v11-20261104` (`br-proud-union-b4lf7dic`) and its now-childless parent `roles-activation-20261102` (`br-green-firefly-b4798dof`). Both disappeared from the active and include-deleted branch inventory after the delete operations.
- No Production code, operational records, accounts, roles, sessions, Production schema/migrations, secrets, environment variables, domain aliases, or Production deployments were changed.
- Neon Production, active QA/rehearsal branches, and all production safety-copy branches were retained.
- The old Git branch `arena/v9.2-preview` and its historical Vercel deployment records remain pending manual cleanup because the connected GitHub/Vercel actions do not expose branch/deployment deletion; they do not serve the Production domain.

### Pending
- Deployment Preview khusus PR #94 dari exact Production baseline dengan database QA terisolasi.
- UAT browser/responsive untuk seluruh aplikasi dan persona yang tersedia.
- Pemetaan lengkap referensi import untuk setiap kandidat legacy sebelum penghapusan file.
- Pemetaan aman Vercel environment/deployment ke endpoint Neon tanpa membuka secret.
- Keputusan retensi untuk safety copy dan branch database lama sebelum penghapusan.
- Capability gap matrix lengkap pada Issue #66 dan gerbang isolasi tenant pada Issue #90.

## Aturan pencatatan

- Satu entry mencatat perubahan aktual, bukan pekerjaan yang baru direncanakan.
- Build `READY` atau CI sukses tidak sama dengan UAT lulus.
- Penghapusan file/database harus memiliki bukti tidak ada consumer aktif, referensi deployment, relasi parent/child, atau kebutuhan pemulihan.
- Setiap perubahan Production dicatat di entry tersendiri beserta commit, deployment, migrasi (jika ada), UAT, persetujuan, dan rollback point.


### Validation status after cleanup
- Cleanup commit: `7e141ba87affc6356f787b8032272301564480d8`.
- Finance action import correction: `7500d2b271d119f1588916de50feb3df488f37de`.
- `V9.2 quality gate` exact-head run [46251976102](https://github.com/teknik-informer/Srikandi-Buana/actions/runs/46251976102) on `2f4fb98a5822593a095bbd75b3f9de06aacf7a8d`: **success**. Organization reporting regression checks, core workspace shell contract checks, TypeScript validation, and Next.js production build all passed.
- Preview deployment and authenticated browser UAT remain pending.


## 2026-11-29 — Authenticated UAT preparation

### Added
- Provisioned six synthetic, non-production test identities in isolated Neon Preview only: chair, secretary, treasurer, field coordinator (Usaha unit scope), cashier, and member.
- Created matching synthetic people and active memberships plus role assignments; accounts use reserved `.test` email addresses.
- Verified generated password hashes using the same scrypt parameters as the application and verified account activation, email-verification state, organization binding, membership state, and expected role scope in Preview.

### Safety
- No Production users, memberships, role assignments, sessions, transactions, schema, secrets, aliases, or deployments were changed.
- Credentials are not committed to repository files. They are handed over separately for temporary UAT use and must be rotated/changed after first sign-in.
- Authenticated browser login and end-to-end workflow UAT remain pending; account provisioning must not be represented as full UAT completion.
