# AGENTS.md

Flutter client (Material 3, Dart ^3.13.1) khusus aplikasi mobile mahasiswa SATPAMO Presensi. Backend Express :3001 di luar repo, tanpa DB lokal.

## Stack
- Core: `camera`, `geolocator`, `http`, `image_picker`, `google_fonts` (Inter), `shared_preferences`, `intl`.
- Jangan tambah package baru tanpa konfirmasi eksplisit.

## Struktur
- `lib/screens/`: UI & alur presensi (`CheckInScreen`, `AbsensiScreen`, `AktivasiScreen`, dll).
- `lib/models/`: Data class, JSON serialization di `fromJson`.
- `lib/services/`: Semua HTTP (`ApiService`), YOLO / face verification client; widget dilarang panggil `http` langsung.
- `test/`: `flutter_test`, pola Arrange-Act-Assert.
- Folder platform (`android/`, `ios/`, dll): Jangan sentuh kecuali diminta spesifik.

## Aturan Kerja
- Widget = class, wajib `const` constructor dan `super.key`.
- Patuhi `analysis_options.yaml` (zero warnings).
- Jangan hardcode credentials / API keys.
- Fix hanya yang diminta, jangan refactor file lain tanpa instruksi.
- Pertahankan kontrak API backend `{ success, data, message }`.
- Respons: 1-2 kalimat padat, direct to the point, tanpa penjelasan bertele-tele.

## Verifikasi
- Jalankan `dart analyze lib` atau `flutter analyze` + test relevan sebelum selesai.

## antislop
- Gunakan skill `antislop` (+ `-ui`, `-layoutmobile`, `-code`) untuk UI/copy/komentar. Langsung pakai tanpa tanya.
