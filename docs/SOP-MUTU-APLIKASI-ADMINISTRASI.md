# Standar Mutu dan SOP Teknis Aplikasi Administrasi Srikandi Buana

**Kode dokumen:** SB-IT-SOP-001 (usulan)  
**Versi:** 0.1 — 29 November 2026  
**Status:** Draf untuk ditinjau dan disahkan pemilik aplikasi  
**Pembaruan teknis terakhir:** 29 November 2026 — idempotensi mutasi stok dan pemulihan retry unggahan Cloudinary pada QA branch  
**Ruang lingkup:** Pengembangan, pengujian, pengoperasian, dan rilis aplikasi administrasi  
**Catatan standar:** Dokumen ini adalah rancangan SOP teknis internal. Dokumen ini bukan SNI, bukan sertifikat kesesuaian SNI, dan tidak menyatakan bahwa aplikasi telah tersertifikasi oleh lembaga mana pun. Bila kelak diwajibkan standar tertentu, edisi, ruang lingkup, pemetaan kontrol, dan bukti kesesuaiannya harus ditentukan secara terpisah.

---

## 1. Tujuan dan prinsip

SOP ini menetapkan syarat mutu minimum agar aplikasi administrasi menyimpan data secara benar, membatasi akses sesuai kewenangan, menjaga riwayat perubahan, memberi umpan balik yang dapat dipahami, dan dapat diuji sebelum dirilis.

Prinsip wajib:

1. **Benar sebelum cepat.** Tidak boleh menampilkan pesan berhasil bila data belum tersimpan dan dapat dibaca kembali.
2. **Aman secara bawaan.** Setiap akses dibatasi berdasarkan identitas, izin, organisasi, dan lingkup tugas.
3. **Transaksi utuh.** Perubahan induk, rincian, saldo, dan audit yang menjadi satu operasi bisnis harus berhasil bersama atau dibatalkan bersama.
4. **Dapat ditelusuri.** Perubahan penting mempunyai jejak audit yang memadai.
5. **Tidak menghapus sejarah.** Catatan keuangan, persediaan, keputusan, dan dokumen final diperbaiki melalui revisi atau transaksi koreksi, bukan penghapusan diam-diam.
6. **Antarmuka konsisten.** Formulir harus terbaca, dapat dioperasikan, dan tidak menghalangi pengisian.

## 2. Cakupan modul

SOP berlaku untuk seluruh modul yang tersedia atau kelak diaktifkan, termasuk:

- Beranda, akun, profil, pengaturan, dan hak akses.
- Sekretariat: surat masuk/keluar, agenda, rapat, notulen, presensi, dokumen, lampiran, dan generator.
- Keanggotaan dan layanan anggota.
- Keuangan: akun, kas/bank, jurnal, anggaran, kontribusi, periode, persetujuan, pembukuan, dan pembalikan.
- Bidang, program kerja, pertanian, petak, siklus tanam, kunjungan, panen, dan pelatihan.
- Usaha: katalog, pelanggan, pesanan, POS, gudang, persediaan, pembayaran, dan bukti transaksi.
- Pusat berkas, Cloudinary, unduhan, ekspor, laporan, portal publik, dan akses pihak luar.

Fitur yang belum siap wajib diberi status yang jujur, misalnya **Segera Hadir** atau **Terkunci**. Kontrol yang terlihat aktif harus mempunyai fungsi yang nyata.

## 3. Standar wajib untuk setiap operasi CRUD

Setiap fitur tambah, baca, ubah, dan hapus/arsip harus memiliki catatan spesifikasi dan bukti uji yang memuat:

| Elemen | Persyaratan minimum |
|---|---|
| Identitas | Identitas pengguna ditentukan server dari sesi terverifikasi; bukan dari input browser. |
| Izin | Server memeriksa kemampuan spesifik sebelum menjalankan perubahan. Menyembunyikan tombol saja tidak cukup. |
| Lingkup | Query dibatasi pada organisasi dan lingkup yang melekat pada identitas. ID dari formulir tidak boleh menjadi bukti kewenangan. |
| Validasi | Format, panjang, rentang angka, tanggal, pilihan enum, relasi, dan status diperiksa di server serta didukung constraint basis data. |
| Persistensi | Hasil harus dapat dibaca kembali melalui query halaman/layanan yang digunakan pengguna. |
| Transaksi | Perubahan tabel terkait dan pencatatan audit berada dalam transaksi yang konsisten. |
| Audit | Aksi penting mencatat aktor, organisasi, jenis entitas, ID entitas, waktu, dan ringkasan perubahan. Jangan masukkan rahasia atau data sensitif yang tidak perlu. |
| Umpan balik | Tampilkan hasil berhasil, validasi, akses ditolak, konflik, atau kegagalan secara spesifik dan dapat ditindaklanjuti. |
| Pemulihan | Kegagalan tidak boleh meninggalkan data setengah jadi tanpa status dan cara rekonsiliasi yang jelas. |

