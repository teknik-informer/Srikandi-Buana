# Peta Arsitektur dan Rehabilitasi Operasional Srikandi Buana

Tanggal audit: 29 November 2026  
Baseline: Production domain `srikandibuana.vercel.app`  
Repository: `teknik-informer/Srikandi-Buana`  
Production project: Vercel `admin-dashboard`  
Baseline commit: `2b94f281ae834d23a8f618c28d002bcc5b65e0ea`  
Verified Production deployment: `dpl_dhE3PRt4Xx8BhHf9pTUAJfdVB6fV` (READY)

## 1. Tujuan dan batas kerja

Dokumen ini menetapkan peta kerja untuk merapikan Srikandi Buana sebagai sistem operasional organisasi yang mudah digunakan, dikembangkan, diuji, dan dipelihara.

Prinsip utama rehabilitasi:

1. Mempertahankan sistem V9 yang sudah berjalan. Tidak melakukan rebuild total, pergantian framework, reset database, atau pemindahan domain.
2. Tidak mengubah Production, data Neon, akun, role, secret, environment variable, alias, maupun konfigurasi deployment melalui pekerjaan pada cabang rehabilitasi ini.
3. Setiap perubahan kode melalui cabang terpisah, Preview, pemeriksaan otomatis, dan UAT sesuai peran.
4. Data organisasi hanya berasal dari sumber data operasional yang sah. Data contoh tidak boleh tampil seolah-olah data aktual.
5. Fitur yang belum selesai tetap diberi status `Segera Hadir`/terkunci sampai alur server, izin, penyimpanan, dan pengujiannya benar-benar tersedia.
6. Prinsip organisasi, status bidang, penunjukan pengurus, dan keputusan musyawarah tidak boleh dibuat oleh asumsi teknis.

## 2. Baseline sistem yang terverifikasi

### 2.1 Susunan teknis

- Next.js 16.4.6, React 19.2, TypeScript strict, Tailwind CSS 4.
- Vercel sebagai hosting dan deployment.
- Neon PostgreSQL sebagai penyimpanan data V9.
- Cloudinary untuk penyimpanan objek berkas.
- Autentikasi menggunakan session token opaque di cookie HttpOnly; database hanya menyimpan hash sesi.
- Hak akses diselesaikan di sisi server melalui identitas, role assignment, permission, dan lingkup organisasi/bidang.
- Sumber konfigurasi aplikasi dan navigasi berada di `src/config/apps.ts`, `src/config/fields.ts`, dan `src/config/field-nav.ts`.

### 2.2 Domain aplikasi yang sudah terdaftar

Registri aplikasi saat ini memisahkan:

- Beranda Aplikasi dan Dashboard Pengurus.
- Sekretariat.
- Keuangan & Akuntansi.
- Organisasi & Keanggotaan.
- Pertanian & Produksi.
- Pemberdayaan & Pelatihan.
- Usaha & Kemitraan.
- Portal Anggota.
- POS.
- Pusat Berkas.
- Studio Pengelola.
- Portal Eksternal.

Pemisahan tersebut perlu dipertahankan. Yang perlu dirapikan adalah konsistensi alur, kontrak data, layanan server, dan perilaku UI di dalam masing-masing aplikasi.

### 2.3 Pola implementasi aktif

- `CoreShell` membangun kerangka kerja bersama dan tidak memasang browser demo store. Pada branch rehabilitasi, lapisan browser demo `src/lib/store.tsx`, store-backed legacy CRUD/dashboard clients, dan data seed operasional yang terputus telah dihapus. Kontrol UI bersama yang masih dipakai halaman operasional dipertahankan tanpa ketergantungan store demo.
- Beranda aplikasi, Pengurus, Sekretariat, Keuangan, POS, halaman bidang, dan Portal memakai identitas server serta data/query V9.
- Area Anggota menggunakan layanan data tersendiri di `src/lib/member-area.ts`.
- Pencarian operasional memakai API dan layanan server; hasilnya harus mengikuti izin pengguna.
- Generator dokumen menyimpan konten versi di tabel generasi dokumen dan menghubungkannya ke register dokumen.
- Berkas memakai Cloudinary dan membutuhkan record metadata yang terikat organisasi/pengunggah di Neon.
- Website publik menggunakan pengaturan publik tersendiri; pengaturan tampilan publik tidak boleh menjadi sumber data transaksi atau administrasi.

