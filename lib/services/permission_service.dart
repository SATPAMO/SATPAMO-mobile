import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

import 'first_launch_service.dart';

class PermissionService {
  /// Tampilkan dialog izin jika baru pertama kali buka app.
  /// Panggil dari initState dengan addPostFrameCallback.
  static Future<void> showIfNeeded(BuildContext context) async {
    final isFirst = await FirstLaunchService.isFirstLaunch();
    if (!isFirst) return;
    if (!context.mounted) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const _PermissionDialog(),
    );
  }
}

class _PermissionDialog extends StatefulWidget {
  const _PermissionDialog();

  @override
  State<_PermissionDialog> createState() => _PermissionDialogState();
}

class _PermissionDialogState extends State<_PermissionDialog> {
  bool _locationGranted = false;
  bool _cameraGranted = false;
  bool _isRequesting = false;

  Future<void> _requestAll() async {
    if (_isRequesting) return;
    setState(() => _isRequesting = true);

    // Lokasi
    var locPerm = await Geolocator.checkPermission();
    if (locPerm == LocationPermission.denied ||
        locPerm == LocationPermission.deniedForever) {
      locPerm = await Geolocator.requestPermission();
    }
    final locOk = locPerm == LocationPermission.always ||
        locPerm == LocationPermission.whileInUse;

    // Kamera — trigger via image_picker
    bool camOk = false;
    try {
      await ImagePicker().pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.front,
        maxWidth: 1,
        maxHeight: 1,
        imageQuality: 1,
      );
      camOk = true;
    } catch (_) {
      camOk = false;
    }

    if (!mounted) return;
    setState(() {
      _locationGranted = locOk;
      _cameraGranted = camOk;
      _isRequesting = false;
    });

    if (locOk && camOk) {
      await FirstLaunchService.markPermissionsGranted();
      if (!mounted) return;
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final allGranted = _locationGranted && _cameraGranted;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      backgroundColor: const Color(0xFF0B2545),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset('assets/images/logo.png', width: 70, height: 70),
            const SizedBox(height: 14),
            Text(
              'Izin Diperlukan',
              style: GoogleFonts.inter(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'SATPAMO memerlukan akses kamera dan lokasi untuk fitur presensi.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 13,
                color: Colors.white.withValues(alpha: 0.65),
                height: 1.5,
              ),
            ),
            const SizedBox(height: 20),
            _PermissionRow(
              icon: Icons.location_on_rounded,
              label: 'Lokasi',
              desc: 'Verifikasi geofence saat absensi',
              granted: _locationGranted,
            ),
            const SizedBox(height: 10),
            _PermissionRow(
              icon: Icons.camera_alt_rounded,
              label: 'Kamera',
              desc: 'Foto selfie verifikasi wajah',
              granted: _cameraGranted,
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: _isRequesting ? null : _requestAll,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1D6AE5),
                  foregroundColor: Colors.white,
                  disabledBackgroundColor:
                      const Color(0xFF1D6AE5).withValues(alpha: 0.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  elevation: 0,
                ),
                child: _isRequesting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.5,
                        ),
                      )
                    : Text(
                        allGranted ? 'Lanjut' : 'Berikan Izin',
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _isRequesting
                  ? null
                  : () async {
                      await FirstLaunchService.markPermissionsGranted();
                      if (context.mounted) Navigator.of(context).pop();
                    },
              child: Text(
                'Lewati',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: Colors.white.withValues(alpha: 0.45),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({
    required this.icon,
    required this.label,
    required this.desc,
    required this.granted,
  });

  final IconData icon;
  final String label;
  final String desc;
  final bool granted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: granted
              ? const Color(0xFF34D399).withValues(alpha: 0.5)
              : Colors.white.withValues(alpha: 0.12),
        ),
      ),
      child: Row(
        children: [
          Icon(
            granted ? Icons.check_circle_rounded : icon,
            color: granted ? const Color(0xFF34D399) : Colors.white60,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                Text(
                  desc,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    color: Colors.white.withValues(alpha: 0.55),
                  ),
                ),
              ],
            ),
          ),
          if (granted)
            Text(
              'OK',
              style: GoogleFonts.inter(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF34D399),
              ),
            ),
        ],
      ),
    );
  }
}

