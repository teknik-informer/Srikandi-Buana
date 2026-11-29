# Register Audit dan Rehabilitasi — Srikandi Buana

**Tanggal snapshot:** 29 November 2026  
**Sistem yang diperiksa:** Vercel project admin-dashboard; domain srikandibuana.vercel.app; Neon project Srikandi Buana; repository teknik-informer/Srikandi-Buana.  
**Jenis pemeriksaan:** read-only source, deployment metadata, runtime error summaries, public HTTP responses, Neon catalog/metadata, and CI evidence.  
**Batas:** pemeriksaan ini bukan penetration test independen, browser UAT lengkap, audit sertifikasi, atau persetujuan perubahan Production.

## 1. Ringkasan keputusan

**Status: BELUM LULUS AUDIT MENYELURUH.** Fondasi aplikasi dan CI sudah ada, tetapi temuan P0/P1 mengenai tenant isolation, pembuktian runtime role, privasi lintas negara, backup/restore, dan UAT masih harus ditutup.

Tidak ada perubahan data, skema, role, environment secret, alias, atau deployment Production yang dilakukan pada audit awal.

## 2. Aset dan baseline yang benar

| Aset | Identifikasi | Hasil pemeriksaan |
|---|---|---|
| Domain kanonis Production | https://srikandibuana.vercel.app | Terdaftar dan terverifikasi pada project admin-dashboard |
| Vercel project | admin-dashboard | Framework Next.js; project domain mencakup srikandibuana.vercel.app |
| Production deployment | dpl_dhE3PRt4Xx8BhHf9pTUAJfdVB6fV | READY; branch feat/v9.2-production-integration; commit 2b94f281ae834d23a8f618c28d002bcc5b65e0ea |
| Repository | teknik-informer/Srikandi-Buana | Source project |
| Neon production | project holy-night-99324539, branch br-empty-hat-b4t6feq8 | PostgreSQL 18.7, database neondb |
| Neon production region | aws-us-east-2 | Lokasi pemrosesan database di Amerika Serikat |
| Neon QA RLS branch | br-snowy-forest-b46i5pqx | QA branch; RLS/FORCE RLS teramati aktif pada 63/63 tabel v9 |
| PR tenant isolation | #92 | Draft/QA-only, tidak disetujui untuk Production |
| Tenant isolation issue | #90 | Masih terbuka; acceptance criteria belum selesai |
| Blueprint capability matrix | #66 | Masih terbuka; belum seluruh modul dibuktikan selesai |

Project lama srikandi-buana-v9 tidak boleh dianggap sebagai domain Production utama. Domain yang aktif dan diverifikasi adalah srikandibuana.vercel.app pada project admin-dashboard.

## 3. Temuan prioritas

### P0 — Tenant isolation belum diberlakukan pada Production

- Production schema v9 memiliki 63 tabel.
- RLS aktif 0/63 dan FORCE RLS aktif 0/63.
- QA branch memiliki RLS dan FORCE RLS 63/63.
- QA PR #92 mengimplementasikan konteks transaksi, RLS, role least-privilege, dan integration tests, tetapi tetap Draft dan secara eksplisit melarang promosi Production.
- Issue #90 masih terbuka. Inventaris seluruh query/action/scope, test negatif lintas organisasi untuk semua operasi/side effect, UAT semua persona, review keamanan independen, dan rencana migrasi/rollback masih menjadi gerbang.

**Tindakan:** jangan menjalankan migration RLS di Production sekarang. Selesaikan query-to-table-to-role inventory, verifikasi runtime current_user/session_user dengan probe aman, perluas uji negatif, review ownership/grants/helper functions, browser UAT, dan migration rehearsal. Ajukan perubahan Production secara terpisah setelah bukti lengkap dan persetujuan eksplisit.

### P0 — Identitas runtime Production belum dibuktikan secara independen

- Vercel environment metadata menunjukkan V9_DATABASE_URL pada target Production dan Preview, tetapi nilai secret tidak dibuka.
- Neon catalog menunjukkan role neondb_owner mempunyai hak istimewa owner/BYPASSRLS; v9_app adalah role runtime candidate non-BYPASSRLS.
- Bukti QA PR #92 menunjukkan current_user/session_user v9_app pada QA. Itu bukan bukti identitas koneksi runtime Production.

**Tindakan:** jalankan probe terbatas yang hanya mengembalikan nama database/role, branch ID yang aman, serta boolean privilege. Jangan menampilkan URL koneksi, password, pepper, token, atau secret.

