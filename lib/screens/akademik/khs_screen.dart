import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/api_service.dart';

class KhsScreen extends StatefulWidget {
  const KhsScreen({super.key});

  @override
  State<KhsScreen> createState() => _KhsScreenState();
}

class _KhsScreenState extends State<KhsScreen> {
  bool _isLoading = true;
  List<_KhsCourse> _courses = [];

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    try {
      final schedules = await ApiService.getMySchedules();
      final attendancePerClass = await ApiService.getAttendancePerClass();

      if (mounted) {
        final uniqueNames = <String>{};
        final List<_KhsCourse> courses = [];

        for (final s in schedules) {
          final name = s['namaKelas']?.toString() ?? '';
          if (name.isEmpty || uniqueNames.contains(name)) continue;
          uniqueNames.add(name);

          final stats = attendancePerClass[name];
          final hadir = stats?['hadir'] ?? 0;
          final total = stats?['total'] ?? 0;
          final rate = total > 0 ? ((hadir / total) * 100).round() : 0;

          String grade = '-';
          if (total > 0) {
            if (rate >= 90) {
              grade = 'A';
            } else if (rate >= 80) {
              grade = 'B+';
            } else if (rate >= 70) {
              grade = 'B';
            } else if (rate >= 60) {
              grade = 'C+';
            } else if (rate >= 50) {
              grade = 'C';
            } else {
              grade = 'D';
            }
          }

          courses.add(_KhsCourse(
            name: name,
            sks: 3,
            grade: grade,
            attendanceRate: '$rate%',
            hadir: hadir,
            total: total,
          ));
        }

        setState(() {
          _courses = courses;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('[KHS] Error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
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
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: 'Kembali',
                    ),
                    Expanded(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.only(right: 38),
                          child: Text(
                            'SATPAMO',
                            style: GoogleFonts.inter(
                              fontSize: 28,
                              fontWeight: FontWeight.w900,
                              color: const Color(0xFFFFDD00),
                              letterSpacing: 2.0,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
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
                            'KARTU HASIL STUDI',
                            style: GoogleFonts.inter(
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              color: const Color(0xFFFFDD00),
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Sistem Absensi Mahasiswa',
                            style: GoogleFonts.inter(
                              fontSize: 13,
                              color: Colors.white.withValues(alpha: 0.88),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(color: Colors.white),
                      )
                    : _courses.isEmpty
                        ? Center(
                            child: Text(
                              'Tidak ada KHS',
                              style: GoogleFonts.inter(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF0C2030),
                              ),
                            ),
                          )
                        : ListView.separated(
                            physics: const BouncingScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                            itemCount: _courses.length,
                            separatorBuilder: (ctx, i) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final c = _courses[index];
                              return _KhsCourseCard(course: c);
                            },
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KhsCourse {
  final String name;
  final int sks;
  final String grade;
  final String attendanceRate;
  final int hadir;
  final int total;

  const _KhsCourse({
    required this.name,
    required this.sks,
    required this.grade,
    required this.attendanceRate,
    required this.hadir,
    required this.total,
  });
}

class _KhsCourseCard extends StatelessWidget {
  final _KhsCourse course;

  const _KhsCourseCard({required this.course});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.30),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0072DF), Color(0xFF004FA4)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Text(
              '${course.sks}\nSKS',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                height: 1.2,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  course.name,
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0C2030),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Kehadiran: ${course.hadir}/${course.total} (${course.attendanceRate})',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    color: const Color(0xFF1E3A5F).withValues(alpha: 0.85),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFFFFDD00),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              course.grade,
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: const Color(0xFF0C2030),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