### 2.4 Fitur yang secara benar masih dibatasi

Fitur berikut tidak boleh ditampilkan sebagai sudah beroperasi penuh sebelum syarat teknis dan UAT dipenuhi:

- Pusat notifikasi personal: belum ada layanan notifikasi server yang lengkap.
- Portal berbagi data Pemerintah/NGO/Mitra: halaman dan role gate tersedia, tetapi akses dataset tetap terkunci sampai mekanisme grant dan audit disahkan.
- Dashboard Builder/widget dinamis: dashboard masih dirakit per domain melalui kode.
- Rekonsiliasi bank, sub-ledger piutang/utang, dan beberapa kontrol akuntansi lanjutan.
- Posting otomatis transaksi POS ke jurnal keuangan.

## 3. Temuan audit dan prioritas

### P0 — Keamanan dan keselamatan data

**RLS Production belum aktif pada snapshot Neon yang diperiksa.**

Pemeriksaan katalog pada cabang Production Neon yang diaudit menunjukkan 63 tabel pada schema `v9`, dengan 0 tabel RLS-enabled dan 0 FORCE RLS. Karena itu, saat ini isolasi organisasi terutama bergantung pada validasi server, pemeriksaan permission, dan filter `organization_id` pada query.

PR #92 memiliki implementasi QA RLS pada cabang terpisah. Catatan PR menyebut 63/63 tabel, 78 policy, konteks transaksi, dan pengujian lintas organisasi pada database QA. PR tersebut masih Draft/QA-only dengan gerbang penerimaan yang belum selesai. Implementasi QA tidak boleh dipromosikan langsung ke Production.

Tindakan:
- Lengkapi inventaris tabel → query/action → role/scope → side effect.
- Uji SELECT/INSERT/UPDATE/DELETE lintas organisasi, download, share, export, trigger, audit, jurnal, dan stok.
- Pastikan runtime memakai role least-privilege dan konteks request transaction-bound.
- Jalankan migrasi per tahap pada Preview/QA dan lakukan UAT terautentikasi sebelum change approval Production.

**Jangan mengaktifkan RLS massal pada Production sebagai hotfix.**

### P1 — Integritas konten publik dan pemisahan fakta organisasi

Audit menu publik menemukan teks lama yang menyebut “sepuluh tahun tumbuh bersama” dan “sembilan program prioritas”. Catatan kelembagaan yang tersedia pada audit ini belum mendukung dua pernyataan tersebut sebagai fakta/keputusan resmi. Menu sudah dinormalkan menjadi riwayat pembentukan/perkembangan yang tercatat dan program/kegiatan tanpa angka klaim.

Halaman Profil sendiri sudah menahan sejarah dan nama pengurus sampai catatan resmi serta persetujuan publikasi tersedia. Label bidang pada halaman tersebut juga dibedakan menjadi “Aktif di aplikasi”, bukan seolah-olah pengangkatan bidang/pengurus telah disahkan oleh organisasi. Fitur Program, Kabar, dan Galeri yang belum memiliki record publik disajikan sebagai keadaan kosong; sumber data contoh lama di `src/data/content.ts` tidak boleh dipakai sebagai konten publik aktual.

