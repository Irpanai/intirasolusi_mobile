# GASPOL by INTIRA (`intirasolusi_app`)

Aplikasi mobile nasabah **GASPOL by INTIRA** (*Intira Customer Mobile App*) untuk pengajuan gadai online (Syariah & Konvensional), simulasi pinjaman, pemantauan transaksi & Surat Bukti Gadai (SBG), pelacakan petugas penjemputan secara real-time, serta manajemen profil nasabah.

- **Package / Application ID:** `com.gadaiintira.app`
- **Versi Saat Ini:** `1.0.3+4`
- **Dart SDK:** `>=3.3.0 <4.0.0`
- **Backend API:** Laravel REST API (`d:\gin_web`)

---

## Fitur Utama

1. **Autentikasi, Registrasi e-KTP & Biometrik**
   - Pendaftaran akun 4 langkah (`RegisterFlowScreen`) dengan pemindaian **e-KTP (OCR)** menggunakan `google_mlkit_text_recognition` + `ktp_extractor` serta verifikasi foto selfie (`google_mlkit_face_detection`).
   - Dukungan penuh nama nasabah bertitel dan tanda baca (`.`, `,`, `'`, `-`, `/`, `&`).
   - Login cepat dengan **Biometrik** (`local_auth`: sidik jari / wajah) dan penyimpanan kredensial terenkripsi (`flutter_secure_storage`).

2. **Dashboard & Notifikasi**
   - Ringkasan total akumulasi pinjaman, daftar pengajuan terbaru, transaksi aktif, pengingat jatuh tempo, dan halaman notifikasi khusus (`NotificationScreen`).

3. **Pengajuan Gadai Online (`Datang ke Cabang` & `Jemput ke Rumah`)**
   - Pilihan metode layanan **Datang ke Cabang** (`BRANCH_VISIT`) atau **Jemput ke Rumah** (`HOME_PICKUP`, gratis biaya jemput dengan validasi radius maksimal 15 km dari cabang).
   - Auto-capture titik GPS rumah nasabah beserta preview peta OpenStreetMap dan jarak ke cabang terdekat.
   - Dokumentasi foto barang jaminan fleksibel: **Upload Galeri** (multi-foto) maupun **Foto Kamera Langsung** secara beruntun hingga 5 foto (`MultiCameraCaptureScreen`).

4. **Tracking Petugas & Lokasi Cabang/Induk**
   - Tombol cepat **Di Mana Petugas?** pada daftar pengajuan maupun detail pengajuan.
   - Peta **OpenStreetMap** (`flutter_map` + `latlong2`) menampilkan pin **Lokasi Nasabah**, **Posisi Petugas** (polling berkala), **Cabang**, dan **Kantor Induk**, lengkap dengan progres kunjungan 4 tahap (`Tugas → Jalan → Tiba → Selesai`) dan estimasi jarak.

5. **Transaksi Gadai & Lembar Akad Digital (SBG)**
   - Daftar transaksi aktif/riwayat, rincian pinjaman, jadwal jatuh tempo & batas toleransi lelang, serta popup **Lembar Akad / Surat Bukti Gadai (SBG)** digital.

6. **Kalkulator Gadai & Alat Finansial**
   - Simulasi taksiran & pinjaman gadai terhubung API.
   - 9 kalkulator finansial tambahan: *Break-Even*, *Compounding Interest*, *DSR*, *Early Payment*, *Early Repayment*, *Emergency Fund*, *FIRE*, *Real Yield*, dan *Tax Estimator*.

7. **Cabang, Artikel, Profil & Bantuan**
   - Pencarian daftar cabang terdekat berbasis GPS dan informasi kantor induk.
   - Daftar & detail artikel edukasi/promo, kelengkapan profil (`ProfileCompleteScreen`), edit profil termasuk nama & alamat domisili (`ProfileEditScreen`), ganti password, kebijakan privasi, dan pusat bantuan.

---

## Tech Stack & Dependensi Utama

