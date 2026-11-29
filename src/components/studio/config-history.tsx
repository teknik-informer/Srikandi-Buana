import Link from 'next/link';
import {CONFIG_HISTORY_KINDS,configHistoryLabel,historyHref} from '@/lib/studio-history-schema';
import type {ConfigHistoryResult} from '@/lib/studio-history';
import {defaultHistoryExportDates} from '@/lib/studio-history-csv';
export function ConfigHistory({result}:{result:ConfigHistoryResult}){
 const {filter,events,nextCursor,error,unavailable}=result;
 const isPage=!!filter.cursorId;
 const exportDates=defaultHistoryExportDates(filter);
 return <section id="riwayat-konfigurasi" className="mt-5 scroll-mt-24 rounded-xl border border-line bg-white p-4 sm:p-5" aria-labelledby="history-heading">
  <h2 id="history-heading" className="text-base font-semibold">Riwayat perubahan konfigurasi</h2>
  <p className="mt-2 text-sm text-muted">Catatan audit organisasi ini untuk pengaturan situs, profil, kebijakan, teks masuk, tema, dan kepadatan. Hanya metadata ditampilkan; bukan isi konfigurasi, kredensial, snapshot pemulihan, atau bukti deployment. Waktu dalam WIB.</p>
  <form method="get" action="/studio/rilis#riwayat-konfigurasi" className="mt-4 flex min-w-0 flex-wrap items-end gap-3">
   <label className="min-w-0 flex-1 text-sm">Jenis konfigurasi<select aria-label="Jenis konfigurasi" name="kind" className="sb-input mt-1" defaultValue={filter.kind}><option value="all">Semua konfigurasi</option>{CONFIG_HISTORY_KINDS.map(item=><option key={item.key} value={item.key}>{item.label}</option>)}</select></label>
   <label className="min-w-0 text-sm">Dari tanggal<input className="sb-input mt-1" type="date" name="from" defaultValue={filter.from} min="1900-01-01" max="2199-12-31"/></label>
   <label className="min-w-0 text-sm">Sampai tanggal<input className="sb-input mt-1" type="date" name="to" defaultValue={filter.to} min="1900-01-01" max="2199-12-31"/></label>
   <button className="sb-btn sb-btn-primary">Terapkan filter</button><Link className="sb-btn sb-btn-outline" href="/studio/rilis#riwayat-konfigurasi">Reset filter</Link>
  </form>
  {error?<p role="alert" className="mt-4 text-sm text-danger">{error}</p>:unavailable?<p role="alert" className="mt-4 text-sm text-danger">Riwayat tidak dapat dimuat. Ini bukan riwayat kosong. Muat ulang setelah layanan pulih.</p>:events.length?<>
   <p className="mt-4 text-xs text-muted">Menampilkan {events.length} catatan{isPage?' pada halaman lanjutan':''}. Referensi akun adalah potongan ID, bukan nama atau alamat email.</p>
   <ol className="mt-3 divide-y divide-line" aria-label="Catatan perubahan konfigurasi">{events.map(event=><li key={event.id} className="min-w-0 py-3 text-sm">
    <div className="flex flex-wrap justify-between gap-2"><strong>{configHistoryLabel(event.action)}</strong><time dateTime={event.occurred_at} className="text-xs text-muted">{event.display_time} WIB</time></div>
    <p className="mt-1 break-words text-xs text-muted">{event.actor_ref?'Referensi akun …'+event.actor_ref:'Akun tidak tercatat / sudah dihapus'} · Referensi audit <code>{event.id}</code></p>
   </li>)}</ol>
  </>:<p className="mt-4 text-sm text-muted">{isPage?'Tidak ada catatan berikutnya untuk filter ini.':'Belum ada catatan konfigurasi yang cocok dengan filter. Ini tidak berarti aplikasi belum pernah di-deploy.'}</p>}
  {!error&&!unavailable&&(isPage||nextCursor)?<nav aria-label="Paginasi riwayat konfigurasi" className="mt-4 flex flex-wrap gap-2">{isPage?<Link className="sb-btn sb-btn-outline" href={historyHref(filter)}>Kembali ke awal</Link>:null}{nextCursor?<Link className="sb-btn sb-btn-outline" href={historyHref(filter,nextCursor)}>Catatan lebih lama</Link>:null}</nav>:null}
  <section className="mt-5 border-t border-line pt-4" aria-labelledby="history-export-heading">
   <h3 id="history-export-heading" className="font-semibold">Ekspor metadata CSV</h3>
   <p id="history-export-help" className="mt-2 text-xs text-muted">Pilih maksimal 31 hari dan 500 catatan. Jika melebihi batas, ekspor ditolak—bukan dipotong diam-diam. Rentang awal tujuh hari terakhir memakai WIB. File tidak berisi nilai konfigurasi, email atau rahasia. Unduhan berisi data internal; simpan dan bagikan hanya sesuai kewenangan.</p>
   <form method="get" action="/studio/rilis/ekspor" aria-describedby="history-export-help" className="mt-3 flex min-w-0 flex-wrap items-end gap-3">
    <label className="min-w-0 flex-1 text-sm">Jenis untuk ekspor<select aria-label="Jenis untuk ekspor" name="kind" className="sb-input mt-1" defaultValue={filter.kind}><option value="all">Semua konfigurasi</option>{CONFIG_HISTORY_KINDS.map(item=><option key={item.key} value={item.key}>{item.label}</option>)}</select></label>
    <label className="min-w-0 text-sm">Ekspor dari tanggal<input className="sb-input mt-1" name="from" type="date" min="1900-01-01" max="2199-12-31" required defaultValue={exportDates.from}/></label>
    <label className="min-w-0 text-sm">Ekspor sampai tanggal<input className="sb-input mt-1" name="to" type="date" min="1900-01-01" max="2199-12-31" required defaultValue={exportDates.to}/></label>
    <button className="sb-btn sb-btn-outline" disabled={unavailable}>Unduh CSV</button>
   </form>
   <p className="mt-2 text-xs text-muted">File dengan nol catatan tetap memiliki header. Jumlah baris di CSV adalah hasil rentang ekspor, bukan jumlah pada halaman riwayat saat ini.</p>
  </section>
 </section>;
}