### 3.1 Otorisasi dan isolasi data

- Setiap Server Action/API yang mengakses data privat harus memverifikasi sesi dan izin.
- Organisasi aktif diambil dari identitas server. Jangan mempercayai `organization_id`, `user_id`, atau `scope` dari formulir tanpa otorisasi ulang.
- PostgreSQL Row-Level Security (RLS) dan FORCE RLS tetap menjadi lapisan perlindungan data, bukan pengganti pemeriksaan izin aplikasi.
- Akses lintas organisasi, termasuk pemerintah, NGO, mitra, dan publik, ditolak secara bawaan sampai ada model persetujuan, tujuan, dataset, masa berlaku, dan pencabutan yang terdokumentasi.
- Pengujian negatif harus membuktikan pengguna organisasi A tidak dapat membaca, membuat, mengubah, menghapus, mengunduh, atau mengekspor data organisasi B.

### 3.2 Transaksi dan relasi induk-anak

- Operasi yang menciptakan satu rangkaian data bisnis wajib atomik.
- Bila pemeriksaan RLS untuk baris anak membaca baris induk melalui fungsi keamanan terpisah, buat baris induk terlebih dahulu dan baris anak pada pernyataan SQL berikutnya dalam **satu transaksi yang sama**.
- Jangan melonggarkan atau menonaktifkan RLS untuk mengatasi urutan tulis yang salah.
- Kegagalan langkah mana pun harus membatalkan seluruh transaksi.
- Perubahan stok, saldo, status pesanan, dan audit harus berada pada satu batas transaksi.

### 3.3 Idempotensi dan konkurensi

- Operasi yang dapat dicoba ulang—pembayaran, pembukuan, penyesuaian stok, pemenuhan pesanan, dan unggahan—harus memiliki kunci idempotensi stabil yang dibuat sebelum pengiriman dan digunakan ulang pada percobaan ulang yang sama.
- Kunci acak baru yang dibuat server pada setiap eksekusi tidak dengan sendirinya mencegah pengiriman ganda.
- Operasi yang mengubah saldo atau status harus mengunci baris yang relevan, memeriksa status asal, dan menolak transisi yang tidak sah.
- Konflik harus menghasilkan respons yang dapat dipahami, bukan menggandakan catatan.

### 3.4 Keuangan dan persediaan

- Jurnal harus seimbang, akun aktif dan dapat dibukukan, periode terbuka, serta transisi persetujuan/pembukuan sesuai izin.
- Jurnal yang sudah dibukukan tidak boleh diedit atau dihapus; koreksi dilakukan melalui jurnal pembalik yang terhubung dengan jurnal asal.
- Mutasi persediaan bersifat historis/append-only. Koreksi dilakukan dengan mutasi koreksi yang baru.
- Saldo stok tidak boleh negatif dan tidak boleh mengurangi jumlah yang sudah dipesan/dipesan-cadangkan.
- Pembayaran tidak boleh melebihi saldo tagihan/pesanan.

### 3.5 Berkas dan layanan eksternal

- Validasi tipe, signature, ukuran, nama, pemilik, lingkup, dan status berkas dilakukan di server.
- Keberhasilan unggah ke penyimpanan eksternal tidak sama dengan keberhasilan pencatatan metadata aplikasi.
- Pesan sukses hanya boleh diberikan setelah metadata dan audit tercatat.
- Bila penyimpanan eksternal berhasil tetapi basis data gagal, simpan informasi diagnostik yang aman dan sediakan alur rekonsiliasi; jangan meminta pengguna mengunggah ulang berkas yang sama secara membabi buta.
- Unduhan, tautan berbagi, dan ekspor harus memeriksa izin dan lingkup kembali pada saat permintaan dilakukan.

## 4. Standar tampilan dan formulir

