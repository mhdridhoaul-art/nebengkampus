# NebengKampus

[Demo web](https://nebengkampus.alwaysdata.net/) · [Script database](database/nebengkampus.sql)

NebengKampus membantu mahasiswa yang searah berbagi perjalanan dengan sepeda motor. Pengemudi menawarkan satu kursi. Penumpang dapat memesan dari titik yang tersedia atau mengajukan titik jemput lain jika pengemudi mengizinkannya.

Antarmuka menggunakan Flutter. Laravel menyediakan REST API dan autentikasi melalui Sanctum. Data disimpan di MySQL atau MariaDB.

## Cara kerja

- **Penumpang** memilih lokasi acuan, membandingkan perjalanan dan iuran, lalu memesan kursi. Pengajuan jemput fleksibel baru menjadi pesanan setelah diterima pengemudi.
- **Pengemudi** menetapkan rute, jadwal dan iuran, meninjau permintaan jemput, lalu menyelesaikan perjalanan setelah tiba.
- **Admin** memeriksa pengajuan verifikasi KTM dan SIM C serta memantau perjalanan.

Aktivitas mahasiswa mengikuti peran aktif. Pengguna dapat menyembunyikan entri riwayat dari tampilan pribadinya.

### Penjemputan dan chat

Pada pemesanan langsung, penumpang memilih titik yang disediakan. Jika pengemudi mengaktifkan **Terima pengajuan jemput searah** saat menerbitkan perjalanan, penumpang juga dapat memilih **Ajukan lokasi lain**, mengisi nama titik jemput dan menempelkan tautan Google Maps. Pengemudi bisa meninjau lokasi sebelum menerima atau menolak pengajuan. Untuk pesanan langsung, tombol Maps mencari nama titik jemput di Surabaya.

Setelah kursi terkonfirmasi, buka **Penjemputan** dan pilih **Chat penumpang** atau **Chat pengemudi**. Kedua pihak dapat mengirim pesan tanpa bertukar nomor telepon. Layar chat aktif memeriksa pesan baru setiap empat detik. Angka pada tombol chat menunjukkan jumlah pesan yang belum dibaca.

| Peristiwa | Dampak pada chat |
|---|---|
| Pesanan terkonfirmasi | API memberi akses kepada pengemudi dan penumpang yang terikat pada ID pesanan tersebut. Admin tidak memperoleh akses melalui API chat. |
| Penumpang membatalkan pesanan | Penghapusan pesanan ikut menghapus pesannya. Pemesanan ulang menggunakan ID baru. |
| Pengemudi menyelesaikan atau membatalkan perjalanan | Akses chat ditutup. Pesan dapat dihapus oleh tugas pembersihan setelah 24 jam sejak perjalanan ditutup. |

Laravel mengenkripsi isi pesan di server dengan kunci aplikasi. Server mendekripsi pesan saat melayani pengguna yang berhak. Simpan `APP_KEY` yang sama selama data terenkripsi masih digunakan.

## Jarak dan iuran

Titik acuan awal meliputi Royal Plaza, UNESA Ketintang dan UNESA Lidah Wetan. Rumus Haversine memperkirakan jarak garis lurus dari koordinat. Jarak jalan dapat diisi untuk memperhitungkan rute yang sebenarnya.

| Jarak perjalanan | Rekomendasi iuran |
|---|---:|
| Hingga 1 km | Rp3.000 |
| Di atas 1 hingga 2 km | Rp4.000 |
| Di atas 2 hingga 3 km | Rp5.000 |
| Di atas 3 hingga 5 km | Rp6.000 |
| Di atas 5 hingga 7 km | Rp7.000 |
| Di atas 7 km | Rp1.000 × jarak dalam km dibulatkan ke atas |

Contoh perjalanan 7,4 km menghasilkan rekomendasi Rp8.000. Estimasi BBM membantu pengemudi memperkirakan biaya. Pengemudi dapat memilih perjalanan gratis atau menetapkan iuran hingga 120% dari rekomendasi.

## Menjalankan aplikasi secara lokal

Siapkan Git, PHP yang sesuai dengan composer.lock, Composer 2, MySQL 8 atau MariaDB 11, Flutter SDK dan Edge. Konfigurasi pengujian GitHub Actions menggunakan PHP 8.5 dan Flutter 3.47.4. Contoh berikut menggunakan PowerShell. Gunakan database lokal kosong khusus pengujian.

### 1. Siapkan Laravel

```powershell
git clone https://github.com/mhdridhoaul-art/nebengkampus.git
Set-Location nebengkampus/server
composer install
if (!(Test-Path .env)) {
    Copy-Item .env.example .env
    php artisan key:generate
}
```

Buat database lokal bernama `nebengkampus` di phpMyAdmin. Sesuaikan baris berikut di `server/.env` dengan akun MySQL lokal. Ganti nilai contoh dan pastikan setiap variabel hanya muncul sekali.

```dotenv
APP_ENV=local
APP_URL=http://127.0.0.1:8001
DB_CONNECTION=mysql
DB_HOST=127.0.0.1
DB_PORT=3306
DB_DATABASE=nebengkampus
DB_USERNAME=nama_pengguna_lokal
DB_PASSWORD="sandi_lokal"
```

Jalankan `php artisan config:clear`. Jangan unggah file .env ke GitHub.

### 2. Siapkan tabel dengan salah satu cara

**Cara A — Migrasi Laravel**

```powershell
php artisan migrate
php artisan db:seed --class=PickupPointSeeder
```

**Cara B — Impor SQL**

Pilih database kosong di phpMyAdmin, buka Import dan pilih `database/nebengkampus.sql` dari direktori utama proyek. Berkas berisi 20 tabel, catatan 16 migrasi dan tiga titik jemput. Tidak ada akun pengguna. Lewati cara A jika memakai SQL.

Untuk instalasi yang sudah berisi data, cadangkan database dan periksa `php artisan migrate:status`. Gunakan `php artisan migrate` untuk menerapkan migrasi yang tertunda. Impor SQL dikhususkan untuk database kosong.

| Tabel | Kegunaan |
|---|---|
| `rides`, `bookings`, `pickup_requests` | Jadwal, pemesanan kursi dan pengajuan lokasi. |
| `booking_messages` | Pesan terenkripsi, pengirim, waktu UTC dan status baca. Kombinasi pesanan, pengirim dan `nonce` mencegah duplikasi saat pengiriman diulang. |
| `ride_contacts`, `contact_grants` | Struktur kontak versi lama yang dipertahankan untuk kompatibilitas dengan migrasi dan proses penutupan perjalanan. |

### 3. Jalankan API

Di direktori server, buat admin lokal dengan sandi baru saat diminta. Email bawaan untuk pengujian lokal adalah `admin@nebengkampus.test`.

```powershell
php artisan migrate:status
php artisan db:seed --class=AdminSeeder
php artisan serve --host=127.0.0.1 --port=8001
```

Buka [titik jemput lokal](http://127.0.0.1:8001/api/pickup-points). Pastikan ketiga lokasi muncul. Biarkan terminal ini berjalan.

### 4. Jalankan Flutter Web

Buka terminal kedua dari direktori utama proyek.

```powershell
Set-Location frontend
flutter pub get
flutter analyze
flutter test
flutter run -d edge --dart-define=API_BASE=http://127.0.0.1:8001/api
```

## Pengujian dan pemeliharaan

Jalankan pengujian dari folder `server` dengan konfigurasi pengujian SQLite dalam memori. Pastikan ekstensi PHP `pdo_sqlite` aktif.

```powershell
php artisan config:clear
$env:APP_ENV = "testing"
$env:DB_CONNECTION = "sqlite"
$env:DB_DATABASE = ":memory:"
$env:DB_URL = ""
try {
    php artisan test --filter=PickupPrivacyTest
} finally {
    Remove-Item Env:APP_ENV, Env:DB_CONNECTION, Env:DB_DATABASE, Env:DB_URL -ErrorAction SilentlyContinue
}
```

Pengujian mencakup pembatasan akses, enkripsi, pengiriman ulang, status baca, pemesanan ulang dan penghapusan pesan. Untuk menjalankan pembersihan lokal, gunakan `php artisan chat:purge` dari folder `server`.

Pada hosting, [alur pembersihan](.github/workflows/chat-cleanup.yml) dijadwalkan setiap jam pada menit ke-23. Waktu penghapusan mengikuti eksekusi pertama yang berhasil setelah batas 24 jam. [Alur deployment](.github/workflows/nebengkampus.yml) menguji dan menerbitkan perubahan kode aplikasi dari cabang `main`. Kedua alur menggunakan rahasia GitHub `ALWAYSDATA_SSH_KEY` dan `ALWAYSDATA_KNOWN_HOSTS`.

## Skenario demo

Gunakan tiga profil browser terpisah, akun fiktif dan dokumen simulasi bertanda DEMO.

1. **Verifikasi.** Dua mahasiswa mengajukan KTM. Calon pengemudi juga mengajukan SIM C. Admin meninjau dan menyetujui dokumen simulasi.
2. **Penawaran.** Pengemudi menerbitkan perjalanan Royal Plaza menuju UNESA Lidah Wetan dengan keberangkatan lima menit ke depan dan mengaktifkan jemput searah.
3. **Pengajuan.** Penumpang memilih **Ajukan lokasi lain** dan mengirim tautan Google Maps untuk titik temu publik. Periksa status menunggu.
4. **Konfirmasi.** Pengemudi membuka Maps, memeriksa titik temu, lalu menerima pengajuan. Pastikan kursi terisi.
5. **Percakapan.** Penumpang mengirim pesan. Pengemudi memeriksa indikator belum dibaca, membuka chat dan membalas. Pastikan balasan muncul otomatis saat layar chat aktif.
6. **Penyelesaian.** Setelah waktu keberangkatan lewat, simulasikan tiba di tujuan. Pengemudi menyelesaikan perjalanan. Periksa riwayat kedua akun dan pastikan chat tertutup.
