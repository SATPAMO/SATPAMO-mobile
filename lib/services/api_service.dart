import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/mahasiswa.dart';
import '../models/attendance_result.dart';
import '../models/notification_item.dart';
import 'prefs_cache.dart';

class ApiService {
  static const String _envUrl = String.fromEnvironment('API_BASE_URL');

  /// IP Wi-Fi laptop (adapter "Wi-Fi 2"). Bukan IP VMware (192.168.44.1).
  /// HP fisik di Wi-Fi yang sama memakai URL ini jika USB reverse tidak aktif.
  static const String lanUrl = 'http://192.168.100.12:3001';

  static String baseUrl = _initialBaseUrl();
  static String? _authToken;

  static String _stripSlash(String url) =>
      url.endsWith('/') ? url.substring(0, url.length - 1) : url;

  static String _initialBaseUrl() {
    if (_envUrl.isNotEmpty) return _stripSlash(_envUrl);
    if (kIsWeb) return 'http://127.0.0.1:3001';
    if (defaultTargetPlatform == TargetPlatform.android) {
      // HP USB: adb reverse tcp:3001 tcp:3001 → 127.0.0.1 di HP = laptop
      return 'http://127.0.0.1:3001';
    }
    return 'http://127.0.0.1:3001';
  }

  static List<String> candidateUrls() {
    final urls = <String>[];
    void add(String url) {
      final trimmed = _stripSlash(url.trim());
      if (trimmed.isEmpty || urls.contains(trimmed)) return;
      urls.add(trimmed);
    }

    add(_envUrl);
    add(baseUrl);
    add('http://127.0.0.1:3001');
    add('http://localhost:3001');
    if (defaultTargetPlatform == TargetPlatform.android) {
      add('http://10.0.2.2:3001');
    }
    add(lanUrl);
    return urls;
  }

  // ─── Auth helpers ────────────────────────────────────────────────────────────

  static Map<String, String> get _defaultHeaders => {
    'Content-Type': 'application/json',
    if (_authToken != null) 'Authorization': 'Bearer $_authToken',
  };

  static Future<void> loadToken() async {
    final prefs = await PrefsCache.instance;
    _authToken = prefs.getString('token');
    debugPrint(
      '[ApiService] Token loaded: ${_authToken != null ? 'yes' : 'no'}',
    );
  }

  static Future<void> saveToken(String token) async {
    _authToken = token;
    final prefs = await PrefsCache.instance;
    await prefs.setString('token', token);
  }

  static Future<void> clearToken() async {
    _authToken = null;
    final prefs = await PrefsCache.instance;
    await prefs.remove('token');
  }

  static bool get isLoggedIn => _authToken != null;

  // ─── Auth API ────────────────────────────────────────────────────────────────

