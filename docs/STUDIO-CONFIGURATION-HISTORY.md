# Riwayat konfigurasi Studio

## Fungsi

Studio → Rilis & Riwayat kini menampilkan metadata audit perubahan konfigurasi organisasi aktif. Sumbernya tabel `v9.audit_events` yang sudah ada; tidak memerlukan migrasi, kredensial baru, API GitHub/Vercel, atau mutasi database saat membuka halaman.

Termasuk enam jenis pengaturan: situs publik, profil publik, dokumen/kebijakan, teks halaman masuk, tema/warna dan kepadatan aplikasi. Filter jenis dan rentang tanggal WIB memakai GET; mengganti filter memulai ulang paginasi. Setiap halaman maksimal 25 catatan, dengan tautan catatan lebih lama dan kembali ke awal. Tidak mengklaim total global yang tidak dihitung.

Urutan stabil: `occurred_at DESC, id DESC`. Cursor menyertakan timestamp UTC enam digit pecahan detik dan UUID; tidak memakai offset yang dapat bergeser ketika audit baru masuk. Halaman bukan snapshot transaksi lintas-request: catatan baru harus dilihat dengan kembali ke awal. Input cursor/tanggal/jenis tidak valid menampilkan pesan tanpa menjalankan query data.

## Keamanan dan privasi

- Loader selalu memeriksa role `platform_admin` atau `organization_admin`, sebelum validasi filter/query.
- `organization_id` berasal dari sesi server, bukan parameter URL.
- Allowlist server memeriksa pasangan action + entity_id dan entity_type `system_setting`; tidak menjadi penjelajah audit bebas.
- Query tidak membaca before_state/after_state, email, nama akun atau konfigurasi mentah. UI hanya menampilkan jenis perubahan, waktu WIB, delapan karakter terakhir referensi akun dan UUID audit.
- Potongan ID bukan identitas unik atau nama penanggung jawab; untuk investigasi terotorisasi perlu pencocokan di sistem audit resmi.
- SQL diparameterisasi; tidak ada order/where bebas dari URL dan tidak ada cache lintas organisasi.
- Error layanan ditampilkan sebagai riwayat gagal dimuat, bukan daftar kosong. Aktor null ditampilkan sebagai tidak tercatat/sudah dihapus, bukan aktor fiktif.
- Tidak ada ekspor snapshot/rahasia dan tidak ada tombol untuk mengubah/menghapus audit.

## Bukan release registry

Riwayat ini **bukan** bukti Preview READY, commit yang sedang dipromosikan, persetujuan rilis, instalasi migrasi, pemulihan snapshot atau rollback deployment/database. Badge Approval & rollback tetap dikunci. Tautan Vercel diperbaiki ke proyek `admin-dashboard` yang digunakan; tidak ada panggilan API/token di browser.

## Pengujian

`npm run test:studio-history` mengeksekusi SQL loader sebenarnya pada PGlite dengan boundary autentikasi dimock: role negatif, organisasi lain, action/entity tidak diizinkan, 56 catatan dengan timestamp identik tanpa gap/duplikasi di tiga halaman, batas hari WIB, input invalid tanpa query, metadata-only dan gangguan DB.

`npm run test:studio-history-responsive` menjalankan komponen sebenarnya pada Chromium (Next Link dimock), 320/390/768/1200px: 25 baris, tanpa overflow, filter GET, navigasi next/awal/reset, serta state kosong/error/unavailable. Keduanya masuk quality gate.

Pengujian tersebut bukan authenticated UAT Neon/RLS. Hak baca audit pada runtime target belum diverifikasi untuk fitur ini; jika ditolak, halaman tetap menjelaskan gangguan. Tidak ada remote SQL, migrasi, email nyata atau perubahan Production dilakukan untuk implementasi ini.