Tindakan:
- Pisahkan status teknis registry (`is_enabled`) dari status kelembagaan/keputusan organisasi.
- Setiap riwayat, nama jabatan, masa bakti, angka anggota, program, mitra, produk, hasil panen, dan laporan publik harus memiliki sumber dan persetujuan publikasi.
- Jangan menampilkan data seeded/legacy sebagai berita, agenda, produk, atau capaian aktual.
- Gunakan label “tercatat pada registry aplikasi” untuk status teknis; gunakan “disahkan/ditetapkan” hanya jika ada dasar keputusan yang tercatat.

### P1 — Pemeliharaan kode

Ada fondasi modular, tetapi batas domain belum diterapkan secara konsisten.

- Beberapa modul sudah memiliki layanan server terpisah, misalnya `member-area`, `operational-search`, dan `cloudinary-files`.
- Sebagian halaman dashboard/domain masih memuat query SQL, pemetaan hasil, logika status, dan JSX pada satu file.
- Logika role/permission tersebar di identity/session, app access, layout, serta server action. Pemeriksaan harus tetap berada di server, tetapi definisi kebijakan perlu lebih mudah ditinjau sebagai satu matriks.
- Alur tugas tersebar di tindakan field, pengurus, dan anggota. Perbedaan kewenangan harus tetap ada, tetapi aturan status, validasi, dan audit perlu menggunakan kontrak yang konsisten.
- Registri aplikasi dan bidang sudah terpusat; jangan membuat registri kedua yang menduplikasi `APPS`, `CORE_NAV`, atau `FIELDS`.

Tindakan: refaktor bertahap per domain ke pola route → service/query → repository/SQL → action/transaction, bukan refaktor besar sekaligus.

### P1 — Data contoh dan kode warisan

- `src/lib/store.tsx` secara eksplisit merupakan store demo berbasis localStorage.
- `CoreShell` aktif tidak memasang store tersebut.
- Komponen dashboard client lama masih ada pada direktori Pengurus dan Sekretariat, sementara halaman utama kedua domain sekarang adalah server page.
- `src/lib/finance.ts` dan `src/lib/ledger.ts` masih membawa kontrak/helper data demo lama.

Tindakan: petakan semua import dan pemanggil lebih dulu. Setelah terbukti tidak digunakan route aktif, pindahkan ke direktori arsip/demo atau hapus dalam PR terpisah. Jangan menghapus file hanya berdasarkan nama atau asumsi.

### P1 — Operasional dan integrasi antar-modul

Kebutuhan organisasi adalah alur kerja yang selesai, bukan sekadar banyak halaman.

Alur inti yang harus konsisten:
1. Minat bergabung → tinjauan Sekretariat/Pengurus → verifikasi identitas → aktivasi keanggotaan → pemberian akun/izin sesuai prosedur.
2. Rapat → undangan → presensi → notulen dan keputusan → tugas tindak lanjut → dokumen final/arsip.
3. Rencana kerja bidang → program → kegiatan → tugas/PIC/tenggat → bukti pelaksanaan → indikator → laporan.
4. Lahan/komoditas → kunjungan/budidaya → catatan produksi/panen → persediaan/produk bila relevan.
5. Produk/pesanan → penerimaan pembayaran → kuitansi → pencocokan dan tautan ke jurnal keuangan. Posting otomatis hanya boleh dibuka setelah aturan akuntansi dan idempotensi diuji.
6. Upload berkas → validasi file → upload Cloudinary → metadata Neon → izin akses → preview/download/share → audit.

Setiap alur harus memiliki pemilik data tunggal, status yang dapat dipahami, penanggung jawab, tanggal, bukti, dan catatan audit.

### P2 — Pengalaman penggunaan

