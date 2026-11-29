# Addendum Audit Provenance Preview, Production, dan Database

Tanggal pemeriksaan: 29 November 2026  
Repository: `teknik-informer/Srikandi-Buana`  
Proyek Vercel: `admin-dashboard`  
Proyek Neon: `holy-night-99324539`

> Addendum ini memperbarui konteks operasional dan melengkapi peta arsitektur. Hasil database selalu dikaitkan dengan branch Neon tertentu. Nilai environment variable/connection string tidak dibaca atau dicatat.

## 1. Baseline Production yang terverifikasi

| Item | Nilai |
|---|---|
| Domain | `srikandibuana.vercel.app` |
| Vercel deployment | `dpl_dhE3PRt4Xx8BhHf9pTUAJfdVB6fV` |
| Git branch | `feat/v9.2-production-integration` |
| Commit | `2b94f281ae834d23a8f618c28d002bcc5b65e0ea` |
| Target | Production |
| Status | READY |

Ini adalah baseline kode yang harus dilindungi. Status READY menyatakan deployment selesai, bukan bahwa seluruh fitur telah lulus UAT.

## 2. Preview yang pernah dipakai tidak setara

### 2.1 Arena V9.2 lama

- Deployment: `dpl_djEHQTQM3xjwyq6tU3CLsu2z8FDb`.
- URL: `https://admin-dashboard-hgtxm4q3k-teknik-informer.vercel.app`.
- Branch/commit: `arena/v9.2-preview` / `d997eec0a42227da2f25c801dce1a6108e8db68e`.
- Compare terhadap Production: diverged; 6 commit ahead, 710 behind, merge base `ac5c24041dced147ab2589174c8e9df8e809f767`, 104 file berbeda.
- Source `src/components/core-shell.tsx` pada Arena memasang `StoreProvider`, `useStore`, `DEMO_ACCOUNTS`, seed notices, toaster, dan status bar demo.
- Source `src/components/app-shell.tsx` pada Arena masih memuat `switchContext`, `SEED_MEMBERS`, dan jam demo.
- Production `CoreShell` tidak memasang browser demo store pada workspace aktif.

**Keputusan:** Preview Arena adalah referensi lama, bukan cerminan Production. Jangan gunakan untuk UAT atau menilai hasil rehabilitasi.

### 2.2 Preview QA tenant terbaru

- Deployment terakhir yang ditemukan: `dpl_Ef2wbGtN8PK1JVto2z9rbqNrYxgm`.
- URL: `https://admin-dashboard-hngqf9hhz-teknik-informer.vercel.app`.
- Branch/commit: `feat/issue-90-tenant-rls-qa-20261128` / `6d4fa721fa5a92565c37060d258344a2152f5174`.
- Compare terhadap Production: 260 commit ahead, 61 file berubah, sekitar 10.750 additions dan 1.052 deletions.
- Perubahan meliputi migration, database helper, session/auth, surat, finance, order, halaman publik, CSS, dan test.

**Keputusan:** ini adalah jalur QA keamanan/tenant dan bukan Preview untuk perubahan visual kecil.

### 2.3 Branch rehabilitasi PR #94

