# NebengKampus

[Demo web](https://nebengkampus.alwaysdata.net/) · [Script database](database/nebengkampus.sql)

NebengKampus membantu mahasiswa yang searah berbagi perjalanan dengan sepeda motor. Pengemudi menawarkan satu kursi. Penumpang dapat memesan dari titik yang tersedia atau mengajukan titik jemput lain jika pengemudi mengizinkannya.

## Cara kerja

- **Penumpang** memilih lokasi acuan, membandingkan perjalanan dan iuran, lalu memesan kursi. Pengajuan jemput fleksibel baru menjadi pesanan setelah diterima pengemudi.
- **Pengemudi** menetapkan rute, jadwal dan iuran, meninjau permintaan jemput, lalu menyelesaikan perjalanan setelah tiba.
- **Admin** memeriksa pengajuan verifikasi KTM dan SIM C serta memantau perjalanan.

Aktivitas mahasiswa mengikuti peran aktif. Pengguna dapat menyembunyikan entri riwayat dari tampilan pribadinya. Setelah pesanan dikonfirmasi, kedua pihak dapat berkoordinasi melalui WhatsApp. Berbagi lokasi langsung bersifat opsional.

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

Contoh perjalanan 7,4 km menghasilkan rekomendasi Rp8.000. Estimasi BBM membantu pengemudi memperkirakan biaya. Nominal akhir dapat diatur dalam batas aplikasi.

## Menjalankan aplikasi secara lokal

Siapkan Git, PHP yang sesuai dengan composer.lock, Composer 2, MySQL 8 atau MariaDB 11, Flutter SDK dan Edge. Contoh berikut menggunakan PowerShell. Gunakan database lokal kosong khusus pengujian.

### 1. Siapkan Laravel

```powershell
git clone https://github.com/mhdridhoaul-art/nebengkampus.git
Set-Location nebengkampus/server
composer install
if (!(Test-Path .env)) { Copy-Item .env.example .env }
php artisan key:generate
```

Buat database lokal bernama `nebengkampus` di phpMyAdmin. Sesuaikan baris berikut di `server/.env` dengan akun MySQL lokal. Ganti nilai contoh dan pastikan setiap variabel hanya muncul sekali.

```dotenv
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

Pilih database kosong di phpMyAdmin, buka Import dan pilih `database/nebengkampus.sql` dari direktori utama proyek. Berkas berisi 18 tabel, catatan 14 migrasi dan tiga titik jemput. Tidak ada akun pengguna. Lewati cara A jika memakai SQL.

### 3. Jalankan API

Di direktori server, buat admin lokal dengan sandi baru saat diminta.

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

## Skenario demo

Gunakan tiga profil browser terpisah agar sesi akun tetap terpisah. Gunakan data fiktif dan gambar simulasi bertanda DEMO untuk verifikasi.

1. Daftarkan dua mahasiswa. Ajukan verifikasi sesuai peran masing-masing.
2. Masuk sebagai admin dan tinjau pengajuan.
3. Sebagai pengemudi, terbitkan perjalanan Royal Plaza menuju UNESA Lidah Wetan dengan jadwal beberapa menit ke depan. Aktifkan jemput fleksibel.
4. Sebagai penumpang, ajukan lokasi jemput. Pastikan status masih menunggu sebelum disetujui.
5. Terima pengajuan sebagai pengemudi. Pastikan kursi terpesan dan kedua akun dapat membuka koordinasi WhatsApp setelah nomor disimpan.
6. Setelah waktu keberangkatan lewat, simulasikan tiba di tujuan dan selesaikan perjalanan sebagai pengemudi. Pastikan perjalanan berpindah dari aktivitas aktif ke riwayat pada kedua akun.
