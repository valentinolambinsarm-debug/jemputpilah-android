# JemputPilah

Aplikasi Flutter untuk edukasi pengolahan sampah organik, penjemputan sampah anorganik/residu, dan marketplace produk daur ulang.

## Menyiapkan backend

Backend memerlukan Node.js 22 atau lebih baru. Dari folder proyek:

**Windows (PowerShell):**

```powershell
if (-not (Test-Path backend\.env)) { Copy-Item backend\.env.example backend\.env }
```

**Linux / macOS:**

```bash
cp -n backend/.env.example backend/.env
```

Isi/tambahkan `backend/.env` dengan Gemini API key (opsional untuk fitur AI), JWT secret acak minimal 32 karakter, email admin, dan password admin minimal 12 karakter. Contoh membuat secret:

```bash
node -e "console.log(require('node:crypto').randomBytes(32).toString('base64url'))"
```

Jalankan backend:

```bash
cd backend
npm install
npm start
```

Backend menyediakan pemeriksaan kesehatan di `http://localhost:3000/health`. Database SQLite tersimpan di `backend/data/` dan tidak ikut masuk Git.

Kode backend dipisah berdasarkan tanggung jawab: `server.js` untuk komposisi aplikasi, `config.js` untuk konfigurasi, `database.js` untuk SQLite, `auth-service.js` untuk autentikasi/otorisasi, dan `routes/` untuk endpoint per fitur.

## Menjalankan aplikasi di Windows

1. Pastikan Flutter SDK (`flutter doctor`), Android Studio / Android SDK, dan JDK sudah terpasang.
2. Pastikan `android/local.properties` sesuai lokasi di Windows (contoh default):
   ```properties
   sdk.dir=C:\\Users\\<USER>\\AppData\\Local\\Android\\Sdk
   flutter.sdk=C:\\src\\flutter
   ```
3. Di terminal lain, dari folder proyek:

```bash
flutter pub get
flutter run
```

URL default `http://10.0.2.2:3000` digunakan di Android Emulator (dan otomatis `http://localhost:3000` jika dijalankan di desktop/web). Untuk menjalankan di HP fisik, gunakan alamat IP komputer yang dapat dijangkau HP:

```bash
flutter run --dart-define=BACKEND_URL=http://ALAMAT_IP_KOMPUTER:3000/api/chat
```

Pastikan HP dan komputer berada di jaringan yang sama dan Windows Defender Firewall mengizinkan koneksi masuk ke port `3000` (Node.js).

## Akun dan peran

- Pelanggan dapat langsung mendaftar; jadwal penjemputan tersimpan di backend.
- Akun penjual dan mitra harus disetujui admin sebelum dapat masuk.
- Akun admin dibuat dari `ADMIN_EMAIL` dan `ADMIN_PASSWORD` di konfigurasi backend; admin tidak dapat didaftarkan dari aplikasi.
- Jika password admin di `.env` diubah setelah admin pernah dibuat, sinkronkan password database dengan menjalankan `npm run admin:reset` dari folder `backend`. Perintah ini dapat dijalankan saat backend sedang hidup dan menggunakan lokasi database yang sama.
- Token login hanya disimpan selama aplikasi berjalan. Keluar atau menjalankan ulang aplikasi mengharuskan login kembali.
- Poin diberikan setelah mitra menyelesaikan penjemputan dan memasukkan berat aktual. Checkout marketplace dan metode pembayarannya masih simulasi.

## Build dan pengujian

```bash
flutter analyze
flutter test
flutter build apk --debug
```