- Satu pola kerangka kerja bersama: header, pencarian, aplikasi aktif, sidebar, konten, dan identitas akun.
- Dashboard harus menonjolkan pekerjaan yang perlu dilakukan: tugas jatuh tempo, persetujuan, agenda berikutnya, dokumen perlu ditindaklanjuti, dan status sumber data.
- Formulir harus memakai label terlihat, validasi per kolom, pesan kesalahan yang spesifik, status menyimpan, dan hasil simpan yang dapat diverifikasi setelah muat ulang.
- Tabel harus konsisten pada pencarian, filter, urutan, pagination, status, aksi baris, dan keadaan kosong.
- Tombol aksi sekunder dalam satu baris memakai ikon dengan ukuran sasaran klik yang cukup; label teks dipakai pada aksi utama.
- Tinggi field input mengikuti fungsi: input satu baris tidak berubah menjadi oval; textarea memiliki radius tetap, tinggi minimum, dan dapat bertambah tinggi tanpa menutupi teks.
- Keadaan loading, kosong, sumber tidak tersedia, tidak berizin, dan segera hadir harus dibedakan.

## 4. Arsitektur target

Pertahankan Next.js, Neon, Vercel, dan Cloudinary. Rapikan struktur secara bertahap tanpa mengubah kontrak data yang sudah dipakai.

Pola target:

```text
UI route / page
  ├── autentikasi + permission guard (server)
  ├── domain query / read model
  │     └── repository SQL yang terlingkup organisasi
  ├── presentational components
  └── server action
        ├── validasi input
        ├── permission + scope guard
        ├── transaction / idempotency
        ├── write ke sumber data pemilik
        ├── audit event
        └── revalidate / hasil yang jelas
```

Struktur tujuan untuk refaktor bertahap:

```text
src/
  app/                 # route, metadata, layout, boundary
  components/          # komponen visual bersama dan domain
  config/              # registri aplikasi, bidang, identitas, navigasi
  features/
    identity/          # session, role, permission
    organization/      # anggota, struktur, tugas pengurus, persetujuan
    secretariat/       # surat, rapat, presensi, notulen, generator, arsip
    finance/           # COA, anggaran, jurnal, kas/bank, laporan
    agriculture/       # lahan, siklus, kunjungan, panen
    training/          # kelas, peserta, presensi, asesmen
    business/          # produk, stok, mitra, pesanan, pembayaran
    files/             # Cloudinary, metadata, share, download
  lib/                 # helper lintas-domain yang benar-benar generik
  app/actions/         # server action; dipindah hanya setelah kontraknya stabil
```

Ini target evolusi, bukan perintah memindahkan semua file sekaligus. Modul yang sudah stabil tetap dipertahankan sampai ada pengganti dan uji regresi.

### Kontrak setiap domain

Setiap domain wajib mendokumentasikan:
- sumber tabel dan pemilik data;
- jenis record dan status yang sah;
- peran yang dapat membaca, membuat, mengubah, menyetujui, memfinalkan, atau mengarsipkan;
- server query dan server action;
- event audit;
- hubungan ke modul lain;
- empty/loading/unavailable/error state;
- pengujian permission, validasi, idempotensi, dan concurrency.

### Kontrak data

- `organization_id` selalu berasal dari identitas server, tidak dipercaya dari input browser.
- ID parent dan child diverifikasi pada organisasi serta domain yang sama.
- Uang disimpan sebagai numeric/decimal, bukan floating point.
- Jurnal terposting tidak diedit; koreksi memakai reversal sesuai aturan akuntansi.
- Dokumen final/arsip tidak ditimpa. Perbaikan konten menjadi revisi yang dapat ditelusuri.
- Status kosong tidak boleh disamakan dengan sumber data yang gagal dibaca.
- Kegagalan sesudah upload Cloudinary harus menghasilkan instruksi pemulihan yang mencegah upload ganda dan meninggalkan aset tanpa rekonsiliasi.
- Setiap mutasi penting memiliki audit dan idempotency/concurrency protection sesuai risiko.

## 5. Model dashboard dan navigasi operasional

### Beranda Aplikasi

