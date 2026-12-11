import 'dart:convert';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../services/api_service.dart';
import '../../services/device_integrity.dart';
import '../../services/notification_service.dart';
import '../../services/prefs_cache.dart';
import '../../widgets/custom_popups.dart';
import 'result_screen.dart';

class ScanQrScreen extends StatefulWidget {
  const ScanQrScreen({
    super.key,
    this.mataKuliah = 'Presensi QR Kelas',
    this.jadwalRuang = 'Pindai QR dari layar dosen',
    this.kelasId,
  });

  final String mataKuliah;
  final String jadwalRuang;
  final String? kelasId;

  @override
  State<ScanQrScreen> createState() => _ScanQrScreenState();
}

class _ScanQrScreenState extends State<ScanQrScreen>
    with SingleTickerProviderStateMixin {
  late final MobileScannerController _scannerController;
  late final AnimationController _laserController;
  late final Animation<double> _laserAnimation;

  bool _isProcessing = false;
  bool _isScannerSupported = true;
  String? _cameraErrorMessage;
  String? _lastScannedRaw;
  DateTime? _lastScanAt;

  Position? _currentPosition;
  bool _isMockLocation = false;

  @override
  void initState() {
    super.initState();

    _isScannerSupported =
        !kIsWeb && defaultTargetPlatform != TargetPlatform.windows;

    _scannerController = MobileScannerController(
      formats: const [BarcodeFormat.qrCode],
      detectionSpeed: DetectionSpeed.noDuplicates,
      facing: CameraFacing.back,
      autoStart: false,
    );

    _laserController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);

    _laserAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _laserController, curve: Curves.easeInOut),
    );

    if (_isScannerSupported) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _startScannerSafely();
      });
    }
    _fetchLocationSilently(requestIfDenied: false);
  }

  @override
  void dispose() {
    _laserController.dispose();
    _scannerController.dispose();
    super.dispose();
  }

  Future<void> _startScannerSafely() async {
    if (!mounted || !_isScannerSupported) return;
    try {
      await _scannerController.start();
    } on MissingPluginException {
      if (mounted) {
        setState(() {
          _cameraErrorMessage = 'Plugin kamera belum terpasang di APK. Silakan rebuild/install ulang aplikasi.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _cameraErrorMessage = 'Gagal memulai kamera: $e';
        });
      }
    }
  }

  Future<void> _fetchLocationSilently({bool requestIfDenied = false}) async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        if (!requestIfDenied) return;
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );

      if (!mounted) return;
      setState(() {
        _currentPosition = pos;
        _isMockLocation = pos.isMocked || pos.accuracy == 0.0;
      });
    } catch (e) {
      debugPrint('[ScanQrScreen] Location prefetch error: $e');
    }
  }

  Future<Position?> _ensureCurrentPosition() async {
    if (_currentPosition != null) return _currentPosition;
    await _fetchLocationSilently(requestIfDenied: true);
    return _currentPosition;
  }

  void _onBarcodeDetected(BarcodeCapture capture) {
    if (_isProcessing) return;

    String? rawValue;
    for (final barcode in capture.barcodes) {
      final val = barcode.rawValue?.trim();
      if (val != null && val.isNotEmpty) {
        rawValue = val;
        break;
      }
    }
    if (rawValue == null) return;

    // Hindari spam request untuk QR yang sama dalam 3 detik setelah error
    final now = DateTime.now();
    if (_lastScannedRaw == rawValue &&
        _lastScanAt != null &&
        now.difference(_lastScanAt!).inSeconds < 3) {
      return;
    }
    _lastScannedRaw = rawValue;
    _lastScanAt = now;

    _submitAttendance(qrCode: rawValue);
  }

  Future<void> _submitAttendance({String? qrCode, String? pin}) async {
    if (_isProcessing) return;

    final cleanQr = qrCode?.trim();
    final cleanPin = pin?.trim();
    if ((cleanQr == null || cleanQr.isEmpty) &&
        (cleanPin == null || cleanPin.isEmpty)) {
      CustomPopups.showError(context, 'Kode QR atau PIN tidak boleh kosong.');
      return;
    }

    // Validasi cepat di sisi client jika QR berupa JSON agar QR asing langsung ditolak
    String displayMatkul = widget.mataKuliah;
    String displayRuang = widget.jadwalRuang;
    String? resolvedKelasId = widget.kelasId;

    if (cleanQr != null && cleanQr.startsWith('{')) {
      try {
        final decoded = jsonDecode(cleanQr);
        if (decoded is Map<String, dynamic>) {
          if (decoded['app'] != 'SATPAMO') {
            CustomPopups.showError(
              context,
              'QR code ini bukan kode presensi SATPAMO.',
            );
            return;
          }
          if (decoded['kelas'] != null &&
              decoded['kelas'].toString().isNotEmpty &&
              decoded['kelas'].toString() != 'Tidak Ada Sesi Terjadwal') {
            displayMatkul = decoded['kelas'].toString();
          }
          if (decoded['ruang'] != null &&
              decoded['ruang'].toString().isNotEmpty) {
            displayRuang = decoded['ruang'].toString();
          }
          if (decoded['kelasId'] != null &&
              decoded['kelasId'].toString().isNotEmpty) {
            resolvedKelasId = decoded['kelasId'].toString();
          }
        }
      } catch (_) {
        CustomPopups.showError(context, 'Format kode QR tidak dapat dibaca.');
        return;
      }
    }

    setState(() => _isProcessing = true);

    if (_isScannerSupported) {
      try {
        await _scannerController.stop();
      } catch (_) {}
    }

    try {
      final prefs = await PrefsCache.instance;
      final userId = prefs.getString('userId');
      if (userId == null || userId.isEmpty) {
        throw Exception('Sesi login tidak ditemukan. Silakan login ulang.');
      }

      final pos = await _ensureCurrentPosition();
      if (_isMockLocation ||
          (pos != null && (pos.isMocked || pos.accuracy == 0.0))) {
        throw Exception(
          'Terdeteksi Fake GPS / lokasi tiruan. Matikan Fake GPS terlebih dahulu.',
        );
      }

      final deviceFlags = await DeviceIntegrity.collect();
      if (!mounted) return;
      final deviceRejection = DeviceIntegrity.rejectionReason(deviceFlags);
      if (deviceRejection != null) {
        throw Exception(deviceRejection);
      }

      final result = await ApiService.submitQrCheckIn(
        mahasiswaId: userId,
        qrCode: cleanQr,
        pin: cleanPin,
        kelasId: resolvedKelasId,
        latitude: pos?.latitude,
        longitude: pos?.longitude,
        isMocked: pos?.isMocked ?? false,
        accuracy: pos?.accuracy,
        deviceTimestamp: pos?.timestamp.toIso8601String(),
        deviceFlags: deviceFlags,
      );

      if (!mounted) return;
      NotificationService.syncFromBackend(showLocalAlerts: true);
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => ResultScreen(
            result: result,
            mataKuliah: displayMatkul,
            jadwalRuang: displayRuang,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isProcessing = false);
      if (_isScannerSupported) {
        try {
          await _scannerController.start();
        } catch (_) {}
      }
      if (!mounted) return;
      final msg = e.toString().replaceFirst('Exception: ', '');
      CustomPopups.showError(context, msg);
    }
  }

  Future<void> _retryCamera() async {
    setState(() => _cameraErrorMessage = null);
    await _startScannerSafely();
  }

  // Dialog untuk opsi: "Masukkan kode QR manual"
  Future<void> _showManualQrDialog() async {
    final text = await showDialog<String>(
      context: context,
      builder: (_) => const _ManualQrDialog(),
    );
    if (!mounted) return;
    if (text != null && text.isNotEmpty) {
      _submitAttendance(qrCode: text);
    }
  }

  // Bottom sheet untuk opsi: "Masukkan Kode Presensi 5-Digit"
  Future<void> _showPinDialog() async {
    final code = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _PinInputSheet(),
    );
    if (!mounted || code == null) return;
    if (code.length < 5) {
      CustomPopups.showError(
        context,
        'Masukkan 5 digit kode PIN dari layar dosen.',
      );
      return;
    }
    _submitAttendance(pin: code);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF00A2FE), Color(0xFF0D6FA8), Color(0xFF071926)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0.0, 0.40, 1.0],
          ),
        ),
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
              Center(
                child: Text(
                  'SATPAMO',
                  style: GoogleFonts.inter(
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    color: const Color(0xFFFFDD00),
                    letterSpacing: 1.2,
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // Header Bar: Tombol Kembali & Judul "Scan QR Absen"
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => Navigator.of(context).pop(),
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.25),
                              width: 1,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.chevron_left_rounded,
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Scan QR Absen',
                            style: GoogleFonts.inter(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            'Pindai kode QR di ruang kelas',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w400,
                              color: const Color(0xFFD0EEFF),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // Main Glass Card Container
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.28),
                            width: 1.2,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Baris Info Matkul & Badge Status
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        widget.mataKuliah,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.inter(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800,
                                          color: const Color(0xFF0F172A),
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        widget.jadwalRuang,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.inter(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w500,
                                          color: const Color(0xFF334155),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _cameraErrorMessage == null
                                        ? const Color(0xFFDCFCE7)
                                        : const Color(0xFFFEE2E2),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: _cameraErrorMessage == null
                                          ? const Color(0xFF86EFAC)
                                          : const Color(0xFFFCA5A5),
                                      width: 1,
                                    ),
                                  ),
                                  child: Text(
                                    _isProcessing
                                        ? 'Memproses...'
                                        : (_cameraErrorMessage == null
                                              ? 'Kamera siap'
                                              : 'Kamera terkendala'),
                                    style: GoogleFonts.inter(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: _cameraErrorMessage == null
                                          ? const Color(0xFF15803D)
                                          : const Color(0xFFB91C1C),
                                    ),
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 14),

                            // Area Live Camera QR Scanner
                            ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: Container(
                                height: 300,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0B1E2B),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.45),
                                    width: 1.5,
                                  ),
                                ),
                                child: _buildCameraScannerView(),
                              ),
                            ),

                            const SizedBox(height: 14),

                            // Keterangan di bawah scanner
                            Row(
                              children: [
                                Container(
                                  width: 26,
                                  height: 26,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.20),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Icon(
                                    Icons.qr_code_scanner_rounded,
                                    color: Colors.white,
                                    size: 16,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Arahkan kamera ke kode QR pada layar dosen di ruang kelas.',
                                    style: GoogleFonts.inter(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w400,
                                      color: Colors.white.withValues(
                                        alpha: 0.90,
                                      ),
                                      height: 1.3,
                                    ),
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 14),

                            // Pilihan 1: Masukkan kode QR manual
                            Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: _isProcessing
                                    ? null
                                    : _showManualQrDialog,
                                borderRadius: BorderRadius.circular(14),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.25,
                                      ),
                                      width: 1,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 36,
                                        height: 36,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF0284C7),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.keyboard_alt_outlined,
                                          color: Colors.white,
                                          size: 20,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          'Masukkan kode QR manual jika pemindaian tidak berhasil',
                                          style: GoogleFonts.inter(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w500,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),

                            const SizedBox(height: 10),

                            // Pilihan 2: Masukkan Kode Presensi 5-Digit
                            Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: _isProcessing ? null : _showPinDialog,
                                borderRadius: BorderRadius.circular(14),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.25,
                                      ),
                                      width: 1,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 36,
                                        height: 36,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF0284C7),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        alignment: Alignment.center,
                                        child: Text(
                                          'PIN',
                                          style: GoogleFonts.inter(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w900,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Masukkan Kode Presensi 5-Digit',
                                              style: GoogleFonts.inter(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color: Colors.white,
                                              ),
                                            ),
                                            Text(
                                              'PIN darurat dari slide dosen di kelas',
                                              style: GoogleFonts.inter(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w400,
                                                color: Colors.white.withValues(
                                                  alpha: 0.72,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            'Input',
                                            style: GoogleFonts.inter(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: const Color(0xFF38BDF8),
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          const Icon(
                                            Icons.arrow_forward_rounded,
                                            size: 16,
                                            color: Color(0xFF38BDF8),
                                          ),
                                        ],
                                      ),
                                    ],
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
    );
  }

  Widget _buildCameraScannerView() {
    if (!_isScannerSupported) {
      return _buildCameraUnavailableView(
        'Pemindai kamera hanya tersedia di perangkat mobile (Android/iOS). Gunakan opsi Input Kode QR Manual atau PIN 5-Digit di bawah.',
      );
    }

    if (_cameraErrorMessage != null) {
      return _buildCameraUnavailableView(_cameraErrorMessage!);
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        MobileScanner(
          controller: _scannerController,
          onDetect: _onBarcodeDetected,
          placeholderBuilder: (context) => const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: Color(0xFF38BDF8)),
                SizedBox(height: 12),
                Text(
                  'Membuka kamera...',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          errorBuilder: (context, error) {
            final msg = switch (error.errorCode) {
              MobileScannerErrorCode.permissionDenied => 'Izin kamera ditolak. Aktifkan izin kamera di Pengaturan HP Anda.',
              MobileScannerErrorCode.unsupported =>
                'Perangkat ini tidak mendukung pemindai QR.',
              _ => 'Gagal membuka kamera (${error.errorCode.name}).',
            };
            return _buildCameraUnavailableView(msg);
          },
        ),

        // Bingkai target QR & garis pemindai animasi
        IgnorePointer(
          child: Center(
            child: SizedBox(
              width: 190,
              height: 190,
              child: Stack(
                children: [
                  CustomPaint(
                    size: const Size(190, 190),
                    painter: _ScannerFramePainter(),
                  ),
                  if (!_isProcessing)
                    AnimatedBuilder(
                      animation: _laserAnimation,
                      builder: (context, _) {
                        return Positioned(
                          top: 10 + (_laserAnimation.value * 166),
                          left: 10,
                          right: 10,
                          child: Container(
                            height: 2.5,
                            decoration: BoxDecoration(
                              color: const Color(0xFF38BDF8),
                              borderRadius: BorderRadius.circular(2),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF38BDF8)
                                      .withValues(alpha: 0.7),
                                  blurRadius: 8,
                                  spreadRadius: 1,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        ),

        // Tombol Flash & Switch Kamera di pojok atas
        Positioned(
          top: 10,
          right: 10,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ValueListenableBuilder<MobileScannerState>(
                valueListenable: _scannerController,
                builder: (context, state, _) {
                  if (state.torchState == TorchState.unavailable) {
                    return const SizedBox.shrink();
                  }
                  final isOn = state.torchState == TorchState.on;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _ScannerControlButton(
                      icon: isOn
                          ? Icons.flash_on_rounded
                          : Icons.flash_off_rounded,
                      isActive: isOn,
                      onTap: () => _scannerController.toggleTorch(),
                    ),
                  );
                },
              ),
              _ScannerControlButton(
                icon: Icons.flip_camera_ios_rounded,
                onTap: () => _scannerController.switchCamera(),
              ),
            ],
          ),
        ),

        // Overlay loading saat memverifikasi QR ke backend
        if (_isProcessing)
          Container(
            color: Colors.black.withValues(alpha: 0.65),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(color: Color(0xFF38BDF8)),
                  const SizedBox(height: 14),
                  Text(
                    'Memverifikasi presensi...',
                    style: GoogleFonts.inter(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildCameraUnavailableView(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: const Color(0xFFDC2626).withValues(alpha: 0.2),
                shape: BoxShape.circle,
                border: Border.all(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.6),
                ),
              ),
              child: const Icon(
                Icons.no_photography_rounded,
                color: Colors.white,
                size: 28,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'KAMERA TIDAK TERSEDIA',
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 11.5,
                color: Colors.white70,
                height: 1.35,
              ),
            ),
            if (_isScannerSupported) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white54),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: _retryCamera,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: Text(
                  'Coba Lagi',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ScannerControlButton extends StatelessWidget {
  const _ScannerControlButton({
    required this.icon,
    required this.onTap,
    this.isActive = false,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: isActive
                ? const Color(0xFF00A2FE)
                : Colors.black.withValues(alpha: 0.55),
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.35),
              width: 1,
            ),
          ),
          child: Icon(icon, color: Colors.white, size: 20),
        ),
      ),
    );
  }
}

class _ScannerFramePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFFFDD00)
      ..strokeWidth = 3.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const cornerLen = 24.0;
    final w = size.width;
    final h = size.height;

    // Top-left
    canvas.drawPath(
      Path()
        ..moveTo(0, cornerLen)
        ..lineTo(0, 0)
        ..lineTo(cornerLen, 0),
      paint,
    );
    // Top-right
    canvas.drawPath(
      Path()
        ..moveTo(w - cornerLen, 0)
        ..lineTo(w, 0)
        ..lineTo(w, cornerLen),
      paint,
    );
    // Bottom-left
    canvas.drawPath(
      Path()
        ..moveTo(0, h - cornerLen)
        ..lineTo(0, h)
        ..lineTo(cornerLen, h),
      paint,
    );
    // Bottom-right
    canvas.drawPath(
      Path()
        ..moveTo(w - cornerLen, h)
        ..lineTo(w, h)
        ..lineTo(w, h - cornerLen),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ManualQrDialog extends StatefulWidget {
  const _ManualQrDialog();

  @override
  State<_ManualQrDialog> createState() => _ManualQrDialogState();
}

class _ManualQrDialogState extends State<_ManualQrDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF0F263B),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(
        'Input Kode QR Manual',
        style: GoogleFonts.inter(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: 16,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Masukkan kode teks atau token yang tertera dari sesi dosen di kelas.',
            style: GoogleFonts.inter(color: Colors.white70, fontSize: 12),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _controller,
            style: GoogleFonts.inter(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'Contoh: 15710 atau token QR',
              hintStyle: GoogleFonts.inter(color: Colors.white38, fontSize: 13),
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.1),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(
                  color: Colors.white.withValues(alpha: 0.2),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Color(0xFF00A2FE)),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Batal', style: GoogleFonts.inter(color: Colors.white60)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF00A2FE),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: Text(
            'Kirim',
            style: GoogleFonts.inter(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _PinInputSheet extends StatefulWidget {
  const _PinInputSheet();

  @override
  State<_PinInputSheet> createState() => _PinInputSheetState();
}

class _PinInputSheetState extends State<_PinInputSheet> {
  late final List<TextEditingController> _controllers;
  late final List<FocusNode> _focusNodes;

  @override
  void initState() {
    super.initState();
    _controllers = List.generate(5, (_) => TextEditingController());
    _focusNodes = List.generate(5, (_) => FocusNode());
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    for (final f in _focusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        decoration: const BoxDecoration(
          color: Color(0xFF0F263B),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0284C7),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    'PIN',
                    style: GoogleFonts.inter(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 12,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Kode Presensi 5-Digit',
                        style: GoogleFonts.inter(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'PIN cadangan dari layar proyektor dosen di kelas',
                        style: GoogleFonts.inter(
                          color: Colors.white60,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: List.generate(5, (i) {
                return SizedBox(
                  width: 50,
                  height: 56,
                  child: TextField(
                    controller: _controllers[i],
                    focusNode: _focusNodes[i],
                    textAlign: TextAlign.center,
                    keyboardType: TextInputType.number,
                    maxLength: 1,
                    style: GoogleFonts.inter(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                    decoration: InputDecoration(
                      counterText: '',
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: Colors.white.withValues(alpha: 0.25),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(
                          color: Color(0xFF38BDF8),
                          width: 1.5,
                        ),
                      ),
                    ),
                    onChanged: (val) {
                      if (val.isNotEmpty && i < 4) {
                        _focusNodes[i + 1].requestFocus();
                      } else if (val.isEmpty && i > 0) {
                        _focusNodes[i - 1].requestFocus();
                      }
                    },
                  ),
                );
              }),
            ),
            const SizedBox(height: 22),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00A2FE),
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () {
                final code = _controllers.map((c) => c.text).join().trim();
                Navigator.of(context).pop(code);
              },
              child: Text(
                'Verifikasi Presensi',
                style: GoogleFonts.inter(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
