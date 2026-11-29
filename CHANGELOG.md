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

### Not changed
- Tidak ada kode Production, data operasional, akun, role, session, schema/migration Production, secret, environment variable, domain, alias, atau deployment Production yang diubah oleh pembaruan dokumentasi ini.
- Tidak ada file legacy, branch Git, database branch, schema, tabel, atau record yang dihapus.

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