- PR: [#94](https://github.com/teknik-informer/Srikandi-Buana/pull/94).
- Base: `feat/v9.2-production-integration`, SHA `2b94f281ae834d23a8f618c28d002bcc5b65e0ea`.
- Head pada pemeriksaan awal: `2cb5ac1bfc9f40d7b5af434af694138f084760b9`.
- Branch: `rehab/operational-architecture-2026-11-29`.
- 18 commit ahead, 0 behind; 9 file berubah pada compare kode sebelum dokumentasi tambahan.
- Tidak ditemukan deployment Vercel untuk branch ini pada saat audit.

**Keputusan:** PR #94 mempunyai ancestry yang tepat untuk rehabilitasi, tetapi belum mempunyai Preview sendiri dan belum lulus UAT browser.

## 3. Environment Vercel dan pemisahan database

Metadata environment Vercel menunjukkan adanya variabel seperti `V9_DATABASE_URL`, `V9_HASH_PEPPER`, dan `PREVIEW_DATABASE_URL`, termasuk sebagian konfigurasi Preview yang dibatasi untuk Git branch tertentu. Pembacaan dilakukan dengan `decrypt=false`; nilai rahasia tidak dibuka atau disalin.

Metadata tersebut belum cukup untuk membuktikan endpoint Neon mana yang digunakan setiap deployment. Pengaitan deployment → environment → endpoint Neon harus dibuktikan melalui probe runtime aman atau konfigurasi referensi yang tidak mengekspos credential.

**Larangan:** jangan mengatasi kegagalan Preview dengan menyalin `DATABASE_URL` Production atau menggunakan branch Production sebagai database Preview.

## 4. Snapshot database Neon yang dibaca

Seluruh query di bawah hanya membaca katalog PostgreSQL. Kolom `audit_role` adalah role yang menjalankan pemeriksaan katalog, bukan bukti identitas role aplikasi runtime.

| Branch Neon | ID | Tabel schema `v9` | RLS aktif | FORCE RLS | Interpretasi |
|---|---|---:|---:|---:|---|
| `production` | `br-empty-hat-b4t6feq8` | 63 | 0 | 0 | Branch root/default; lindungi |
| `v9.2-prod-data-rehearsal-20261127` | `br-shiny-mode-b45o8dci` | 64 | 0 | 0 | Rehearsal turunan Production; endpoint consumer belum dipastikan |
| `phase1-integration-rehearsal-20261116` | `br-snowy-forest-b46i5pqx` | 63 | 63 | 63 | Rehearsal integrasi dengan RLS/ FORCE RLS; QA, bukan bukti Production |
| `srikandi-v12-sanitized-qa-20261106` | `br-mute-meadow-b4rhx1mn` | 0 | 0 | 0 | Branch induk sanitized QA; menjadi parent branch lain |

Semua pemeriksaan di atas berjalan pada database `neondb` dan mengembalikan `current_user = neondb_owner`. Karena itu, hasil ini **tidak membuktikan principal runtime Vercel**. Perbedaan 63 dan 64 tabel adalah perbedaan snapshot/branch dan tidak boleh digabung menjadi satu statistik tanpa menyebut branch.

### Pohon relasi branch Neon

Relasi yang tercatat:

```text
production
├── roles-activation-20261102
│   └── srikandi-enterprise-v11-20261104
├── srikandi-v12-migration-qa-20261106
│   └── srikandi-v12-sanitized-qa-20261106
│       └── phase1-integration-rehearsal-20261116
├── srikandi-v12-production-safety-copy-20261107
├── srikandi-production-safety-2026-11-10
├── srikandi-production-safety-copy-20261110
└── v9.2-prod-data-rehearsal-20261127
```

Branch parent tidak dapat dihapus selama masih memiliki child branch. Safety copy juga tidak boleh dihapus hanya karena tidak menjadi endpoint aplikasi.

## 5. Keputusan untuk Preview yang benar

1. Bangun Preview rehabilitasi dari exact Production SHA yang dicatat pada baseline.
2. Gunakan database QA terisolasi dan buktikan pemetaan endpoint tanpa mengungkap connection string.
3. Samakan konfigurasi publik yang aman (tema, banner, profil dan feature flags) melalui fixture/seed QA yang disetujui, bukan dengan menyalin transaksi atau data pribadi Production.
4. Catat deployment ID, commit SHA, branch, target environment, database branch ID yang telah dibuktikan, serta hasil UAT.
5. Jangan mempromosikan Preview lain hanya karena statusnya READY.

## 6. Status pekerjaan

| Pekerjaan | Status |
|---|---|
| Identifikasi Production deployment dan commit | Terverifikasi |
| Identifikasi Preview Arena lama dan demo store | Terverifikasi |
| Identifikasi Preview QA tenant dan luas diff | Terverifikasi |
| Identifikasi ancestry PR #94 terhadap Production | Terverifikasi |
| Preview khusus PR #94 | Belum tersedia |
| UAT browser pada Preview terisolasi | Belum dilakukan |
| Pemetaan Vercel deployment ke endpoint Neon tanpa membuka secret | Belum selesai |
| Penghapusan branch/file/database legacy | Belum dilakukan; menunggu dependency & retention proof |

## 7. Batas kesimpulan

Audit ini tidak menyatakan bahwa data Production bocor, tidak menyatakan bahwa seluruh route/CRUD Production sempurna, dan tidak menyatakan database mana yang digunakan runtime sampai pemetaan endpoint dibuktikan. Dokumen ini adalah catatan teknis audit, bukan persetujuan perubahan Production.


## 8. Cleanup database tambahan — 29 November 2026

Dua branch lama yang tidak terhubung ke Vercel V9 Preview/Production yang terdaftar telah dihapus berurutan:

| Branch yang dihapus | ID | Alasan |
|---|---|---|
| `srikandi-enterprise-v11-20261104` | `br-proud-union-b4lf7dic` | Leaf branch lama, bukan default/Production, tidak memiliki child, tidak ditemukan sebagai target `V9_DATABASE_URL`, dan tidak memiliki penulisan baru pada metadata branch |
| `roles-activation-20261102` | `br-green-firefly-b4798dof` | Branch parent lama; dihapus setelah leaf di atas dihapus sehingga tidak lagi memiliki child; bukan default/Production dan tidak ditemukan pada pemetaan Preview saat ini |

Kedua ID tidak lagi muncul pada inventory Neon aktif maupun hasil `include_deleted=true` setelah operasi penghapusan.

### Branch yang dipertahankan setelah cleanup

| Branch | ID | Alasan |
|---|---|---|
| `production` | `br-empty-hat-b4t6feq8` | Default/root; Production aktif |
| `srikandi-v12-migration-qa-20261106` | `br-rapid-hat-b4ootg4j` | Parent chain untuk QA integrasi |
| `srikandi-v12-sanitized-qa-20261106` | `br-mute-meadow-b4rhx1mn` | Parent bagi rehearsal yang dipakai Preview |
| `phase1-integration-rehearsal-20261116` | `br-snowy-forest-b46i5pqx` | Target database Preview V9.2/tenant QA |
| `v9.2-prod-data-rehearsal-20261127` | `br-shiny-mode-b45o8dci` | Target database Preview profile/content studio |
| `srikandi-v12-production-safety-copy-20261107` | `br-proud-mountain-b4iil876` | Safety copy; retensi tetap dipertahankan |
| `srikandi-production-safety-2026-11-10` | `br-round-bread-b43y0p1z` | Safety copy; retensi tetap dipertahankan |
| `srikandi-production-safety-copy-20261110` | `br-restless-cake-b46tsmvg` | Safety copy; retensi tetap dipertahankan |

Snapshot katalog Production dan QA tidak diubah. Penghapusan branch lama tidak menjalankan SQL pada Production.

### Catatan batas penghapusan Git/Vercel

Branch GitHub `arena/v9.2-preview` dan deployment Preview historisnya masih tercatat. Aksi GitHub yang tersedia pada koneksi ini tidak menyediakan penghapusan Git ref, dan aksi Vercel yang tersedia tidak menyediakan penghapusan deployment. Keduanya tidak menjadi alias domain Production dan tidak digunakan sebagai Preview rehabilitasi. Penghapusan administratif tersebut masih perlu dilakukan melalui kontrol repository/Vercel secara langsung.