### P1 — Transfer data pribadi lintas negara

- Detail Neon production menunjukkan region aws-us-east-2.
- Kebijakan privasi publik mengakui pemrosesan dapat berlangsung di pusat data penyedia sesuai konfigurasi; organisasi tidak menjanjikan semua pemrosesan di Indonesia.
- Bukti penilaian Pasal 56 UU 27/2022, kontrak pemrosesan, subprosesor, dan dasar transfer belum tersedia dalam artefak yang diperiksa.

**Tindakan:** buat transfer impact assessment dan legal review; pastikan salah satu dasar transfer Pasal 56 dipenuhi sesuai urutan hukum. Perbarui pemberitahuan privasi setelah proses dan kontrak faktual diverifikasi.

### P1 — Backup, snapshot, dan pemulihan belum terbukti memadai

- Branch Production tidak memiliki jadwal snapshot otomatis yang terkonfigurasi pada pemeriksaan ini.
- Daftar snapshot menunjukkan satu snapshot manual bertanggal 7 November 2026.
- History retention proyek tercatat 21.600 detik (6 jam) pada metadata pemeriksaan.
- Belum ada bukti uji restore terkini pada register audit ini.
- RPO/RTO organisasi belum disahkan.

**Tindakan:** tentukan RPO/RTO melalui analisis dampak; pilih layanan/plan dan jadwal backup yang sesuai; lakukan restore rehearsal ke branch terisolasi; dokumentasikan integritas, durasi, dan hasil.

### P1 — Kebijakan privasi dan hak subjek data belum operasional sepenuhnya

Halaman privasi publik menyatakan:
- retensi rinci per kategori belum ditetapkan;
- kanal kontak resmi untuk koreksi/penarikan minat belum tercatat pada registry;
- rincian perjanjian pemrosesan data dengan penyedia teknis belum dipublikasikan.

Halaman kontak saat pemeriksaan menyatakan kanal komunikasi resmi belum dipublikasikan. Halaman prosedur hak data menjelaskan jalur Kontak, tetapi jalur yang dapat dipakai harus benar-benar aktif dan dipantau.

**Tindakan:** tetapkan penanggung jawab, kanal yang teruji, SLA/tenggat internal, register permintaan, retensi per kategori, proses koreksi/penghapusan/legal hold, dan vendor DPA.

### P1 — Metadata domain publik mengarah ke domain lama

- Domain Production adalah srikandibuana.vercel.app.
- Root metadataBase pada baseline Production menunjuk https://srikandi-buana.vercel.app.
- HTML beranda yang dibaca dari domain Production memperlihatkan canonical dan URL Open Graph/Twitter pada domain lama.
- Domain lama tidak terdaftar sebagai domain pada project aktif yang diperiksa.

**Tindakan pada cabang rehabilitasi:** perbarui metadataBase ke domain Production yang terverifikasi, tambahkan robots.txt dan sitemap.xml, serta tambahkan kontrak CI untuk mencegah regresi domain lama.

### P1 — robots.txt dan sitemap.xml belum tersedia pada domain Production

Request publik terhadap /robots.txt dan /sitemap.xml mengembalikan HTTP 404 pada saat pemeriksaan.

**Tindakan pada cabang rehabilitasi:** implementasikan Next.js MetadataRoute robots dan sitemap dengan URL domain kanonis. Disallow rute privat/non-publik; robots bukan kontrol akses.

### P1 — Retensi observability/log terbatas

- Runtime log query 24 jam tidak dapat diambil karena retensi plan Vercel yang terdeteksi hanya sekitar 1 jam.
- Runtime error summary masih menampilkan error historis login, generator dokumen, dan upload; sebagian timestamp mendahului deployment/perbaikan berikutnya.
- Tidak boleh menyimpulkan error tersebut masih aktif tanpa uji baru pada exact deployment.

**Tindakan:** tetapkan monitoring minimum, alert, log retention, incident correlation ID, dan ekspor log aman. Pertimbangkan plan atau log drain yang memberi retensi sesuai kebutuhan organisasi.

### P2 — Header keamanan belum lengkap

Response production sudah mengembalikan HSTS, X-Content-Type-Options, X-Frame-Options, dan Referrer-Policy. Content-Security-Policy dan Permissions-Policy belum teramati pada response yang diperiksa.

**Tindakan:** lakukan evaluasi CSP berbasis dependency/asset dan uji Preview sebelum penerapan. Jangan memasang kebijakan CSP generik yang dapat memutus Next.js hydration, font, Cloudinary, atau integrasi sah.