  static Future<Map<String, dynamic>> login({
    required String identifier,
    required String password,
  }) async {
    Object? lastError;
    final trimmedIdentifier = identifier.trim();

    for (final candidate in candidateUrls()) {
      try {
        final uri = Uri.parse('$candidate/api/auth/login');
        final response = await http
            .post(
              uri,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'identifier': trimmedIdentifier,
                'email': trimmedIdentifier,
                'password': password,
              }),
            )
            .timeout(const Duration(seconds: 10));

        final data = jsonDecode(response.body) as Map<String, dynamic>;

        if (response.statusCode == 200 && data['success'] == true) {
          baseUrl = candidate;
          final token = data['data']?['token'] as String?;
          if (token != null) await saveToken(token);

          final user =
              data['data']?['user'] ??
              data['data']?['mahasiswa'] ??
              data['data'];
          if (user != null) {
            final prefs = await PrefsCache.instance;
            final userId = (user['id'] ?? user['_id'] ?? '') as String;
            if (userId.isNotEmpty) {
              await prefs.setString('userId', userId);
            }
            if (user['name'] != null) {
              await prefs.setString('userName', user['name'] as String);
            }
            if (user['email'] != null) {
              await prefs.setString('userEmail', user['email'] as String);
            } else if (trimmedIdentifier.contains('@')) {
              await prefs.setString('userEmail', trimmedIdentifier);
            }
            if (user['nim'] != null) {
              await prefs.setString('userNim', user['nim'] as String);
            } else if (!trimmedIdentifier.contains('@')) {
              await prefs.setString('userNim', trimmedIdentifier);
            }
            if (user['jurusan'] != null) {
              await prefs.setString('userJurusan', user['jurusan'].toString());
            }
            if (user['semester'] != null) {
              await prefs.setString('userSemester', user['semester'].toString());
            }
          }

          debugPrint('[ApiService] Login mahasiswa berhasil via $candidate');
          return {'success': true, 'data': data['data']};
        } else {
          final String? errorCode = data['code'] as String?;
          final message = data['message'];
          final validationMsg = data['errors'] as List?;
          return {
            'success': false,
            'code': errorCode,
            'message':
                message ??
                (validationMsg is List && validationMsg.isNotEmpty
                    ? validationMsg.first['msg'] as String?
                    : null) ??
                'Email/NIM atau password salah.',
          };
        }
      } catch (e) {
        lastError = e;
        debugPrint('[ApiService] Login gagal di $candidate: $e');
      }
    }

    return {
      'success': false,
      'message': 'Tidak dapat terhubung ke server.\n${lastError ?? ''}',
    };
  }

  /// Minta tautan aktivasi dikirim ke Gmail mahasiswa terdaftar berdasarkan NIM
  static Future<Map<String, dynamic>> requestActivation({
    required String nim,
    String? email,
  }) async {
    Object? lastError;
    for (final candidate in candidateUrls()) {
      try {
        final uri = Uri.parse('$candidate/api/auth/request-activation');
        final payload = <String, dynamic>{
          'nim': nim.trim(),
          if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
        };
        final response = await http
            .post(
              uri,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode(payload),
            )
            .timeout(const Duration(seconds: 10));

        final data = jsonDecode(response.body) as Map<String, dynamic>;
        if (response.statusCode == 200 && data['success'] == true) {
          baseUrl = candidate;
          return data;
        }
        return {
          'success': false,
          'message': data['message'] ?? 'Gagal mengirim tautan aktivasi.',
        };
      } catch (e) {
        lastError = e;
        debugPrint('[ApiService] Gagal request-activation via $candidate: $e');
      }
    }
    return {
      'success': false,
      'message': 'Tidak dapat terhubung ke server: $lastError',
    };
  }

  /// Validasi token aktivasi dari tautan email
  static Future<Map<String, dynamic>> verifyActivationToken(String token) async {
    try {
      final uri = Uri.parse('$baseUrl/api/auth/verify-activation-token');
      final response = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'token': token}),
          )
          .timeout(const Duration(seconds: 10));
      return jsonDecode(response.body) as Map<String, dynamic>;
    } catch (e) {
      debugPrint('[ApiService] verifyActivationToken error: $e');
      return {'success': false, 'message': 'Gagal memverifikasi token: $e'};
    }
  }

  /// Selesaikan aktivasi akun mahasiswa menggunakan token email dan password baru
  static Future<Map<String, dynamic>> activateWithToken({
    required String token,
    required String password,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/api/auth/activate');
      final response = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'token': token, 'password': password}),
          )
          .timeout(const Duration(seconds: 10));
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200 && data['success'] == true) {
        final loginToken = data['data']?['token'] as String?;
        if (loginToken != null) await saveToken(loginToken);
      }
      return data;
    } catch (e) {
      debugPrint('[ApiService] activateWithToken error: $e');
      return {'success': false, 'message': 'Gagal mengaktifkan akun: $e'};
    }
  }

  /// Aktivasi akun mahasiswa baru dengan verifikasi NIM & Nama di database master
  static Future<Map<String, dynamic>> activateMahasiswa({
    required String nim,
    required String name,
    required String email,
    required String password,
  }) async {
    Object? lastError;
    for (final candidate in candidateUrls()) {
      try {
        final uri = Uri.parse('$candidate/api/auth/register-mahasiswa');
        final payload = <String, dynamic>{
          'nim': nim.trim(),
          'name': name.trim(),
          'email': email.trim(),
          'password': password,
        };
        final response = await http
            .post(
              uri,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode(payload),
            )
            .timeout(const Duration(seconds: 10));

        final data = jsonDecode(response.body) as Map<String, dynamic>;
        if (response.statusCode == 200 || response.statusCode == 201) {
          baseUrl = candidate;
          return {
            'success': true,
            'message': data['message'] ?? 'Aktivasi berhasil!',
            'data': data['data'],
          };
        } else {
          return {
            'success': false,
            'message': data['message'] ?? 'Gagal aktivasi akun.',
          };
        }
      } catch (e) {
        lastError = e;
        debugPrint('[ApiService] Gagal aktivasi via $candidate: $e');
      }
    }
    return {
      'success': false,
      'message': 'Tidak dapat terhubung ke server: $lastError',
    };
  }

  /// Kirim ulang tautan verifikasi untuk akun yang sudah aktivasi.
  static Future<Map<String, dynamic>> resendVerification({
    required String nim,
    required String password,
  }) async {
    Object? lastError;
    for (final candidate in candidateUrls()) {
      try {
        final uri = Uri.parse('$candidate/api/auth/resend-verification');
        final response = await http
            .post(
              uri,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'nim': nim.trim(), 'password': password}),
            )
            .timeout(const Duration(seconds: 10));

        final data = jsonDecode(response.body) as Map<String, dynamic>;
        if (response.statusCode == 200 && data['success'] == true) {
          baseUrl = candidate;
          return data;
        }
        return {
          'success': false,
          'message': data['message'] ?? 'Tautan verifikasi gagal dikirim.',
        };
      } catch (e) {
        lastError = e;
        debugPrint('[ApiService] Gagal kirim ulang verifikasi via $candidate: $e');
      }
    }
    return {
      'success': false,
      'message': 'Tidak dapat terhubung ke server: $lastError',
    };
  }

  /// Langkah 1 aktivasi: pastikan NIM terdaftar di database akademik.
  /// Respons sukses berisi nama ter-mask untuk konfirmasi mahasiswa.
  static Future<Map<String, dynamic>> checkNim(String nim) async {
    Object? lastError;
    for (final candidate in candidateUrls()) {
      try {
        final uri = Uri.parse('$candidate/api/auth/check-nim');
        final response = await http
            .post(
              uri,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'nim': nim.trim()}),
            )
            .timeout(const Duration(seconds: 10));

        final data = jsonDecode(response.body) as Map<String, dynamic>;
        if (response.statusCode == 200) {
          baseUrl = candidate;
          return {
            'success': true,
            'message': data['message'] ?? 'NIM ditemukan.',
            'data': data['data'],
          };
        }
        return {
          'success': false,
          'message': data['message'] ?? 'NIM tidak dapat diverifikasi.',
          'code': data['code'],
        };
      } catch (e) {
        lastError = e;
        debugPrint('[ApiService] Gagal cek NIM via $candidate: $e');
      }
    }
    return {
      'success': false,
      'message': 'Tidak dapat terhubung ke server: $lastError',
    };
  }

  static Future<Map<String, dynamic>> getCurrentUser() async {
    if (_authToken == null) {
      await loadToken();
      if (_authToken == null) {
        return {'success': false, 'message': 'Belum login.'};
      }
    }
    try {
      final uri = Uri.parse('$baseUrl/api/auth/me');
      final response = await http
          .get(uri, headers: _defaultHeaders)
          .timeout(const Duration(seconds: 10));
      final data = jsonDecode(response.body) as Map<String, dynamic>;

      if (response.statusCode == 200 && data['success'] == true) {
        final mhs =
            data['data']?['mahasiswa'] ??
            data['data']?['user'] ??
            data['data'];
        if (mhs != null) {
          final prefs = await PrefsCache.instance;
          if (mhs['id'] != null) await prefs.setString('userId', mhs['id'].toString());
          if (mhs['name'] != null) await prefs.setString('userName', mhs['name'].toString());
          if (mhs['nim'] != null) await prefs.setString('userNim', mhs['nim'].toString());
          if (mhs['email'] != null) await prefs.setString('userEmail', mhs['email'].toString());
          if (mhs['jurusan'] != null) await prefs.setString('userJurusan', mhs['jurusan'].toString());
          if (mhs['semester'] != null) await prefs.setString('userSemester', mhs['semester'].toString());
        }
      }
      return data;
    } catch (e) {
      debugPrint('[ApiService] getCurrentUser error: $e');
      return {'success': false, 'message': 'Gagal mengambil data user.'};
    }
  }

  /// Mengambil daftar kelas yang diikuti oleh mahasiswa login
  static Future<List<Map<String, dynamic>>> getMyClasses() async {
    if (_authToken == null) await loadToken();
    try {
      final uri = Uri.parse('$baseUrl/api/mahasiswa/me/kelas');
      final response = await http
          .get(uri, headers: _defaultHeaders)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true && data['data'] is List) {
          return List<Map<String, dynamic>>.from(data['data']);
        }
      }
    } catch (e) {
      debugPrint('[ApiService] getMyClasses error: $e');
    }
    return [];
  }

  /// Mengambil jadwal kuliah mahasiswa login
  static Future<List<Map<String, dynamic>>> getMySchedules() async {
    if (_authToken == null) await loadToken();
    try {
      final uri = Uri.parse('$baseUrl/api/mahasiswa/me/jadwal');
      final response = await http
          .get(uri, headers: _defaultHeaders)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true && data['data'] is List) {
          return List<Map<String, dynamic>>.from(data['data']);
        }
      }
    } catch (e) {
      debugPrint('[ApiService] getMySchedules error: $e');
    }
    return [];
  }

  /// Mengambil rekap riwayat presensi mahasiswa login
  static Future<List<Map<String, dynamic>>> getMyAttendances() async {
    if (_authToken == null) await loadToken();
    final prefs = await PrefsCache.instance;
    final nim = prefs.getString('userNim') ?? '';
    final userId = prefs.getString('userId') ?? '';

    try {
      final uri = Uri.parse('$baseUrl/api/attendance?all=true${nim.isNotEmpty ? '&search=$nim' : ''}');
      final response = await http
          .get(uri, headers: _defaultHeaders)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true && data['data'] is List) {
          final list = List<Map<String, dynamic>>.from(data['data']);
          if (userId.isNotEmpty || nim.isNotEmpty) {
            return list.where((item) {
              final itemUserId = item['mahasiswaId']?.toString() ??
                  item['mahasiswa']?['id']?.toString();
              final itemNim = item['nim']?.toString() ??
                  item['mahasiswa']?['nim']?.toString();
              return (userId.isNotEmpty && itemUserId == userId) ||
                     (nim.isNotEmpty && itemNim == nim);
            }).toList();
          }
          return list;
        }
      }
    } catch (e) {
      debugPrint('[ApiService] getMyAttendances error: $e');
    }
    return [];
  }

  /// Submit pengajuan izin / cuti ke backend
  static Future<Map<String, dynamic>> submitIzin({
    required String mahasiswaId,
    required String date,
    required String notes,
    String? kelasId,
    String status = 'IZIN',
  }) async {
    if (_authToken == null) await loadToken();
    try {
      final uri = Uri.parse('$baseUrl/api/attendance');
      final body = jsonEncode({
        'mahasiswaId': mahasiswaId,
        'date': date,
        'status': status,
        'notes': notes,
        if (kelasId != null && kelasId.isNotEmpty) 'kelasId': kelasId,
      });

      final response = await http
          .post(uri, headers: _defaultHeaders, body: body)
          .timeout(const Duration(seconds: 15));

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return data;
    } catch (e) {
      debugPrint('[ApiService] submitIzin error: $e');
      return {'success': false, 'message': 'Gagal mengajukan izin: $e'};
    }
  }

  /// Mengambil data KRS mahasiswa (jika endpoint tersedia)
  static Future<List<Map<String, dynamic>>> getMyKrs() async {
    if (_authToken == null) await loadToken();
    try {
      final uri = Uri.parse('$baseUrl/api/mahasiswa/me/krs');
      final response = await http
          .get(uri, headers: _defaultHeaders)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true && data['data'] is List) {
          return List<Map<String, dynamic>>.from(data['data']);
        }
      }
    } catch (e) {
      debugPrint('[ApiService] getMyKrs error: $e');
    }
    return [];
  }

  /// Mengambil status sesi absensi aktif / geofence yang dikirim oleh dosen
  static Future<Map<String, dynamic>?> getActiveGeofenceSession({String? kelasId}) async {
    try {
      final qs = (kelasId != null && kelasId.isNotEmpty) ? '?kelasId=$kelasId' : '';
      final uri = Uri.parse('$baseUrl/api/attendance/session/geofence$qs');
      final response = await http
          .get(uri, headers: _defaultHeaders)
          .timeout(const Duration(seconds: 6));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true && data['data'] is Map) {
          return Map<String, dynamic>.from(data['data']);
        }
      }
    } catch (e) {
      debugPrint('[ApiService] getActiveGeofenceSession error: $e');
    }
    return null;
  }

  /// Mengambil rekap attendance per kelas (grouped by namaKelas)
  static Future<Map<String, Map<String, int>>> getAttendancePerClass() async {
    final attendances = await getMyAttendances();
    final schedules = await getMySchedules();

    final Map<String, Map<String, int>> result = {};

    // Initialize all classes from schedules
    for (final s in schedules) {
      final name = s['namaKelas']?.toString() ?? '';
      if (name.isNotEmpty && !result.containsKey(name)) {
        result[name] = {'hadir': 0, 'izin': 0, 'alpha': 0, 'total': 0};
      }
    }

    // Count attendance per class
    for (final att in attendances) {
      final className = att['namaKelas']?.toString() ??
          att['kelas']?['nama']?.toString() ??
          att['kelas']?['namaKelas']?.toString() ??
          att['className']?.toString() ??
          '';
      if (className.isEmpty) continue;

      result.putIfAbsent(className, () => {'hadir': 0, 'izin': 0, 'alpha': 0, 'total': 0});
      final st = (att['status'] ?? '').toString().toUpperCase();
      result[className]!['total'] = (result[className]!['total'] ?? 0) + 1;
      if (st == 'PRESENT' || st == 'HADIR' || st == 'LATE') {
        result[className]!['hadir'] = (result[className]!['hadir'] ?? 0) + 1;
      } else if (st == 'IZIN' || st == 'SAKIT') {
        result[className]!['izin'] = (result[className]!['izin'] ?? 0) + 1;
      } else if (st == 'ABSENT' || st == 'ALPHA') {
        result[className]!['alpha'] = (result[className]!['alpha'] ?? 0) + 1;
      }
    }
    return result;
  }

  // ─── Mahasiswa API ───────────────────────────────────────────────────────────

  /// Ambil daftar mahasiswa dengan auto-fallback jika URL pertama gagal
  static Future<List<Mahasiswa>> getPublicMahasiswas() async {
    Object? lastError;

    for (final candidate in candidateUrls()) {
      try {
        debugPrint('[ApiService] Mencoba koneksi ke $candidate ...');
        final res = await _fetchFromUrl(candidate);
        if (res != null) {
          baseUrl = candidate;
          debugPrint('[ApiService] Berhasil terhubung ke: $baseUrl');
          return res;
        }
        debugPrint('[ApiService] $candidate merespons tapi data tidak valid');
      } catch (e) {
        lastError = e;
        debugPrint('[ApiService] Gagal di $candidate: $e');
      }
    }

    throw Exception(
      'Tidak dapat terhubung ke backend di port 3001.\n'
      'HP USB: jalankan  adb reverse tcp:3001 tcp:3001\n'
      'HP Wi-Fi: set URL ke $lanUrl\n'
      '${lastError ?? ''}',
    );
  }

  static Future<List<Mahasiswa>?> _fetchFromUrl(String url) async {
    final uri = Uri.parse('$url/api/mahasiswa/public');
    final response = await http.get(uri).timeout(const Duration(seconds: 5));
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      if (data['success'] == true && data['data'] is List) {
        return (data['data'] as List)
            .map((item) => Mahasiswa.fromJson(item as Map<String, dynamic>))
            .toList();
      }
    }
    return null;
  }

  // ─── Attendance API ──────────────────────────────────────────────────────────

  /// Submit presensi selfie + GPS ke backend beserta metadata keamanan
  static Future<AttendanceResult> submitCheckIn({
    required String mahasiswaId,
    required String photoBase64,
    required double latitude,
    required double longitude,
    String? kelasId,
    bool isMocked = false,
    double? accuracy,
    double? altitude,
    double? speed,
    String? deviceTimestamp,
    Map<String, dynamic>? deviceFlags,
    String? notes,
  }) async {
    final uri = Uri.parse('$baseUrl/api/attendance/check-in');
    try {
      final formattedPhoto = photoBase64.startsWith('data:')
          ? photoBase64
          : 'data:image/jpeg;base64,$photoBase64';

      final payload = <String, dynamic>{
        'mahasiswaId': mahasiswaId,
        'photo': formattedPhoto,
        'latitude': latitude,
        'longitude': longitude,
        'isMocked': isMocked,
        'deviceTimestamp': deviceTimestamp ?? DateTime.now().toIso8601String(),
      };
      if (kelasId != null && kelasId.isNotEmpty) payload['kelasId'] = kelasId;
      if (accuracy != null) payload['accuracy'] = accuracy;
      if (altitude != null) payload['altitude'] = altitude;
      if (speed != null) payload['speed'] = speed;
      if (deviceFlags != null && deviceFlags.isNotEmpty) {
        payload['deviceFlags'] = deviceFlags;
      }
      if (notes != null && notes.isNotEmpty) payload['notes'] = notes;

      final body = jsonEncode(payload);

      if (_authToken == null) await loadToken();
      final response = await http
          .post(uri, headers: _defaultHeaders, body: body)
          .timeout(const Duration(seconds: 30));

      final data = jsonDecode(response.body);
      if (response.statusCode == 200 || response.statusCode == 201) {
        return AttendanceResult.fromJson(data);
      } else {
        final errorMsg = data['message'] ?? 'Gagal memproses presensi.';
        throw Exception(errorMsg);
      }
    } catch (e) {
      debugPrint('[ApiService] submitCheckIn error: $e');
      rethrow;
    }
  }

  /// Submit presensi via Scan QR Code layar dosen atau PIN Darurat
  static Future<AttendanceResult> submitQrCheckIn({
    required String mahasiswaId,
    String? qrCode,
    String? pin,
    String? kelasId,
    double? latitude,
    double? longitude,
    bool isMocked = false,
    double? accuracy,
    String? deviceTimestamp,
    Map<String, dynamic>? deviceFlags,
    String? notes,
  }) async {
    if (_authToken == null) await loadToken();
    final uri = Uri.parse('$baseUrl/api/attendance/qr-check-in');
    try {
      final payload = <String, dynamic>{
        'mahasiswaId': mahasiswaId,
        'isMocked': isMocked,
        'deviceTimestamp': deviceTimestamp ?? DateTime.now().toIso8601String(),
      };
      if (qrCode != null && qrCode.trim().isNotEmpty) {
        payload['qrCode'] = qrCode.trim();
      }
      if (pin != null && pin.trim().isNotEmpty) {
        payload['pin'] = pin.trim();
      }
      if (kelasId != null && kelasId.isNotEmpty) {
        payload['kelasId'] = kelasId;
      }
      if (latitude != null && longitude != null) {
        payload['latitude'] = latitude;
        payload['longitude'] = longitude;
      }
      if (accuracy != null) payload['accuracy'] = accuracy;
      if (deviceFlags != null && deviceFlags.isNotEmpty) {
        payload['deviceFlags'] = deviceFlags;
      }
      if (notes != null && notes.isNotEmpty) {
        payload['notes'] = notes;
      }

      final response = await http
          .post(uri, headers: _defaultHeaders, body: jsonEncode(payload))
          .timeout(const Duration(seconds: 15));

      final data = jsonDecode(response.body);
      if (response.statusCode == 200 || response.statusCode == 201) {
        return AttendanceResult.fromJson(data);
      } else {
        final errorMsg = data['message'] ?? 'Gagal memproses presensi QR.';
        throw Exception(errorMsg);
      }
    } catch (e) {
      debugPrint('[ApiService] submitQrCheckIn error: $e');
      rethrow;
    }
  }

  // ─── Notifications API ──────────────────────────────────────────────────────

  /// Mengambil daftar notifikasi mahasiswa login beserta jumlah yang belum dibaca.
  static Future<Map<String, dynamic>> getNotifications() async {
    if (_authToken == null) await loadToken();
    if (_authToken == null) {
      return {'success': false, 'data': <NotificationItem>[], 'unreadCount': 0};
    }

    try {
      final uri = Uri.parse('$baseUrl/api/notifications');
      final response = await http
          .get(uri, headers: _defaultHeaders)
          .timeout(const Duration(seconds: 10));
      final body = jsonDecode(response.body) as Map<String, dynamic>;

      if (response.statusCode == 200 && body['success'] == true) {
        final rawList = (body['data'] as List?) ?? [];
        final items = rawList
            .map((e) => NotificationItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        final unreadCount = (body['unreadCount'] as int?) ??
            items.where((n) => !n.isRead).length;
        return {
          'success': true,
          'data': items,
          'unreadCount': unreadCount,
        };
      }
      return {
        'success': false,
        'message': body['message'] ?? 'Gagal memuat notifikasi.',
        'data': <NotificationItem>[],
        'unreadCount': 0,
      };
    } catch (e) {
      debugPrint('[ApiService] getNotifications error: $e');
      return {
        'success': false,
        'message': 'Gagal memuat notifikasi.',
        'data': <NotificationItem>[],
        'unreadCount': 0,
      };
    }
  }

  static Future<bool> markNotificationRead(String notificationId) async {
    if (_authToken == null) await loadToken();
    try {
      final uri = Uri.parse('$baseUrl/api/notifications/$notificationId/read');
      final response = await http
          .patch(uri, headers: _defaultHeaders)
          .timeout(const Duration(seconds: 8));
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('[ApiService] markNotificationRead error: $e');
      return false;
    }
  }

  static Future<bool> markAllNotificationsRead() async {
    if (_authToken == null) await loadToken();
    try {
      final uri = Uri.parse('$baseUrl/api/notifications/read-all');
      final response = await http
          .patch(uri, headers: _defaultHeaders)
          .timeout(const Duration(seconds: 8));
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('[ApiService] markAllNotificationsRead error: $e');
      return false;
    }
  }
}
