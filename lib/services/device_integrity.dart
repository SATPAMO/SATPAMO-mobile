import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Penanda keamanan perangkat dari lapisan Android (tanpa package tambahan).
///
/// Dipakai untuk menolak presensi dari perangkat dengan lokasi tiruan aktif
/// atau yang memasang aplikasi Fake GPS. Nilai ini tetap dikirim ke backend
/// sebagai bukti tambahan; backend tetap memvalidasi ulang.
class DeviceIntegrity {
  static const MethodChannel _channel = MethodChannel('satpamo/security');

  /// Ambil penanda perangkat. Mengembalikan map kosong di platform selain Android.
  static Future<Map<String, dynamic>> collect() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return <String, dynamic>{};
    }

    try {
      final result = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'collectFlags',
      );
      if (result == null) return <String, dynamic>{};
      return result.map((key, value) => MapEntry(key.toString(), value));
    } catch (e) {
      debugPrint('[DeviceIntegrity] collect error: $e');
      return <String, dynamic>{};
    }
  }

  /// Alasan penolakan bila perangkat jelas memakai lokasi tiruan, atau null.
  static String? rejectionReason(Map<String, dynamic> flags) {
    if (flags['mockLocationEnabled'] == true) {
      return 'Aplikasi lokasi tiruan aktif di perangkat. Matikan "Aplikasi lokasi tiruan" di opsi pengembang sebelum presensi.';
    }

    final packages = flags['mockPackages'];
    if (packages is List && packages.isNotEmpty) {
      return 'Terdeteksi aplikasi Fake GPS terpasang (${packages.first}). Copot aplikasi tersebut untuk melanjutkan presensi.';
    }

    return null;
  }
}
