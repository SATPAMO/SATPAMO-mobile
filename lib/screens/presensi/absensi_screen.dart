import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/api_service.dart';
import 'check_in_screen.dart';
import 'riwayat_screen.dart';
import 'scan_qr_screen.dart';
import 'pengajuan_izin_screen.dart';

class AbsensiScreen extends StatefulWidget {
  const AbsensiScreen({super.key, this.isStandalone = false});

  final bool isStandalone;

  @override
  State<AbsensiScreen> createState() => _AbsensiScreenState();
}

class _AbsensiScreenState extends State<AbsensiScreen>
    with WidgetsBindingObserver {
  bool _isLoading = true;
  List<Map<String, dynamic>> _schedules = [];
  List<Map<String, dynamic>> _attendances = [];
  List<Map<String, dynamic>> _enrolledClasses = [];
  List<String> _courseNames = [];
  String _selectedCourse = '';

  int _hadir = 0;
  int _izin = 0;
  int _alpha = 0;
  bool _isCheckedInToday = false;

  bool _isSessionActive = false;
  Map<String, dynamic>? _activeSessionData;
  bool _isCheckingSession = false;

  Timer? _sessionPollTimer;
  bool _sessionPollInFlight = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _fetchRealData();
    // Sesi bisa dibuka dosen kapan saja. Cek berkala agar tombol absen
    // muncul tanpa mahasiswa harus keluar-masuk layar.
    _sessionPollTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!mounted || _isLoading) return;
      if (ModalRoute.of(context)?.isCurrent != true) return;
      _refreshSessionStatus();
    });
  }

  @override
  void dispose() {
    _sessionPollTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_isLoading) {
      _refreshSessionStatus();
    }
  }

  Future<void> _fetchRealData() async {
    try {
      final schedules = await ApiService.getMySchedules();
      final attendances = await ApiService.getMyAttendances();
      final enrolledClasses = await ApiService.getMyKrs();

      final courseList = enrolledClasses
          .map((item) => (item['namaKelas'] ?? item['nama'] ?? '').toString())
          .where((name) => name.isNotEmpty)
          .toSet()
          .toList();
      String selected = courseList.isNotEmpty ? courseList.first : '';

      // Cek apakah ada jadwal hari ini
      final todayDay = _getTodayDayName();
      final todaySched = schedules.firstWhere(
        (s) => (s['hari'] ?? '').toString().toUpperCase() == todayDay,
        orElse: () => <String, dynamic>{},
      );
      if (todaySched.isNotEmpty && todaySched['namaKelas'] != null) {
        selected = todaySched['namaKelas'].toString();
      }

      if (mounted) {
        setState(() {
          _schedules = schedules;
          _attendances = attendances;
          _enrolledClasses = enrolledClasses;
          _courseNames = courseList;
          _selectedCourse = selected;
          _isLoading = false;
        });
        _calculateStatsForCourse(selected);
        await _refreshSessionStatus();
      }
    } catch (e) {
      debugPrint('[AbsensiScreen] Error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _getTodayDayName() {
    switch (DateTime.now().weekday) {
      case DateTime.monday: return 'SENIN';
      case DateTime.tuesday: return 'SELASA';
      case DateTime.wednesday: return 'RABU';
      case DateTime.thursday: return 'KAMIS';
      case DateTime.friday: return 'JUMAT';
      case DateTime.saturday: return 'SABTU';
      case DateTime.sunday: return 'MINGGU';
      default: return 'SENIN';
    }
  }

  void _calculateStatsForCourse(String courseName) {
    int h = 0;
    int iz = 0;
    int al = 0;
    bool checkedInToday = false;

    final todayStr = DateTime.now().toIso8601String().substring(0, 10);

    for (final att in _attendances) {
      final name = att['namaKelas']?.toString() ??
          att['kelas']?['nama']?.toString() ??
          att['kelas']?['namaKelas']?.toString() ??
          att['className']?.toString() ??
          '';

      if (name.toLowerCase() == courseName.toLowerCase()) {
        final st = (att['status'] ?? '').toString().toUpperCase();
        if (st == 'PRESENT' || st == 'HADIR' || st == 'LATE') {
          h++;
        } else if (st == 'IZIN' || st == 'SAKIT') {
          iz++;
        } else if (st == 'ABSENT' || st == 'ALPHA') {
          al++;
        }

        final attDate = (att['date'] ?? '').toString();
        if (attDate.startsWith(todayStr)) {
          checkedInToday = true;
        }
      }
    }

    setState(() {
      _hadir = h;
      _izin = iz;
      _alpha = al;
      _isCheckedInToday = checkedInToday;
    });
  }

  /// Cari satu sesi yang sedang dibuka di antara kelas yang diikuti mahasiswa.
  /// Dipakai agar sesi aktif tetap terdeteksi walau mata kuliah yang sedang
  /// dipilih di layar bukan kelas yang dibuka dosen.
  Future<MapEntry<String, Map<String, dynamic>>?> _findOpenSession() async {
    final checked = <String>{};
    for (final item in _enrolledClasses) {
      final kelasId = (item['kelasId'] ?? item['id'])?.toString();
      if (kelasId == null || kelasId.isEmpty || !checked.add(kelasId)) continue;

      final session = await ApiService.getActiveGeofenceSession(kelasId: kelasId);
      if (session != null &&
          session['kelasId']?.toString() == kelasId &&
          session['sessionOpen'] == true) {
        return MapEntry(kelasId, session);
      }
    }
    return null;
  }

  String _courseNameForKelas(String kelasId) {
    final match = _enrolledClasses.firstWhere(
      (item) => ((item['kelasId'] ?? item['id'])?.toString() ?? '') == kelasId,
      orElse: () => <String, dynamic>{},
    );
    return (match['namaKelas'] ?? match['nama'] ?? _selectedCourse).toString();
  }

  /// Sinkronkan status sesi tanpa mengganggu UI (polling / app resume).
  Future<void> _refreshSessionStatus() async {
    if (_sessionPollInFlight || _selectedCourse.isEmpty) return;
    _sessionPollInFlight = true;
    try {
      if (_isSessionActive) {
        // Sesi yang sedang tampil hanya perlu dicek untuk mendeteksi penutupan.
        await _checkSessionForCourse(_selectedCourse, silent: true);
        return;
      }

      final active = await _findOpenSession();
      if (!mounted) return;

      if (active != null) {
        final courseName = _courseNameForKelas(active.key);
        setState(() {
          _selectedCourse = courseName;
          _isSessionActive = true;
          _activeSessionData = active.value;
          _isCheckingSession = false;
        });
        _calculateStatsForCourse(courseName);
      } else {
        await _checkSessionForCourse(_selectedCourse, silent: true);
      }
    } catch (e) {
      debugPrint('[AbsensiScreen] Refresh session error: $e');
    } finally {
      _sessionPollInFlight = false;
    }
  }

  Future<void> _checkSessionForCourse(String courseName, {bool silent = false}) async {
    if (!silent) setState(() => _isCheckingSession = true);
    try {
      final enrolledClass = _enrolledClasses.firstWhere(
        (item) => (item['namaKelas'] ?? item['nama'] ?? '').toString().toLowerCase() ==
            courseName.toLowerCase(),
        orElse: () => <String, dynamic>{},
      );
      final kelasId = (enrolledClass['kelasId'] ?? enrolledClass['id'])?.toString();
      if (enrolledClass.isEmpty || kelasId == null || kelasId.isEmpty) {
        if (mounted) {
          setState(() {
            _isSessionActive = false;
            _activeSessionData = null;
            _isCheckingSession = false;
          });
        }
        return;
      }

      final session = await ApiService.getActiveGeofenceSession(kelasId: kelasId);
      if (mounted) {
        setState(() {
          _isSessionActive = session != null &&
              session['kelasId']?.toString() == kelasId &&
              session['sessionOpen'] == true;
          _activeSessionData = session;
          _isCheckingSession = false;
        });
      }
    } catch (e) {
      debugPrint('[AbsensiScreen] Check session error: $e');
      if (mounted) setState(() => _isCheckingSession = false);
    }
  }

  void _showIzinDialog() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
        decoration: const BoxDecoration(
          color: Color(0xFF0F263B),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: const BoxDecoration(
                    color: Color(0xFFFFD600),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.description_outlined,
                    color: Color(0xFF0A1926),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  'Pengajuan Izin',
                  style: GoogleFonts.inter(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Form pengajuan izin presensi untuk mata kuliah $_selectedCourse.',
              style: GoogleFonts.inter(color: Colors.white70, fontSize: 13),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00A2FE),
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () {
                Navigator.of(ctx).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => PengajuanIzinScreen(
                      initialMataKuliah: _selectedCourse,
                    ),
                  ),
                );
              },
              child: Text(
                'Lanjutkan Pengajuan',
                style: GoogleFonts.inter(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showEnrollmentRequired() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Anda belum terdaftar pada mata kuliah untuk presensi.')),
    );
  }

  void _openCheckIn() {
    final enrolledClass = _enrolledClasses.firstWhere(
      (item) => (item['namaKelas'] ?? item['nama'] ?? '').toString().toLowerCase() ==
          _selectedCourse.toLowerCase(),
      orElse: () => <String, dynamic>{},
    );
    final kelasId = (enrolledClass['kelasId'] ?? enrolledClass['id'])?.toString();
    if (enrolledClass.isEmpty || kelasId == null || kelasId.isEmpty) {
      _showEnrollmentRequired();
      return;
    }

    final sched = _schedules.firstWhere(
      (s) => (s['namaKelas'] ?? '').toString().toLowerCase() == _selectedCourse.toLowerCase(),
      orElse: () => <String, dynamic>{},
    );

    final details = sched.isNotEmpty
        ? '${sched['ruangan'] ?? 'Ruang Kelas'} • ${sched['dosen'] ?? 'Dosen'} • ${sched['jamMulai'] ?? ''}-${sched['jamSelesai'] ?? ''}'
        : (_activeSessionData?['ruangan'] != null ? 'Ruang ${_activeSessionData!['ruangan']}' : 'Ruang Perkuliahan');

    final isGeofenceEnabled = _activeSessionData?['isActive'] != false;

    final targetLat = _activeSessionData?['latitude'] != null
        ? double.tryParse(_activeSessionData!['latitude'].toString())
        : null;
    final targetLon = _activeSessionData?['longitude'] != null
        ? double.tryParse(_activeSessionData!['longitude'].toString())
        : null;
    final maxRadius = _activeSessionData?['radius'] != null
        ? (double.tryParse(_activeSessionData!['radius'].toString()) ?? 100.0)
        : 100.0;

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CheckInScreen(
          mataKuliah: _selectedCourse,
          jadwalRuang: details,
          kelasId: kelasId,
          isGeofenceEnabled: isGeofenceEnabled,
          targetLatitude: targetLat,
          targetLongitude: targetLon,
          maxRadius: maxRadius,
        ),
      ),
    ).then((_) => _fetchRealData());
  }

  void _openScanQR() {
    final enrolledClass = _enrolledClasses.firstWhere(
      (item) => (item['namaKelas'] ?? item['nama'] ?? '').toString().toLowerCase() ==
          _selectedCourse.toLowerCase(),
      orElse: () => <String, dynamic>{},
    );
    final kelasId = (enrolledClass['kelasId'] ?? enrolledClass['id'])?.toString();
    if (enrolledClass.isEmpty || kelasId == null || kelasId.isEmpty) {
      _showEnrollmentRequired();
      return;
    }

    final sched = _schedules.firstWhere(
      (s) => (s['namaKelas'] ?? '').toString().toLowerCase() == _selectedCourse.toLowerCase(),
      orElse: () => <String, dynamic>{},
    );

    final details = sched.isNotEmpty
        ? '${sched['ruangan'] ?? 'Ruang Kelas'} • ${sched['dosen'] ?? 'Dosen'} • ${sched['jamMulai'] ?? ''}-${sched['jamSelesai'] ?? ''}'
        : (_activeSessionData?['ruangan'] != null
            ? 'Ruang ${_activeSessionData!['ruangan']}'
            : 'Ruang Perkuliahan');

    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => ScanQrScreen(
              mataKuliah: _selectedCourse,
              jadwalRuang: details,
              kelasId: kelasId,
            ),
          ),
        )
        .then((_) => _fetchRealData());
  }

  void _openRiwayat() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          body: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xFF00A2FE),
                  Color(0xFF0D6FA8),
                  Color(0xFF0B1E2B),
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
            child: SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(
                            Icons.arrow_back_ios_new_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        Expanded(
                          child: Text(
                            'SATPAMO',
                            style: GoogleFonts.inter(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              color: const Color(0xFFFFDD00),
                              letterSpacing: 1.0,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        const SizedBox(width: 48),
                      ],
                    ),
                  ),
                  const Expanded(child: RiwayatScreen()),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Banner card atas: "ABSENSI MAHASISWA / Presensi Mata Kuliah"
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 18,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.28),
                    width: 1.2,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ABSENSI  MAHASISWA',
                      style: GoogleFonts.inter(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        color: const Color(0xFFFFDD00),
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Presensi Mata Kuliah',
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.90),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(height: 18),

          // Card: "Ringkasan absensi"
          ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.32),
                    width: 1.2,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Header row: "Ringkasan absensi" & pilihan mata kuliah
                    Row(
                      children: [
                        Text(
                          'Ringkasan absensi',
                          style: GoogleFonts.inter(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (_courseNames.length > 1)
                          Flexible(
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                isExpanded: true,
                                value: _courseNames.contains(_selectedCourse)
                                    ? _selectedCourse
                                    : _courseNames.first,
                                dropdownColor: const Color(0xFF0F263B),
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF0C2030),
                                ),
                                items: _courseNames.map((name) {
                                  return DropdownMenuItem<String>(
                                    value: name,
                                    child: Text(
                                      name.length > 18 ? '${name.substring(0, 16)}..' : name,
                                      style: GoogleFonts.inter(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  );
                                }).toList(),
                                onChanged: (val) {
                                  if (val != null) {
                                    setState(() => _selectedCourse = val);
                                    _calculateStatsForCourse(val);
                                    _checkSessionForCourse(val);
                                  }
                                },
                              ),
                            ),
                          )
                        else
                          Flexible(
                            child: Text(
                              _selectedCourse,
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                              textAlign: TextAlign.end,
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF475569),
                              ),
                            ),
                          ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    if (_isLoading)
                      const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24.0),
                          child: CircularProgressIndicator(color: Colors.white),
                        ),
                      )
                    else if (_courseNames.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'Belum terdaftar pada mata kuliah. Hubungi dosen atau admin untuk didaftarkan.',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.inter(
                            color: const Color(0xFF64748B),
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      )
                    else ...[
                      // Kotak statistik (Hadir, Izin, Alpha) dari data riil
                      Row(
                        children: [
                          Expanded(
                            child: _StatBox(label: 'Hadir', value: '${_hadir}x'),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _StatBox(label: 'Izin', value: '${_izin}x'),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _StatBox(label: 'Alpha', value: '${_alpha}x'),
                          ),
                        ],
                      ),

                      const SizedBox(height: 16),

                      // Kondisi 1: Mahasiswa sudah absen hari ini
                      if (_isCheckedInToday)
                        Container(
                          height: 48,
                          decoration: BoxDecoration(
                            color: const Color(0xFFE8F5E9),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: const Color(0xFF4CAF50),
                              width: 1.2,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.check_circle_rounded,
                                color: Color(0xFF2E7D32),
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'SUDAH ABSEN HARI INI',
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF2E7D32),
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ],
                          ),
                        )
                      // Kondisi 2: Sesi absensi aktif dibuka dosen -> Tombol BELUM ABSEN muncul
                      else if (_isSessionActive)
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: _openCheckIn,
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              height: 48,
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFECEC),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFFEF5350),
                                  width: 1.2,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                'BELUM ABSEN',
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFFB71C1C),
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ),
                          ),
                        )
                      // Kondisi 3: Dosen belum membuka sesi absensi -> Tombol absen disembunyikan
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 20,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.50),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.6),
                            ),
                          ),
                          child: Column(
                            children: [
                              Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF1F5F9),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: const Color(0xFFCBD5E1),
                                  ),
                                ),
                                child: const Icon(
                                  Icons.hourglass_empty_rounded,
                                  color: Color(0xFF64748B),
                                  size: 24,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'Belum Ada Sesi Presensi Aktif',
                                style: GoogleFonts.inter(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF0F172A),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Dosen belum membuka sesi absensi untuk mata kuliah ini. Tombol absen akan otomatis muncul saat dosen memulai sesi.',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.inter(
                                  fontSize: 11.5,
                                  height: 1.4,
                                  color: const Color(0xFF64748B),
                                ),
                              ),
                              const SizedBox(height: 12),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFF0284C7),
                                  side: const BorderSide(
                                    color: Color(0xFF0284C7),
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                onPressed: _isCheckingSession
                                    ? null
                                    : () => _checkSessionForCourse(_selectedCourse),
                                icon: _isCheckingSession
                                    ? const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Color(0xFF0284C7),
                                        ),
                                      )
                                    : const Icon(Icons.refresh_rounded, size: 16),
                                label: Text(
                                  _isCheckingSession ? 'Memeriksa...' : 'Cek Sesi Presensi',
                                  style: GoogleFonts.inter(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(height: 18),

          // 3 Action cards di bawah (Scan QR, Izin, Riwayat)
          Row(
            children: [
              Expanded(
                child: _QuickActionCard(
                  iconWidget: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.qr_code_2_rounded,
                      color: Colors.black87,
                      size: 22,
                    ),
                  ),
                  title: 'Scan QR',
                  subtitle: 'Absen cepat',
                  onTap: _openScanQR,
                ),
              ),

              const SizedBox(width: 10),

              Expanded(
                child: _QuickActionCard(
                  iconWidget: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFDD00),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'I',
                      style: GoogleFonts.inter(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                  title: 'Izin',
                  subtitle: 'Ajukan cuti',
                  onTap: _showIzinDialog,
                ),
              ),

              const SizedBox(width: 10),

              Expanded(
                child: _QuickActionCard(
                  iconWidget: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFF00E676),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.history_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  title: 'Riwayat',
                  subtitle: 'Lihat riwayat',
                  onTap: _openRiwayat,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isStandalone) return _buildContent();

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF00A2FE), Color(0xFF0D6FA8), Color(0xFF0B1E2B)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0.0, 0.45, 1.0],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 16, 0),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        color: Colors.white,
                        size: 24,
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    Expanded(
                      child: Text(
                        'SATPAMO',
                        style: GoogleFonts.inter(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          color: const Color(0xFFFFDD00),
                          letterSpacing: 1.0,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
              ),
              Expanded(child: _buildContent()),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  const _StatBox({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.65),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: GoogleFonts.inter(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF0F172A),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickActionCard extends StatelessWidget {
  const _QuickActionCard({
    required this.iconWidget,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final Widget iconWidget;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.26),
              width: 1.2,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              iconWidget,
              const SizedBox(height: 10),
              Text(
                title,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w400,
                  color: Colors.white.withValues(alpha: 0.78),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