- Lebar, tinggi, jarak, label, dan posisi tombol konsisten pada seluruh modul.
- Input satu baris menggunakan sudut persegi panjang yang sedikit melengkung; radius dasar kontrol bersama adalah **8 px**. Bentuk pil dikhususkan untuk tombol/chip/tab tertentu, bukan input teks.
- Textarea tetap bersudut persegi panjang pada seluruh tinggi. Tinggi mengikuti jumlah baris; pengguna dapat memperbesar area tulis bila diperlukan. Jangan gunakan radius 999 px pada textarea.
- Label terlihat jelas dan tidak hanya mengandalkan placeholder. Field wajib ditandai dan dijelaskan.
- Pesan kesalahan tampil dekat dengan field yang salah; nilai yang telah diisi tidak hilang karena kesalahan field lain.
- Tombol simpan menampilkan status proses, mencegah klik berulang, dan memberikan konfirmasi berdasarkan hasil server.
- Formulir responsif, dapat digunakan dengan keyboard, memiliki fokus yang terlihat, dan tidak mengandalkan animasi berlebihan.
- Halaman cetak/ekspor harus memiliki tata letak yang konsisten, metadata yang benar, dan menyembunyikan elemen navigasi aplikasi yang tidak relevan.

## 5. Standar pengujian

### 5.1 Sebelum penggabungan kode

Wajib lulus:

- Kontrak/regresi untuk perilaku bisnis dan validasi.
- TypeScript tanpa error.
- Build produksi Next.js.
- Integrasi PostgreSQL pada versi yang ditetapkan proyek.
- Uji RLS positif dan negatif lintas organisasi serta lingkup unit/anggota.
- Pemeriksaan bahwa audit, trigger, constraint, dan transaksi tidak dapat dilewati oleh jalur alternatif.
- Pemeriksaan tidak ada rahasia, token, atau data personal sensitif pada log dan pesan pengguna.

### 5.2 UAT Preview terautentikasi

Setiap modul harus diuji oleh pengguna uji yang memang disediakan dan memiliki peran yang sah. Skenario minimal:

1. Buat data baru, simpan, buka ulang, dan pastikan seluruh field tetap sama.
2. Perbarui data, muat ulang halaman, dan pastikan hasil persist.
3. Uji validasi field kosong/salah, batas panjang, tanggal, nominal, serta file.
4. Uji izin dengan peran yang boleh dan tidak boleh menjalankan tindakan.
5. Uji operasi ganda, refresh, retry, dan dua permintaan bersamaan pada fitur yang berisiko.
6. Pastikan audit, riwayat revisi, saldo, dan laporan mengikuti perubahan sumber.
7. Uji tampilan desktop dan layar kecil.
8. Uji unduhan, cetak, ekspor, dan pembagian berkas sesuai izin.

Smoke test tanpa sesi hanya membuktikan halaman publik/login dan pengalihan akses; itu **bukan** UAT alur privat.

### 5.3 Bukti penerimaan

Satu fitur dinyatakan lulus hanya bila tersedia:

- Commit dan lingkungan uji yang tepat.
- Hasil CI pada commit yang sama.
- Bukti uji simpan-buka-ulang.
- Bukti akses diizinkan dan ditolak.
- Bukti perubahan audit dan dampak relasi data.
- Hasil UAT oleh pengguna berwenang.
- Catatan temuan tersisa dan keputusan penerimaan.

## 6. Rilis, perubahan basis data, dan pemulihan

- Semua perubahan terlebih dahulu diuji pada Preview/QA terpisah.
- Perubahan skema harus memiliki preflight, urutan deployment, validasi pascamigrasi, dan rencana pemulihan/rollback yang sesuai.
- Jangan menjalankan migrasi produksi, mengubah environment produksi, mempromosikan Preview, atau mengganti deployment aktif tanpa persetujuan tertulis yang terpisah.
- Rilis ditahan bila ada kegagalan simpan, kehilangan data, pelanggaran isolasi tenant, ketidakseimbangan jurnal, penggandaan saldo/stok, atau unduhan tanpa izin.
- Setelah rilis, pantau error server, SQLSTATE, kegagalan transaksi, latensi, dan anomali akses. Log hanya memuat informasi diagnostik minimum.

## 7. Daftar periksa penerimaan per fitur

