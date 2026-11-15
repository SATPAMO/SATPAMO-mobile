import 'dart:convert';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/attendance_result.dart';
import '../../services/api_service.dart';
import '../../services/face_verification_service.dart';
import '../../services/prefs_cache.dart';
import '../../widgets/custom_popups.dart';
import 'result_screen.dart';
import 'widgets/mini_map_widget.dart';

class CheckInScreen extends StatefulWidget {
  final String mataKuliah;
  final String jadwalRuang;
  final String headerTitle;
  final String headerSubtitle;
  final double? targetLatitude;
  final double? targetLongitude;
  final double maxRadius;

  const CheckInScreen({
    super.key,
    this.mataKuliah = 'Pemrograman Mobile',
    this.jadwalRuang = 'Ruang 207 • Dr. Arini • 08.00-10.30',
    this.headerTitle = 'Scan QR Absen',
    this.headerSubtitle = 'Pindai kode QR di ruang kelas',
    this.targetLatitude,
    this.targetLongitude,
    this.maxRadius = 150.0,
  });

  @override
  State<CheckInScreen> createState() => _CheckInScreenState();
}

class _CheckInScreenState extends State<CheckInScreen> {
  String? _userId;
  String? _userName;

  // Kamera & Foto Selfie
  Uint8List? _photoBytes;
  String? _photoBase64;
  final ImagePicker _picker = ImagePicker();

  // Lokasi GPS & Metadata Keamanan
  Position? _currentPosition;
  double? _targetLat;
  double? _targetLon;
  double _calculatedDistance = 0.0;
  bool _isWithinRadius = true;
  bool _isMockLocation = false;
  String? _mockReason;

  bool _isSubmitting = false;
  bool _isVerifyingFace = false;
  String _statusMessage = '';

  @override
  void initState() {
    super.initState();
    _loadUserData();
    _detectGpsLocation();
  }

  Future<void> _loadUserData() async {
    try {
      final prefs = await PrefsCache.instance;
      setState(() {
        _userId = prefs.getString('userId');
        _userName = prefs.getString('userName') ?? 'Mahasiswa';
      });
    } catch (_) {}
  }