| Kategori | Paket |
| --- | --- |
| State Management | `flutter_bloc`, `equatable` |
| Networking & Caching | `dio`, `http_parser`, `connectivity_plus`, `shared_preferences`, `flutter_secure_storage` |
| Peta & Lokasi | `flutter_map`, `latlong2`, `geolocator`, `geocoding` |
| Kamera & Pemrosesan Gambar | `camera`, `image_picker`, `image_cropper`, `image`, `photo_view` |
| OCR KTP & Face Detection | `google_mlkit_text_recognition`, `google_mlkit_face_detection`, `ktp_extractor` |
| UI & Utilitas | `google_fonts`, `flutter_svg`, `cached_network_image`, `shimmer`, `intl`, `url_launcher`, `barcode_widget`, `local_auth`, `permission_handler` |

---

## Struktur Direktori

```text
lib/
├── app.dart                         # Root widget & BLoC providers
├── main.dart                        # Entry point & inisialisasi ENV/locale
├── config/
│   ├── app_config.dart              # Base URL per environment (dev/staging/prod)
│   ├── routes/app_routes.dart       # Routing aplikasi
│   └── theme/                       # Warna & tema aplikasi
├── core/
│   ├── constants/                   # Endpoint API, regex/konstanta, storage keys
│   ├── errors/                      # Exceptions & Failures
│   ├── network/                     # ApiClient (Dio + auth interceptor)
│   ├── services/                    # BiometricService, CacheService, KtpOcrService
│   ├── utils/                       # Formatters, Validators, ImageUtils, NavigationHelper
│   └── widgets/                     # Komponen reusable (OsmMapWidget, AppTextField, dll.)
├── data/
│   ├── datasources/                 # Local & Remote datasources
│   ├── models/                      # Model data JSON (User, Transaction, PawnRequest, Branch, dll.)
│   └── repositories/                # Repository layer per modul
└── presentation/
    ├── blocs/                       # Auth, Dashboard, PawnRequest, Transaction, Article BLoC
    └── screens/                     # Layar UI (auth, dashboard, pawn_request, transaction, calculator, branch, profile, dll.)
test/
├── name_validation_test.dart        # Unit test validasi nama bertitel & inisial
├── notification_screen_test.dart    # Widget test halaman notifikasi
├── pawn_request_detail_test.dart    # Widget test detail pengajuan & peta tracking
├── registration_phone_test.dart     # Pengujian format telepon registrasi
└── widget_test.dart
```

---

## Konfigurasi Environment (`ENV`)

Didefinisikan pada `lib/config/app_config.dart` dan `lib/main.dart` melalui `--dart-define`:

| `ENV` | Target API | Keterangan |
| --- | --- | --- |
| `development` | `http://127.0.0.1:8000/api` (Web/Desktop) / `http://10.0.2.2:8000/api` (Emulator Android) | Server Laravel lokal |
| `staging` *(default)* | `https://test.gadaiintira.com/api` | Server testing / Open Testing Play Store |
| `production` | `https://gadaiintira.com/api` | Server produksi |

Override manual juga tersedia lewat `--dart-define=API_URL=http://<ip-lokal>:8000/api`.

---

## Cara Menjalankan & Testing

### 1. Instalasi Dependensi
```powershell
flutter pub get
```

### 2. Menjalankan Aplikasi Lokal
```powershell
# Menjalankan di Chrome / Web Server lokal ke backend Laravel lokal
flutter run -d web-server --web-port 8089 --web-hostname 127.0.0.1 --dart-define=ENV=development

# Menjalankan di emulator/perangkat Android ke staging
flutter run
```

### 3. Analisis & Pengujian
```powershell
# Static analysis
flutter analyze

# Menjalankan seluruh test atau test spesifik
flutter test
flutter test test/name_validation_test.dart
flutter test test/pawn_request_detail_test.dart
```

---

## Build Rilis Google Play Store (`.aab`)

Konfigurasi signing release berada di `android/app/build.gradle.kts` dan membaca `android/key.properties` (`upload-keystore.jks`). Pastikan `version` di `pubspec.yaml` sudah dinaikkan sebelum mem-build rilis baru.

```powershell
# Build untuk Open Testing (default ENV=staging)
flutter build appbundle --release

# Build untuk Production
flutter build appbundle --release --dart-define=ENV=production
```

Output file bundle berada di:
`build/app/outputs/bundle/release/app-release.aab`