### P2 — Browser UAT dan bukti aksesibilitas belum lengkap

Source/CI mempunyai beberapa regression scripts dan job quality. CI exact-head untuk QA branch 65a6886df1260d206215b0b9b214234cd81a7a52 dilaporkan success (run 46215683524). Ini membuktikan gate otomatis pada commit tersebut, bukan seluruh UAT atau conformance WCAG 2.2 AA.

**Tindakan:** jalankan browser UAT terautentikasi lintas role, perangkat, ukuran layar, tema, akses keyboard, screen reader, CRUD, file, finance, agriculture, reports, exports, portal eksternal, dan uji penolakan akses.

## 4. Temuan historis yang harus diverifikasi ulang

Vercel runtime error summary menunjukkan:
- login service errors;
- generator row-level security/parameter errors;
- upload NeonDbError.

Sebagian record berasal dari deployment lama pada 25–28 November 2026. Karena source/branch berikutnya sudah mempunyai perubahan, error tersebut menjadi regression checklist dan bukan bukti otomatis bahwa rilis terbaru masih gagal.

**Kriteria penutupan:** ulangi skenario pada Preview exact-head dengan log baru dan bukti database yang aman; jangan mengulang upload jika Cloudinary sudah menerima asset tetapi metadata database gagal.

## 5. Status kontrol saat audit

| Area | Status | Bukti saat audit |
|---|---|---|
| Baseline Production dan domain | Terverifikasi | Vercel metadata dan HTTP |
| TypeScript/build/quality gate | Sebagian terverifikasi | CI exact-head QA branch success |
| Tenant isolation Production | Gagal/P0 | RLS 0/63 |
| Tenant isolation QA | Terimplementasi di QA, belum diterima final | RLS/FORCE 63/63; PR #92 Draft |
| Production runtime role | Belum diverifikasi | Secret tidak dibuka; probe Production dibutuhkan |
| Privasi/retensi/kanal subjek data | Belum lengkap | Pernyataan halaman kebijakan |
| Transfer lintas negara | Belum dibuktikan | Neon region US; legal evidence belum tersedia |
| Backup/restore | Belum memadai | No schedule; one manual snapshot; no restore evidence |
| SEO canonical/robots/sitemap | Gagal sebagian | Host metadata lama; robots/sitemap 404 |
| Header keamanan | Sebagian | 4 header teramati; CSP/Permissions-Policy belum ada |
| Browser UAT dan WCAG | Belum dibuktikan menyeluruh | CI bukan browser/UAT penuh |
| Sertifikasi ISO/SPBE | Tidak dinilai/ tidak diklaim | Memerlukan sistem organisasi dan/atau evaluasi pihak berwenang |

## 6. Urutan rehabilitasi yang disarankan

1. **P0 keamanan data:** tutup issue #90/PR #92 di QA, buktikan runtime role, scope seluruh query dan operasi, uji lintas tenant, UAT, review independen; baru minta persetujuan migrasi Production terpisah.
2. **P1 hukum dan privasi:** transfer assessment, vendor DPA, register pemrosesan data, retensi, kanal hak subjek, dan prosedur insiden.
3. **P1 ketahanan operasi:** backup otomatis, restore test, RPO/RTO, monitoring dan log retention.
4. **P1 kualitas rilis:** end-to-end CRUD per modul, UAT semua persona, integritas jurnal/stok, file lifecycle, laporan/ekspor, dan error handling.
5. **P1 situs publik:** domain canonical, robots, sitemap, konten kebijakan, kontak resmi, accessibility review.
6. **P2 penguatan keamanan dan mutu:** CSP/Permissions-Policy yang diuji, vulnerability management, audit internal, metrik mutu, dan corrective action.

## 7. Bukti penutupan

Temuan hanya ditutup bila:
- tindakan perbaikan tercatat pada tiket/PR;
- pengujian dilakukan terhadap exact commit;
- QA/Preview lulus dengan bukti yang dapat direproduksi;
- owner proses menerima hasil UAT;
- risiko tersisa diterima secara tertulis oleh pihak yang berwenang;
- bila menyentuh Production, terdapat change approval, backup/restore proof, migration/deployment record, dan post-release smoke test.

**Keputusan akhir audit snapshot ini: BELUM LULUS.** Rehabilitasi berjalan bertahap; tidak ada status “patuh mutlak” atau sertifikasi yang boleh diumumkan dari dokumen dan pemeriksaan ini saja.