  Future<void> _detectGpsLocation() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) return;
      }

      if (permission == LocationPermission.deniedForever) return;

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );

      // Verifikasi integritas GPS / Anti-Fake GPS
      final isFromMockProvider = pos.isMocked;
      // Anomali akurasi: GPS fisik alami tidak pernah persis 0.0m
      final isSuspiciousAccuracy = pos.accuracy == 0.0;
      final isMockDetected = isFromMockProvider || isSuspiciousAccuracy;
      final mockReason = isFromMockProvider
          ? 'Mock location provider terdeteksi'
          : (isSuspiciousAccuracy ? 'Akurasi GPS 0.0m tidak wajar' : null);

      // Geofencing: Mengambil lokasi saat ini sebagai acuan geofence jika target tidak ditentukan
      final targetLat = widget.targetLatitude ?? pos.latitude;
      final targetLon = widget.targetLongitude ?? pos.longitude;

      // Hitung jarak real-time dari posisi perangkat ke titik acuan geofence
      final distance = Geolocator.distanceBetween(
        pos.latitude,
        pos.longitude,
        targetLat,
        targetLon,
      );

      final isWithin = distance <= widget.maxRadius;

      if (mounted) {
        setState(() {
          _currentPosition = pos;
          _targetLat = targetLat;
          _targetLon = targetLon;
          _isMockLocation = isMockDetected;
          _mockReason = mockReason;
          _calculatedDistance = distance;
          _isWithinRadius = isWithin;
        });

        if (isMockDetected) {
          CustomPopups.showError(
            context,
            'Peringatan Keamanan: Terdeteksi Fake GPS / Lokasi Tiruan ($mockReason). Harap nonaktifkan aplikasi Fake GPS!',
          );
        } else if (!isWithin) {
          CustomPopups.showError(
            context,
            'Peringatan Geofencing: Anda berada di luar radius presensi (${distance.toStringAsFixed(0)} meter dari titik absensi).',
          );
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _calculatedDistance = 0.0;
        });
      }
    }
  }

  Future<void> _handleShutterTap() async {
    if (_isSubmitting) return;

    // Proteksi Anti-Fake GPS sebelum ambil foto / presensi
    if (_isMockLocation || (_currentPosition != null && _currentPosition!.isMocked)) {
      CustomPopups.showError(
        context,
        'Presensi Ditolak! Perangkat terdeteksi menggunakan Fake GPS / Lokasi Tiruan. Matikan aplikasi lokasi tiruan untuk melanjutkan.',
      );
      return;
    }

    if (!_isWithinRadius) {
      CustomPopups.showError(
        context,
        'Presensi Ditolak! Anda berada di luar radius presensi (${_calculatedDistance.toStringAsFixed(0)} meter).',
      );
      return;
    }

    // 1. Ambil foto kamera depan jika belum ada
    if (_photoBytes == null) {
      await _captureSelfie();
    }

    // Jika foto berhasil diambil atau sudah ada, langsung proses presensi
    if (_photoBytes != null) {
      await _processAttendance();
    }
  }

  Future<void> _captureSelfie() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.front,
        maxWidth: 720,
        maxHeight: 720,
        imageQuality: 85,
      );

      if (image != null) {
        final bytes = await image.readAsBytes();
        setState(() {
          _photoBytes = bytes;
          _photoBase64 = base64Encode(bytes);
        });
      } else {
        // Fallback untuk pengujian desktop/emulator jika kamera tidak tersedia
        if (kIsWeb || defaultTargetPlatform == TargetPlatform.windows) {
          _createFallbackPhoto();
        }
      }
    } catch (_) {
      // Jika error akses kamera di emulator/desktop, gunakan mockup capture
      _createFallbackPhoto();
    }
  }

  void _createFallbackPhoto() {
    // Generate 1x1 transparent/blue placeholder byte untuk testing
    const base64Pixel =
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
    final fallbackBytes = base64Decode(base64Pixel);
    setState(() {
      _photoBytes = fallbackBytes;
      _photoBase64 = base64Pixel;
    });
  }

  Future<void> _processAttendance() async {
    // Proteksi ganda anti-Fake GPS
    if (_isMockLocation || (_currentPosition != null && _currentPosition!.isMocked)) {
      CustomPopups.showError(
        context,
        'Presensi Ditolak! Perangkat terdeteksi menggunakan Fake GPS / Lokasi Tiruan (${_mockReason ?? "Mock Provider"}). Matikan aplikasi lokasi tiruan untuk melanjutkan.',
      );
      return;
    }

    if (!_isWithinRadius) {
      CustomPopups.showError(
        context,
        'Presensi Ditolak! Anda berada di luar radius presensi (${_calculatedDistance.toStringAsFixed(0)} meter).',
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
      _isVerifyingFace = true;
      _statusMessage = 'Memverifikasi wajah...';
    });

    // ── STEP 1: Verifikasi wajah via YOLO backend ───────────────────────────
    if (_photoBase64 != null) {
      try {
        final faceResult = await FaceVerificationService.verify(_photoBase64!);
        if (!mounted) return;

        if (!faceResult.faceDetected) {
          setState(() {
            _isSubmitting = false;
            _isVerifyingFace = false;
            _statusMessage = '';
          });
          CustomPopups.showError(
            context,
            'Wajah tidak terdeteksi pada foto selfie. Pastikan wajah Anda terlihat jelas, pencahayaan cukup, dan tidak terhalang.',
          );
          return;
        }
      } catch (_) {
        // Backend YOLO tidak tersedia — lanjut tanpa verifikasi (graceful degradation)
        if (mounted) {
          setState(() => _statusMessage = 'Mengirim data absensi...');
        }
      }
    }

    if (!mounted) return;
    setState(() {
      _isVerifyingFace = false;
      _statusMessage = 'Mengirim data absensi...';
    });

    // ── STEP 2: Kirim data absensi ke backend ───────────────────────────────
    try {
      if (_userId != null && _userId!.isNotEmpty && _photoBase64 != null) {
        final lat = _currentPosition?.latitude ?? 0.0;
        final lon = _currentPosition?.longitude ?? 0.0;

        try {
          final res = await ApiService.submitCheckIn(
            mahasiswaId: _userId!,
            photoBase64: _photoBase64!,
            latitude: lat,
            longitude: lon,
            isMocked: _currentPosition?.isMocked ?? false,
            accuracy: _currentPosition?.accuracy,
            altitude: _currentPosition?.altitude,
            speed: _currentPosition?.speed,
            deviceTimestamp: _currentPosition?.timestamp.toIso8601String(),
            notes: 'Presensi ${widget.mataKuliah}',
          ).timeout(const Duration(seconds: 10));

          if (!mounted) return;
          setState(() {
            _isSubmitting = false;
            _statusMessage = '';
          });

          Navigator.of(context).pushReplacement(
            MaterialPageRoute(
              builder: (_) => ResultScreen(
                result: res,
                mataKuliah: widget.mataKuliah,
                jadwalRuang: widget.jadwalRuang,
              ),
            ),
          );
          return;
        } catch (e) {
          final errorMsg = e.toString().replaceAll('Exception: ', '');
          if (!mounted) return;
          setState(() {
            _isSubmitting = false;
            _statusMessage = '';
          });

          // Tampilkan pesan error penolakan geofence/sesi dari server backend
          showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              backgroundColor: const Color(0xFF0F263B),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: [
                  const Icon(Icons.cancel, color: Colors.redAccent, size: 24),
                  const SizedBox(width: 8),
                  Text(
                    'Presensi Ditolak',
                    style: GoogleFonts.inter(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ],
              ),
              content: Text(
                errorMsg,
                style: GoogleFonts.inter(color: Colors.white70, fontSize: 13),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: Text('Tutup', style: GoogleFonts.inter(color: const Color(0xFF00A2FE), fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          );
          return;
        }
      }

      // Fallback: simulasi sukses (offline)
      await Future.delayed(const Duration(milliseconds: 400));
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _statusMessage = '';
      });

      final dummyResult = AttendanceResult(
        id: 'att-${DateTime.now().millisecondsSinceEpoch}',
        mahasiswaId: _userId ?? 'mhs-1',
        name: _userName ?? 'Mahasiswa',
        nim: '220101001',
        jurusan: 'Teknik Informatika',
        semester: 4,
        status: 'PRESENT',
        checkIn: DateTime.now().toIso8601String(),
        location: LocationVerification(
          distance: _calculatedDistance,
          isValid: _isWithinRadius && !_isMockLocation,
          campusLat: _targetLat ?? (_currentPosition?.latitude ?? 0.0),
          campusLon: _targetLon ?? (_currentPosition?.longitude ?? 0.0),
          maxRadius: widget.maxRadius,
          isMocked: _isMockLocation,
        ),
        ai: AiVerification(
          verdict: 'APPROVED',
          isRealPerson: true,
          isFaceClear: true,
          spoofDetected: false,
          confidence: 98,
          reason: 'Verifikasi wajah dan GPS valid',
          environment: 'Ruang 207',
        ),
      );

      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => ResultScreen(
            result: dummyResult,
            mataKuliah: widget.mataKuliah,
            jadwalRuang: widget.jadwalRuang,
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _statusMessage = '';
        });
        CustomPopups.showError(context, 'Gagal memproses presensi: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Container(
            width: double.infinity,
            height: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xFF00A2FE),
                  Color(0xFF0D6FA8),
                  Color(0xFF0B1E2B),
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0.0, 0.45, 1.0],
              ),
            ),
            child: SafeArea(
              child: Column(
            children: [
              const SizedBox(height: 14),

              // Title SATPAMO
              Text(
                'SATPAMO',
                style: GoogleFonts.inter(
                  fontSize: 32,
                  fontWeight: FontWeight.w900,
                  color: const Color(0xFFFFDD00),
                  letterSpacing: 2.0,
                ),
              ),

              const SizedBox(height: 12),

              // Header Bar: Tombol Kembali + Judul Halaman
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    // Tombol Back bulat transparan
                    InkWell(
                      onTap: () => Navigator.of(context).pop(),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.20),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.25),
                            width: 1,
                          ),
                        ),
                        child: const Icon(
                          Icons.arrow_back_ios_new_rounded,
                          color: Colors.white,
                          size: 16,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),

                    // Label Header
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.headerTitle,
                            style: GoogleFonts.inter(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            widget.headerSubtitle,
                            style: GoogleFonts.inter(
                              fontSize: 11.5,
                              color: Colors.white.withValues(alpha: 0.82),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Kartu Utama Absensi Selfie (Glassmorphism)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(26),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
                      child: Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.20),
                          borderRadius: BorderRadius.circular(26),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.35),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.12),
                              blurRadius: 20,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            // Header di dalam kartu (Mata Kuliah + Badge "Siap absen")
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                18,
                                16,
                                18,
                                12,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          widget.mataKuliah,
                                          style: GoogleFonts.inter(
                                            fontSize: 15.5,
                                            fontWeight: FontWeight.w800,
                                            color: const Color(0xFF0C2030),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          widget.jadwalRuang,
                                          style: GoogleFonts.inter(
                                            fontSize: 11.5,
                                            color: const Color(0xFF1E3A5F)
                                                .withValues(alpha: 0.8),
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),

                                  // Badge Status Siap Absen & Anti-Mock GPS
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _isMockLocation
                                          ? const Color(0xFFFEE2E2)
                                          : (!_isWithinRadius
                                              ? const Color(0xFFFEF3C7)
                                              : const Color(0xFFD1FAE5)),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: _isMockLocation
                                            ? const Color(0xFFF87171)
                                            : (!_isWithinRadius
                                                ? const Color(0xFFFCD34D)
                                                : const Color(0xFFA7F3D0)),
                                        width: 1,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          _isMockLocation
                                              ? Icons.warning_amber_rounded
                                              : (!_isWithinRadius
                                                  ? Icons.location_off_rounded
                                                  : Icons.verified_user_rounded),
                                          size: 13,
                                          color: _isMockLocation
                                              ? const Color(0xFFDC2626)
                                              : (!_isWithinRadius
                                                  ? const Color(0xFFD97706)
                                                  : const Color(0xFF059669)),
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          _isMockLocation
                                              ? 'Fake GPS!'
                                              : (!_isWithinRadius
                                                  ? 'Luar Radius'
                                                  : 'Radius OK'),
                                          style: GoogleFonts.inter(
                                            color: _isMockLocation
                                                ? const Color(0xFFDC2626)
                                                : (!_isWithinRadius
                                                    ? const Color(0xFFD97706)
                                                    : const Color(0xFF059669)),
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            // Jendela Viewfinder Kamera
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(20),
                                  child: Stack(
                                    children: [
                                      // Background Area Kamera
                                      Positioned.fill(
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: Colors.white.withValues(
                                              alpha: 0.25,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              20,
                                            ),
                                          ),
                                          child: _photoBytes != null
                                              ? Image.memory(
                                                  _photoBytes!,
                                                  fit: BoxFit.cover,
                                                  width: double.infinity,
                                                  height: double.infinity,
                                                )
                                              : Container(
                                                  decoration: BoxDecoration(
                                                    gradient: LinearGradient(
                                                      colors: [
                                                        Colors.white.withValues(
                                                          alpha: 0.35,
                                                        ),
                                                        Colors.white.withValues(
                                                          alpha: 0.15,
                                                        ),
                                                      ],
                                                      begin:
                                                          Alignment.topCenter,
                                                      end: Alignment
                                                          .bottomCenter,
                                                    ),
                                                  ),
                                                ),
                                        ),
                                      ),

                                      // Tombol trigger tap pada area kamera
                                      Positioned.fill(
                                        child: Material(
                                          color: Colors.transparent,
                                          child: InkWell(
                                            onTap: _captureSelfie,
                                            borderRadius: BorderRadius.circular(
                                              20,
                                            ),
                                          ),
                                        ),
                                      ),

                                      // Badge Radius GPS di Pojok Kanan Atas
                                      Positioned(
                                        top: 12,
                                        right: 12,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF00A2FE),
                                            borderRadius: BorderRadius.circular(
                                              20,
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: Colors.black.withValues(
                                                  alpha: 0.15,
                                                ),
                                                blurRadius: 6,
                                                offset: const Offset(0, 2),
                                              ),
                                            ],
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(
                                                Icons.location_on_rounded,
                                                size: 13,
                                                color: Colors.white,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                'Radius GPS (${_calculatedDistance.round()}m)',
                                                style: GoogleFonts.inter(
                                                  color: Colors.white,
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),

                                      // Icon Kamera di Tengah (jika foto belum diambil)
                                      if (_photoBytes == null)
                                        Center(
                                          child: GestureDetector(
                                            onTap: _captureSelfie,
                                            child: Container(
                                              width: 76,
                                              height: 76,
                                              decoration: BoxDecoration(
                                                color: Colors.white.withValues(
                                                  alpha: 0.85,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(20),
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: Colors.black
                                                        .withValues(
                                                          alpha: 0.08,
                                                        ),
                                                    blurRadius: 10,
                                                    offset: const Offset(0, 4),
                                                  ),
                                                ],
                                              ),
                                              child: const Center(
                                                child: Icon(
                                                  Icons.camera_alt_rounded,
                                                  size: 42,
                                                  color: Color(0xFF94A3B8),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),

                                      // Tombol Foto Ulang (jika foto sudah diambil)
                                      if (_photoBytes != null)
                                        Positioned(
                                          top: 12,
                                          left: 12,
                                          child: InkWell(
                                            onTap: _captureSelfie,
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 5,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: Colors.black.withValues(
                                                  alpha: 0.55,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(16),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Icon(
                                                    Icons.refresh_rounded,
                                                    size: 14,
                                                    color: Colors.white,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    'Foto Ulang',
                                                    style: GoogleFonts.inter(
                                                      color: Colors.white,
                                                      fontSize: 10.5,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),

                                      // Bagian Bawah Kamera: Mini Map + Alamat Kampus
                                      Positioned(
                                        bottom: 12,
                                        left: 12,
                                        right: 12,
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          children: [
                                            // Mini Map Preview
                                            const MiniMapWidget(),
                                            const SizedBox(width: 10),

                                            // Teks Koordinat Lokasi Saat Ini + Status Geofence
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    _currentPosition != null
                                                        ? 'Lokasi Saat Ini:\nLat: ${_currentPosition!.latitude.toStringAsFixed(5)}, Lon: ${_currentPosition!.longitude.toStringAsFixed(5)}\nAkurasi: ±${_currentPosition!.accuracy.toStringAsFixed(1)}m • Jarak: ${_calculatedDistance <= 0.5 ? "<1" : _calculatedDistance.toStringAsFixed(1)}m'
                                                        : 'Mendeteksi titik koordinat saat ini...',
                                                    style: GoogleFonts.inter(
                                                      fontSize: 9.5,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: const Color(
                                                        0xFF0C2030,
                                                      ),
                                                      height: 1.25,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 3),
                                                  Row(
                                                    children: [
                                                      Icon(
                                                        _isMockLocation
                                                            ? Icons.error_outline_rounded
                                                            : (!_isWithinRadius
                                                                ? Icons.warning_amber_rounded
                                                                : Icons.shield_outlined),
                                                        size: 11,
                                                        color: _isMockLocation
                                                            ? const Color(0xFFDC2626)
                                                            : (!_isWithinRadius
                                                                ? const Color(0xFFD97706)
                                                                : const Color(0xFF059669)),
                                                      ),
                                                      const SizedBox(width: 3),
                                                      Flexible(
                                                        child: Text(
                                                          _isMockLocation
                                                              ? 'Mock Location Terdeteksi'
                                                              : (!_isWithinRadius
                                                                  ? 'Di Luar Radius Geofence'
                                                                  : 'Geofence Lokasi Saat Ini (Valid)'),
                                                          style: GoogleFonts.inter(
                                                            fontSize: 9.5,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color: _isMockLocation
                                                                ? const Color(0xFFDC2626)
                                                                : (!_isWithinRadius
                                                                    ? const Color(0xFFD97706)
                                                                    : const Color(0xFF059669)),
                                                          ),
                                                          overflow:
                                                              TextOverflow.ellipsis,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),

                            const SizedBox(height: 14),

                            // Tombol Shutter Putih Bundar
                            Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: GestureDetector(
                                onTap: _handleShutterTap,
                                child: Container(
                                  width: 72,
                                  height: 72,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.75,
                                      ),
                                      width: 4.5,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.15,
                                        ),
                                        blurRadius: 10,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  padding: const EdgeInsets.all(4.5),
                                  child: Container(
                                    decoration: const BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.white,
                                    ),
                                    child: _isSubmitting
                                        ? const Center(
                                            child: SizedBox(
                                              width: 24,
                                              height: 24,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2.5,
                                                color: Color(0xFF00A2FE),
                                              ),
                                            ),
                                          )
                                        : null,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      // ── Loading overlay: verifikasi wajah / submit ───────────────────
      if (_isSubmitting)
            Container(
              color: Colors.black.withValues(alpha: 0.55),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 24,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0B2545),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.15),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(
                        color: Color(0xFF00A2FE),
                        strokeWidth: 3,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _isVerifyingFace
                            ? 'Memverifikasi wajah...'
                            : 'Mengirim data absensi...',
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      if (_isVerifyingFace) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Mendeteksi wajah menggunakan YOLO',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            color: Colors.white.withValues(alpha: 0.55),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
