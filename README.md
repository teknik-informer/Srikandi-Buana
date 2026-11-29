# Srikandi Buana — Sistem Administrasi Organisasi Terintegrasi

> **Status dokumentasi:** pembaruan rehabilitasi, 29 November 2026. Dokumen ini berada pada branch rehabilitasi dan belum menjadi dokumentasi rilis Production.

Srikandi Buana dibangun sebagai satu platform organisasi yang terdiri dari beberapa aplikasi kerja mandiri. Setiap aplikasi mempunyai dashboard, navigasi, data operasional, dan alur CRUD sesuai domainnya; seluruhnya berbagi identitas, hak akses, data induk, dokumen, persetujuan, audit, dan layanan integrasi.

## Baseline dan jalur rilis

| Komponen | Nilai yang diverifikasi |
|---|---|
| Situs Production | https://srikandibuana.vercel.app |
| Proyek Vercel | `admin-dashboard` |
| Branch Production | `feat/v9.2-production-integration` |
| Commit Production | `2b94f281ae834d23a8f618c28d002bcc5b65e0ea` |
| Deployment Production | `dpl_dhE3PRt4Xx8BhHf9pTUAJfdVB6fV` |
| Status deployment | `READY` |
| Jalur rehabilitasi | `rehab/operational-architecture-2026-11-29` |
| Pull Request | [#94 — Operational architecture rehabilitation](https://github.com/teknik-informer/Srikandi-Buana/pull/94) |

**Aturan perlindungan:** branch Production dan domain aktif adalah baseline yang harus dipertahankan. Perubahan rehabilitasi dikerjakan di branch terpisah dan tidak boleh dipromosikan sebelum CI exact-head, Preview terisolasi, UAT sesuai role, dan persetujuan rilis selesai.

## Aplikasi dalam satu ekosistem

Registri aplikasi mencakup:

1. Beranda Aplikasi dan Dashboard Pengurus.
2. Sekretariat.
3. Keuangan & Akuntansi.
4. Organisasi & Keanggotaan.
5. Pertanian & Produksi.
6. Pemberdayaan & Pelatihan.
7. Usaha & Kemitraan.
8. Portal Anggota.
9. POS.
10. Pusat Berkas.
11. Studio Pengelola.
12. Portal Eksternal.

Dashboard ditentukan oleh fungsi kerja aplikasi. Role dan permission menentukan apa yang boleh dilakukan pengguna pada tiap aplikasi; role bukan alasan untuk membatasi setiap orang hanya pada satu dashboard.

## Arsitektur teknis aktif

- **Frontend dan server:** Next.js 16.4.6, React 19.2, TypeScript strict, Tailwind CSS 4.
- **Hosting dan deployment:** Vercel.
- **Database:** Neon PostgreSQL, schema operasional V9.
- **Object storage:** Cloudinary untuk file.
- **Identitas:** sesi opaque pada cookie aman; hash token sesi disimpan di database.
- **Otorisasi:** pemeriksaan permission dan organization scope dilakukan di server.
- **Data:** query dan mutasi operasional menggunakan layanan server/domain; browser bukan sumber kebenaran untuk transaksi organisasi.

### Struktur kode yang sedang dipakai

- `src/app/` — route, layout, metadata, halaman publik dan area aplikasi.
- `src/components/` — shell, komponen UI dan komponen domain.
- `src/config/` — registri aplikasi, bidang, navigasi dan konfigurasi.
- `src/features/` — layanan domain/server yang sedang dinormalisasi bertahap.
- `src/lib/` — helper lintas-domain, sesi, database, file, pencarian dan konfigurasi.
- `db/migrations/` — histori perubahan skema database.
- `scripts/` — pemeriksaan kontrak, regresi dan quality gate.
- `docs/` — arsitektur, audit, standar, keputusan teknis dan catatan rilis.

Refaktor tidak dilakukan dengan memindahkan semua file sekaligus. Domain yang sudah berjalan dipertahankan sampai pengganti mempunyai kontrak, tes regresi, dan bukti UAT.

## Status Preview — penting

Tidak semua URL Preview yang pernah dibuat merupakan cerminan Production.

- `arena/v9.2-preview` adalah workspace referensi lama. Pemeriksaan Git menemukan branch ini diverged dari Production, 6 commit ahead dan 710 commit behind. `CoreShell` lamanya mem-mount demo store, seeded data, dan demo identity. Preview tersebut **bukan** jalur UAT Production.
- `feat/issue-90-tenant-rls-qa-20261128` adalah jalur QA keamanan dengan perubahan yang luas; jangan gunakan sebagai Preview untuk perapian UI kecil.
- `rehab/operational-architecture-2026-11-29` berbasis langsung pada commit Production, tetapi belum mempunyai deployment Preview tersendiri pada saat pembaruan ini.

Preview rehabilitasi harus dibangun dari baseline Production yang tepat, memakai database QA terisolasi, dan konfigurasi publik yang sesuai. Jangan mengalihkan koneksi Preview ke database Production.

## Fitur yang belum boleh dianggap selesai

Status halaman/menu bukan bukti fungsi sudah tersedia. Beberapa kapabilitas masih dibatasi, antara lain notifikasi personal penuh, sharing dataset Portal Eksternal, Dashboard Builder dinamis, rekonsiliasi bank, sub-ledger piutang/utang, dan posting otomatis POS ke jurnal. Periksa peta arsitektur dan capability gap issue sebelum menyatakan fitur selesai.

## Quality gate

Jalankan dari root proyek setelah dependensi dipasang:

```bash
npm ci
npm run test:organization-reporting
npm run test:core-shell-contract
npm run typecheck
npm run build
```

Build atau status Vercel `READY` saja tidak membuktikan UAT. Untuk perubahan UI/operasional, verifikasi juga role, route, create/edit/archive, persistensi setelah reload, integrasi, tampilan responsive, error state, dan audit.

## Aturan pemeliharaan dan pembersihan

1. Jangan hapus komponen hanya karena namanya lama atau tidak dipakai oleh satu layout. Periksa seluruh import, route, server action, test, migration, dan artefak deployment.
2. Jangan menghapus histori `db/migrations`; file migrasi adalah catatan urutan dan rekonstruksi skema.
3. Jangan hapus branch/database yang merupakan parent bagi branch lain, sumber Preview, safety copy, atau koneksi yang belum dipetakan.
4. Bersihkan kandidat legacy hanya setelah dependency map, referensi deployment, backup/restore plan, dan regression test membuktikan aman.
5. Jangan menjalankan SQL destruktif, menghapus data, mengubah secret/environment, mengubah alias, atau mempromosikan Production sebagai bagian dari dokumentasi.

## Sumber kendali pekerjaan

- [Issue #59 — jalur pemulihan dan perlindungan Production](https://github.com/teknik-informer/Srikandi-Buana/issues/59)
- [Issue #66 — capability gap matrix dan roadmap](https://github.com/teknik-informer/Srikandi-Buana/issues/66)
- [Issue #90 — isolasi tenant pada PostgreSQL](https://github.com/teknik-informer/Srikandi-Buana/issues/90)
- [PR #94 — rehabilitasi arsitektur operasional](https://github.com/teknik-informer/Srikandi-Buana/pull/94)
- [Peta arsitektur rehabilitasi](docs/architecture/PETA-ARSITEKTUR-REHABILITASI-OPERASIONAL-2026-11-29.md)
- [Addendum audit Preview dan database](docs/architecture/ADDENDUM-PREVIEW-DATABASE-2026-11-29.md)
- [Register cleanup legacy dan database](docs/architecture/REGISTER-PEMBERSIHAN-LEGACY-DATABASE-2026-11-29.md)

---

**Catatan:** README dan changelog pada branch rehabilitasi ini adalah jejak perubahan yang menunggu review PR. Keduanya belum mengubah dokumentasi atau perilaku situs Production.


## Legacy cleanup — 29 November 2026

The disconnected browser-demo persistence layer has been removed from the rehabilitation branch: `src/lib/store.tsx`, its seeded operational data modules, localStorage site-settings bridge, and obsolete demo-only dashboard/CRUD clients are no longer part of this branch. Shared interaction controls remain but no longer import or bundle demo state. The Finance Chart of Accounts has been retained as active server configuration under `src/features/finance/`.

Two unused Neon branches from the old enterprise/role-activation workstream were removed after checking that they were not default/Production branches, had no children, and were not referenced by current Vercel `V9_DATABASE_URL` Preview mappings. Active QA/rehearsal branches and all safety copies remain. See the cleanup register for exact paths and branch IDs.

The old Git branch `arena/v9.2-preview` and its historical Vercel Preview deployment records remain pending manual repository/deployment cleanup; they are not used as Production or as the rehabilitation Preview. The connected GitHub/Vercel actions available for this task do not expose branch/deployment deletion.


**Latest verification:** the exact PR head `2f4fb98a5822593a095bbd75b3f9de06aacf7a8d` passed the V9.2 quality gate on 29 November 2026 (organization reporting regression, core workspace shell contract, TypeScript validation, and Next.js production build). This does not replace isolated Preview or authenticated browser UAT.


## Preview authenticated UAT — 29 November 2026

Six synthetic UAT identities have been provisioned only in the isolated Neon Preview branch `v9.2-rehab-preview-20261129` (branch ID `br-hidden-wave-b49q1tze`). Personas: chair, secretary, treasurer, field coordinator scoped to the Usaha unit, cashier, and member. Their email addresses use the reserved `.test` domain. Credentials are intentionally not stored in Git or this documentation; the handoff is maintained separately in the task record. All six accounts are active, email-verified for the isolated test environment, require a password change flag, and have active role assignments and synthetic memberships. No Production accounts or records were changed.

Password-hash compatibility was checked against the application's Node scrypt parameters (N=16384, r=8, p=1, 64-byte key). Database checks confirm all six role assignments resolve to the intended organization and scope. This is provisioning and identity-resolution evidence, not a completed browser login or full authenticated workflow UAT. Production remains unchanged.
