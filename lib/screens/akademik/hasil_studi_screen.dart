import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/api_service.dart';

class HasilStudiScreen extends StatefulWidget {
  const HasilStudiScreen({super.key});

  @override
  State<HasilStudiScreen> createState() => _HasilStudiScreenState();
}

class _HasilStudiScreenState extends State<HasilStudiScreen> {
  bool _isLoading = true;
  List<_SemesterSummary> _semesterList = [];

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    try {
      final schedules = await ApiService.getMySchedules();
      final attendancePerClass = await ApiService.getAttendancePerClass();

      if (schedules.isNotEmpty && mounted) {
        final int totalMatkul = attendancePerClass.keys.isNotEmpty
            ? attendancePerClass.keys.length
            : schedules.map((s) => s['namaKelas']).toSet().length;

        int totalHadir = 0;
        int totalAll = 0;
        for (final entry in attendancePerClass.values) {
          totalHadir += entry['hadir'] ?? 0;
          totalAll += entry['total'] ?? 0;
        }
        final ipEstimate = totalAll > 0
            ? (totalHadir / totalAll * 4).clamp(0.0, 4.0).toStringAsFixed(2)
            : '-';
        final totalSks = totalMatkul * 3;

        setState(() {
          _semesterList = [
            _SemesterSummary(
              title: 'Semester Aktif',
              ipBeban: ipEstimate,
              sks: '$totalSks',
              matkul: '$totalMatkul',
              ipk: ipEstimate,
            ),
          ];
          _isLoading = false;
        });
        return;
      }
    } catch (e) {
      debugPrint('[HasilStudi] Error: $e');
    }
    if (mounted) setState(() => _isLoading = false);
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
                            'HASIL STUDI',
                            style: GoogleFonts.inter(
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              color: const Color(0xFFFFDD00),
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Rekap IPS Beban & IPS Lulus',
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
                    : _semesterList.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.school_outlined,
                                  color: Color(0xFF0C2030),
                                  size: 40,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'Belum ada data hasil studi',
                                  style: GoogleFonts.inter(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF0C2030),
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ListView.separated(
                            physics: const BouncingScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                            itemCount: _semesterList.length,
                            separatorBuilder: (context, index) =>
                                const SizedBox(height: 14),
                            itemBuilder: (context, index) {
                              final item = _semesterList[index];
                              return _SemesterSummaryCard(item: item);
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

class _SemesterSummary {
  final String title;
  final String ipBeban;
  final String sks;
  final String matkul;
  final String ipk;

  const _SemesterSummary({
    required this.title,
    required this.ipBeban,
    required this.sks,
    required this.matkul,
    required this.ipk,
  });
}

class _SemesterSummaryCard extends StatelessWidget {
  final _SemesterSummary item;

  const _SemesterSummaryCard({required this.item});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.32),
          width: 1.2,
        ),
      ),
      child: Column(
        children: [
          Text(
            item.title,
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF0C2030),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _MetricBox(
                  value: item.ipBeban,
                  label: 'IP Beban',
                  isYellow: false,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricBox(
                  value: item.sks,
                  label: 'SKS',
                  isYellow: true,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricBox(
                  value: item.matkul,
                  label: 'Matkul',
                  isYellow: false,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricBox(
                  value: item.ipk,
                  label: 'IPK',
                  isYellow: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetricBox extends StatelessWidget {
  final String value;
  final String label;
  final bool isYellow;

  const _MetricBox({
    required this.value,
    required this.label,
    required this.isYellow,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: isYellow ? const Color(0xFFFEF9C3) : Colors.white,
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: GoogleFonts.inter(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF1B3A54),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF334155),
            ),
          ),
        ],
      ),
    );
  }
}