Menjadi titik masuk lintas-aplikasi:
1. Pekerjaan saya dan tenggat terdekat.
2. Persetujuan yang memang dapat ditinjau akun.
3. Agenda dan rapat mendatang.
4. Aplikasi yang tersedia sesuai izin.
5. Status bidang dan layanan data.
6. Tombol Buat Cepat hanya untuk jenis record yang benar-benar dapat dibuat akun.

### Dashboard Pengurus

Fokus pada kontrol organisasi:
- keanggotaan dan permohonan yang perlu ditinjau;
- keputusan/persetujuan;
- tugas terbuka, terlambat, dan tanpa PIC;
- agenda dan hasil rapat;
- ringkasan program/bidang;
- ringkasan keuangan sesuai permission;
- aktivitas dan audit terbaru.

### Dashboard Sekretariat

Fokus pada siklus administrasi:
- surat masuk yang belum selesai;
- surat keluar/draf yang menunggu pemeriksaan;
- agenda, rapat, dan presensi;
- notulen dan keputusan yang belum dituntaskan;
- dokumen final, draf, revisi, dan arsip;
- generator yang terhubung ke record sumber.

### Dashboard Bendahara

Fokus pada kontrol transaksi:
- jurnal draf/diajukan/disetujui/terposting;
- keseimbangan debit-kredit;
- saldo akun yang ditautkan ke kas/bank;
- pendapatan, beban, dan anggaran;
- transaksi sumber yang belum tertaut;
- peringatan status periode dan kontrol yang belum tersedia.

### Dashboard Bidang

Gunakan pola sama untuk empat bidang, dengan isi dan izin spesifik:
- mandat dan rencana kerja;
- program/kegiatan;
- tugas dan tim;
- data operasional;
- bukti/dokumen;
- anggaran dan laporan;
- status fitur yang belum aktif.

### Portal Anggota

Menampilkan data sendiri:
- status keanggotaan dan nomor anggota;
- profil;
- agenda/kehadiran;
- tugas yang dialokasikan langsung;
- pendaftaran pelatihan;
- komunitas dan kontribusi sesuai izin.

## 6. Standar interaksi dan tampilan

1. Satu sistem token warna, tipografi, radius, bayangan, ukuran tombol, jarak, tabel, dan form.
2. Primary action jelas dan konsisten; secondary action ringkas; destructive action harus meminta konfirmasi yang relevan.
3. Tidak ada tombol yang hanya mengubah tampilan tanpa menyimpan perubahan ke server.
4. Semua form mempunyai status pending, berhasil, validasi gagal, akses ditolak, dan layanan tidak tersedia.
5. Search harus tenang dan konsisten, tanpa animasi mencolok yang tidak membantu.
6. Sidebar/content mengikuti pola responsif desktop, tablet, dan ponsel.
7. Kontras teks, fokus keyboard, label screen reader, dan ukuran target sentuh diuji sebagai bagian dari UAT.
8. Footer/kredit tidak mengambil ruang scroll utama dashboard.

## 7. Tahap implementasi

### Tahap A — Baseline dan kontrol perubahan
- [x] Identifikasi domain Vercel dan deployment Production.
- [x] Identifikasi commit Production yang melayani domain.
- [x] Inventaris awal aplikasi, registri, layout, actions, routes, dan layanan server.
- [x] Perbaikan copy menu publik yang memuat klaim sejarah/program belum terverifikasi.
- [x] Pemeriksaan read-only status RLS pada snapshot database.
- [ ] Lengkapi matriks route → permission → query/action → tabel → side effect.
- [ ] Catat backup/restore dan prosedur rollback yang benar-benar dapat dibuktikan.

### Tahap B — Fondasi maintainability

