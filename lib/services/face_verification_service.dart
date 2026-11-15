import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'api_service.dart';

/// Verifikasi wajah via backend endpoint yang menjalankan YOLO.
/// Backend harus menyediakan: POST /api/face/verify
/// Request body : { "photo": "data:image/jpeg;base64,..." }
/// Response     : { "faceDetected": true, "confidence": 0.92, "message": "..." }
class FaceVerificationService {
  static Future<FaceVerifyResult> verify(String photoBase64) async {
    final formattedPhoto = photoBase64.startsWith('data:')
        ? photoBase64
        : 'data:image/jpeg;base64,$photoBase64';

    final uri = Uri.parse('${ApiService.baseUrl}/api/face/verify');

    try {
      final response = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'photo': formattedPhoto}),
          )
          .timeout(const Duration(seconds: 15));

      final data = jsonDecode(response.body) as Map<String, dynamic>;

      if (response.statusCode == 200) {
        return FaceVerifyResult(
          faceDetected: data['faceDetected'] as bool? ?? false,
          confidence: (data['confidence'] as num?)?.toDouble() ?? 0.0,
          message: data['message'] as String? ?? '',
        );
      } else {
        final msg = data['message'] as String? ?? 'Verifikasi gagal.';
        throw Exception(msg);
      }
    } catch (e) {
      debugPrint('[FaceVerify] error: $e');
      rethrow;
    }
  }
}

class FaceVerifyResult {
  final bool faceDetected;
  final double confidence;
  final String message;

  const FaceVerifyResult({
    required this.faceDetected,
    required this.confidence,
    required this.message,
  });
}

