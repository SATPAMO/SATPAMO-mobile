import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/api_service.dart';
import '../akademik/course_history_screen.dart';

class _CourseRiwayatItem {
  final String name;
  final String? lecturer;
  final String? room;
  final String? schedule;
  final int hadir;
  final int total;

  const _CourseRiwayatItem({
    required this.name,
    this.lecturer,
    this.room,
    this.schedule,
    this.hadir = 0,
    this.total = 0,
  });
}

class RiwayatScreen extends StatefulWidget {
  const RiwayatScreen({super.key});

  @override
  State<RiwayatScreen> createState() => _RiwayatScreenState();
}

class _RiwayatScreenState extends State<RiwayatScreen> {
  bool _isLoading = true;
  List<_CourseRiwayatItem> _courses = [];

  @override
  void initState() {
    super.initState();
    _loadStudentCourses();
  }

  Future<void> _loadStudentCourses() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      final schedules = await ApiService.getMySchedules();
      final classes = await ApiService.getMyClasses();
      final attendances = await ApiService.getMyAttendances();
      final attendanceStats = await ApiService.getAttendancePerClass();

      final Map<String, _CourseRiwayatItem> courseMap = {};

      // 1. Prioritaskan jadwal aktif mahasiswa
      for (final s in schedules) {
        final name = s['namaKelas']?.toString() ?? s['kelas']?['nama']?.toString();
        if (name != null && name.trim().isNotEmpty) {
          final trimmed = name.trim();
          final lecturer = s['dosen']?.toString() ?? s['namaDosen']?.toString();
          final room = s['ruangan']?.toString();
          final hari = s['hari']?.toString();
          final jamMulai = s['jamMulai']?.toString();
          final jamSelesai = s['jamSelesai']?.toString();
          String? schedStr;
          if (hari != null && jamMulai != null) {
            schedStr = '$hari • $jamMulai${jamSelesai != null ? '-$jamSelesai' : ''}';
          }

          final stats = attendanceStats[trimmed];
          final hadir = stats?['hadir'] ?? 0;
          final total = stats?['total'] ?? 0;

          courseMap[trimmed.toLowerCase()] = _CourseRiwayatItem(
            name: trimmed,
            lecturer: lecturer,
            room: room,
            schedule: schedStr,
            hadir: hadir,
            total: total,
          );
        }
      }

      // 2. Tambahkan dari kelas yang terdaftar
      for (final c in classes) {
        final name = c['nama']?.toString() ?? c['namaKelas']?.toString();
        if (name != null && name.trim().isNotEmpty) {
          final trimmed = name.trim();
          if (!courseMap.containsKey(trimmed.toLowerCase())) {
            final stats = attendanceStats[trimmed];
            courseMap[trimmed.toLowerCase()] = _CourseRiwayatItem(
              name: trimmed,
              lecturer: c['dosen']?.toString(),
              room: c['ruangan']?.toString(),
              hadir: stats?['hadir'] ?? 0,
              total: stats?['total'] ?? 0,
            );
          }
        }
      }

      // 3. Tambahkan dari data presensi yang pernah dilakukan (jika ada matkul sebelumnya)
      for (final a in attendances) {
        final name = a['namaKelas']?.toString() ??
            a['kelas']?['nama']?.toString() ??
            a['kelas']?['namaKelas']?.toString() ??
            a['className']?.toString();
        if (name != null && name.trim().isNotEmpty) {
          final trimmed = name.trim();
          if (!courseMap.containsKey(trimmed.toLowerCase())) {
            final stats = attendanceStats[trimmed];
            courseMap[trimmed.toLowerCase()] = _CourseRiwayatItem(
              name: trimmed,
              lecturer: a['dosen']?.toString() ?? a['kelas']?['dosen']?.toString(),
              hadir: stats?['hadir'] ?? 0,
              total: stats?['total'] ?? 0,
            );
          }
        }
      }

      final items = courseMap.values.toList();
      items.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

      if (mounted) {
        setState(() {
          _courses = items;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('[RiwayatScreen] Error loading courses: $e');
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _showDetail(BuildContext context, String mataKuliah) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => CourseHistoryScreen(mataKuliah: mataKuliah),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header card
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.25),
                width: 1.2,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'RIWAYAT',
                      style: GoogleFonts.inter(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        color: const Color(0xFFFFDD00),
                        letterSpacing: 0.5,
                      ),
                    ),
                    if (!_isLoading)
                      IconButton(
                        icon: const Icon(Icons.refresh_rounded, color: Colors.white70, size: 22),
                        tooltip: 'Segarkan',
                        onPressed: _loadStudentCourses,
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Sistem Absensi Mahasiswa',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        // Mata kuliah list
        Expanded(
          child: _isLoading
              ? const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                )
              : _courses.isEmpty
                  ? RefreshIndicator(
                      color: const Color(0xFF0072DF),
                      onRefresh: _loadStudentCourses,
                      child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(32),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.12),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.menu_book_rounded,
                                  color: Colors.white70,
                                  size: 48,
                                ),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'Belum Ada Mata Kuliah',
                                style: GoogleFonts.inter(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Tidak ada mata kuliah yang terdaftar untuk akun Anda saat ini.',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  color: Colors.white70,
                                ),
                              ),
                              const SizedBox(height: 20),
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF0072DF),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                onPressed: _loadStudentCourses,
                                icon: const Icon(Icons.refresh_rounded, size: 18),
                                label: const Text('Muat Ulang'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      color: const Color(0xFF0072DF),
                      onRefresh: _loadStudentCourses,
                      child: ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
                        itemCount: _courses.length,
                        separatorBuilder: (context, index) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final item = _courses[index];
                          return _RiwayatTile(
                            item: item,
                            onTap: () => _showDetail(context, item.name),
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
  }
}

class _RiwayatTile extends StatelessWidget {
  const _RiwayatTile({required this.item, required this.onTap});
  final _CourseRiwayatItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final detailParts = <String>[];
    if (item.room != null && item.room!.trim().isNotEmpty) detailParts.add(item.room!.trim());
    if (item.lecturer != null && item.lecturer!.trim().isNotEmpty) detailParts.add(item.lecturer!.trim());
    if (item.schedule != null && item.schedule!.trim().isNotEmpty) detailParts.add(item.schedule!.trim());
    final detailText = detailParts.join(' • ');

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.28),
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    if (detailText.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        detailText,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.82),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    if (item.total > 0) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFF00C970).withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: const Color(0xFF00C970).withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          'Kehadiran: ${item.hadir}/${item.total} pertemuan',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF00FF88),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.25),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.chevron_right_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