Status cabang rehabilitasi: satu pola awal sudah diterapkan pada Dashboard Keuangan. Refaktor ini menjaga kontrak permission `finance:read`, query scope `organization_id`, hasil dashboard, dan tampilan yang ada. Ini belum berarti semua halaman Keuangan atau domain lain sudah dipindahkan ke service layer.
- [ ] Buat kontrak domain dan folder ownership.
- [ ] Pusatkan matriks permission tanpa memindahkan otoritas final dari server.
- [x] Ekstrak read model Dashboard Keuangan ke `src/features/finance/server/dashboard.ts`; komponen tampilan tidak lagi memuat SQL dashboard.
- [x] Ekstrak read model Dashboard Sekretariat ke `src/features/secretariat/server/dashboard.ts`; komponen tampilan tidak lagi memuat SQL sekretariat.
- [ ] Lanjutkan ekstraksi read model Pengurus dan halaman besar lain, satu modul per PR.
- [ ] Satukan status transition dan validasi lintas antarmuka tugas.
- [x] Audit referensi store/helper demo; hapus store localStorage dan komponen seed/demo yang terbukti tidak terhubung ke route server Production. Konfigurasi COA yang masih dipakai layanan Finance dipindahkan ke `src/features/finance/`.

### Tahap C — Penyelesaian alur kerja
- [ ] UAT penuh Sekretariat: surat, rapat, notulen, presensi, generator, revisi, berkas, cetak, arsip.
- [ ] UAT tugas/persetujuan: Pengurus, bidang, dan anggota, termasuk double-submit dan concurrency.
- [ ] UAT file: upload, metadata, daftar, preview, download, share, pembatalan, rekonsiliasi aset orphan.
- [ ] UAT keuangan dan POS: transaksi sumber, penerimaan/pembayaran, jurnal, reversal, dan pelaporan.

### Tahap D — Security dan data sharing
- [ ] Selesaikan seluruh gerbang PR #92 pada QA.
- [ ] Review independen helper/policy/grant dan runtime DB principal.
- [ ] Uji penolakan lintas organisasi, termasuk file, export, audit, dan side effects.
- [ ] Rencanakan migrasi dan rollback per tahap.
- [ ] Ajukan change approval terpisah untuk Production.
- [ ] Buka portal eksternal hanya setelah grant dataset, tujuan, masa berlaku, pencabutan, dan audit selesai.

### Tahap E — UAT dan penerimaan
- [ ] Akun uji sah untuk setiap role; tidak membuat role atau akun palsu.
- [ ] E2E login/logout, akses menu, akses langsung URL, create/edit/save/reload, download/print/share.
- [ ] Uji responsive, keyboard, validasi field, dan keadaan error.
- [ ] Build/typecheck/contract tests dan PostgreSQL integration tests lulus.
- [ ] Pemilik organisasi menerima Preview sebelum rilis.
- [ ] Catat commit, deployment, hasil UAT, waktu rilis, dan rollback point.

## 8. Kriteria selesai

Satu fitur baru dinilai selesai hanya jika:
- ada pemilik data yang jelas;
- membaca/menulis sumber data yang benar;
- izin server dan scope organisasi diuji;
- tidak membuat duplikasi atau kehilangan record;
- status serta riwayat dapat ditelusuri;
- berhasil disimpan dan tetap ada setelah reload;
- memiliki loading, empty, unavailable, error, dan success state yang benar;
- lolos test dan UAT sesuai role;
- memiliki dokumentasi pemeliharaan yang cukup.

## 9. Catatan observabilitas audit

Pemeriksaan agregat error Vercel pada jendela satu jam saat audit tidak menemukan cluster runtime error. Pengambilan log individual pada jendela satu jam ditolak API karena keterbatasan retensi paket; hal itu bukan bukti bahwa tidak ada log. Kesimpulan error historis harus selalu diikat ke deployment dan waktu yang spesifik.

Dokumen ini merupakan peta teknis rehabilitasi. Ini bukan pengesahan AD/ART, keputusan pengurus, SOP organisasi yang sudah berlaku, sertifikasi SNI/ISO, atau pernyataan kepatuhan formal.
