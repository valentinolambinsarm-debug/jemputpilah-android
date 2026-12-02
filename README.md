# JemputPilah

**Aplikasi Pengelolaan Sampah Berbasis Mobile**

JemputPilah merupakan aplikasi mobile yang dibuat menggunakan **Flutter dan Dart** untuk membantu masyarakat dalam mengelola sampah. Aplikasi ini menyediakan informasi edukasi mengenai sampah organik, layanan penjemputan sampah anorganik dan residu, serta marketplace untuk produk daur ulang.

Proyek ini dibuat untuk memenuhi tugas **Ujian Tengah Semester (UTS) Pemrograman Mobile 2**.

## Anggota Kelompok

1. **Valentino Lambinsar Marpaung** — 24552011207
2. **Sazkia Putri Febrian** — 24552011353
3. **Sari Anik** — 24552011174

## Fitur Aplikasi

Beberapa fitur yang tersedia dalam aplikasi JemputPilah:

- **Edukasi Sampah:** Informasi dan edukasi mengenai pengolahan sampah organik.
- **Penjemputan Sampah:** Layanan pengajuan penjemputan sampah anorganik dan residu.
- **Marketplace:** Tempat melihat dan membeli produk hasil daur ulang.
- **Login dan Registrasi:** Pengelolaan akun pengguna berdasarkan peran.
- **Dashboard Admin:** Pengelolaan akun penjual dan mitra.
- **Poin Pengguna:** Poin diberikan setelah mitra menyelesaikan penjemputan dan memasukkan berat sampah aktual.

## Teknologi yang Digunakan

- Flutter
- Dart
- Node.js
- Express.js
- SQLite
- Gemini API (untuk fitur AI)

## Cara Menjalankan Aplikasi

### 1. Persiapan

Pastikan beberapa kebutuhan berikut sudah terpasang:

- Flutter SDK
- Dart SDK
- Android Studio dan Android SDK
- JDK
- Node.js versi 22 atau lebih baru

### 2. Menyiapkan Backend

Buka terminal pada folder utama proyek, kemudian jalankan:

**Windows (PowerShell):**

```powershell
if (-not (Test-Path backend\.env)) {
    Copy-Item backend\.env.example backend\.env
}
```

**Linux / macOS:**

```bash
cp -n backend/.env.example backend/.env
```

Selanjutnya, buka `backend/.env` dan isi konfigurasi yang diperlukan, seperti:

- Gemini API Key (opsional).
- JWT Secret.
- Email admin.
- Password admin.

Setelah konfigurasi selesai, jalankan backend:

```bash
cd backend
npm install
npm start
```

Backend berjalan pada port `3000`. Untuk memastikan backend aktif, buka:

```text
http://localhost:3000/health
```

### 3. Menjalankan Aplikasi Flutter

Buka terminal baru pada folder utama proyek, lalu jalankan:

```bash
flutter pub get
flutter run
```

Jika menggunakan HP Android, pastikan perangkat sudah terhubung ke komputer dan USB Debugging aktif.

Untuk menghubungkan aplikasi di HP fisik dengan backend komputer, gunakan alamat IP komputer:

```bash
flutter run --dart-define=BACKEND_URL=http://ALAMAT_IP_KOMPUTER:3000
```

Pastikan HP dan komputer terhubung ke jaringan yang sama.

## Akun dan Hak Akses

Aplikasi memiliki beberapa jenis pengguna:

- **Pelanggan:** Dapat membuat akun dan mengajukan penjemputan sampah.
- **Penjual:** Akun harus mendapatkan persetujuan admin sebelum dapat digunakan.
- **Mitra:** Bertugas melakukan penjemputan dan memasukkan berat sampah yang telah diambil.
- **Admin:** Mengelola persetujuan akun penjual dan mitra.

Akun admin dibuat melalui konfigurasi backend dan tidak dapat didaftarkan langsung melalui aplikasi.

## Pengujian

Untuk melakukan pemeriksaan kode Flutter, jalankan:

```bash
flutter analyze
```

Untuk menjalankan pengujian:

```bash
flutter test
```

Untuk membuat file APK versi debug:

```bash
flutter build apk --debug
```

## Catatan

Beberapa bagian aplikasi, seperti checkout marketplace dan metode pembayaran, masih berupa simulasi untuk keperluan pengembangan dan pengujian proyek.

Database menggunakan SQLite dan disimpan di dalam folder `backend/data/`.

---

**UTS Pemrograman Mobile 2**  
**Pengembangan Aplikasi Mobile Menggunakan Flutter dan Dart**