- [ ] Identitas dan izin diverifikasi di server.
- [ ] Query dibatasi ke organisasi/lingkup yang benar.
- [ ] Validasi server dan constraint basis data tersedia.
- [ ] Simpan, buka ulang, ubah, dan arsip sesuai kebutuhan.
- [ ] Transaksi induk-anak atomik.
- [ ] Idempotensi dan penguncian konkurensi diuji pada operasi berisiko.
- [ ] Audit trail tercatat dan tidak dapat dimanipulasi pengguna biasa.
- [ ] Kegagalan menampilkan pesan yang jelas dan tidak meninggalkan data setengah jadi.
- [ ] Unduhan/ekspor/print memeriksa izin.
- [ ] UI konsisten, responsif, dan dapat dioperasikan.
- [ ] CI lulus pada commit yang akan diuji.
- [ ] UAT terautentikasi lulus pada Preview.
- [ ] Rencana rilis dan pemulihan disetujui secara terpisah.

## 8. Baseline audit teknis 29 November 2026

| Temuan | Status saat baseline | Syarat penutupan |
|---|---|---|
| Generator surat: RLS menolak INSERT revisi pertama karena baris dokumen induk dan anak dibuat dalam satu perintah CTE | Perbaikan transaksi berurutan diterapkan pada cabang QA; CI lulus pada commit `93658cec1c4cdfdd49e729704cf4c1265701a1a5` | Preview exact-head READY dan UAT simpan/buka ulang/finalisasi oleh akun berwenang |
| Rapat dan draf notulen dibuat bersama dalam satu CTE | Diubah menjadi dua pernyataan dalam satu transaksi | UAT pembuatan rapat, draf notulen, dan pembukaan ulang |
| Registrasi dokumen dengan lampiran | Diubah menjadi transaksi berurutan induk lalu lampiran | UAT unggah, simpan metadata, buka/unduh, serta kegagalan parsial |
| Radius input teks/textarea terlalu bulat pada komponen bersama | CSS bersama telah diseragamkan menjadi radius 8 px | Pemeriksaan visual semua modul pada desktop dan layar kecil |
| Mutasi stok manual | Sudah diterapkan pada QA: satu UUID per formulir, divalidasi Server Action, disimpan di ledger, indeks unik per organisasi, dan permintaan ulang dengan muatan identik dipulihkan sebagai operasi yang sama. Migrasi `0048_business_inventory_movement_idempotency.sql` dan tes PostgreSQL 16 membuktikan retry kedua ditolak dan saldo tidak berubah untuk kedua kalinya. CI lengkap lulus pada commit `73b61c87...` | UAT dengan pengguna berwenang dan uji dua permintaan paralel di lingkungan Preview yang sudah menerapkan migrasi |
| Kunci idempotensi draf jurnal | Sudah diterapkan: satu kunci per formulir, validasi UUID, constraint unik organisasi, dan pemulihan ke draf yang sudah tercatat untuk retry. Regression contract dan CI build/RLS lulus pada rangkaian commit QA sebelumnya | UAT double-submit/retry jaringan dengan akun berwenang tetap diperlukan |
| Unggah Cloudinary berhasil tetapi metadata aplikasi gagal/tidak terkonfirmasi | Perbaikan alur unggah baru diterapkan pada QA: ID permintaan stabil per file, fingerprint SHA-256 mencakup organisasi/pengunggah/lingkup/metadata/isi, konteks permintaan disimpan di Cloudinary, dan Admin API memeriksa asset yang sudah ada sebelum metadata dicoba lagi. Komponen upload mempertahankan ID di `sessionStorage` dan menyediakan **Coba lagi**. Regression contract lulus; pemeriksaan Cloudinary menggunakan endpoint Admin API resmi. Belum ada uji langsung terhadap kredensial Cloudinary di runtime QA. Orphan dari upload lama sebelum perbaikan tidak otomatis direkonsiliasi | UAT unggah baru, putus-koneksi/retry metadata, dan rekonsiliasi terpisah untuk asset lama yang sudah telanjur orphan |
| UAT terautentikasi lintas seluruh modul | Belum selesai | Matriks role-based UAT, hasil persistensi, akses negatif, dan bukti setiap modul |
| Review keamanan independen dan penerimaan produksi | Belum selesai | Review independen, daftar risiko tertutup, dan persetujuan produksi terpisah |

**Catatan penerimaan:** status CI lulus tidak menggantikan UAT, review keamanan, maupun persetujuan pemilik aplikasi. Fitur hanya boleh diberi status selesai setelah semua bukti yang relevan tersedia.
