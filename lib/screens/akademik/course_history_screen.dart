import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/api_service.dart';

class CourseHistoryScreen extends StatefulWidget {
  final String mataKuliah;

  const CourseHistoryScreen({super.key, required this.mataKuliah});

  @override
  State<CourseHistoryScreen> createState() => _CourseHistoryScreenState();
}

class _CourseHistoryScreenState extends State<CourseHistoryScreen> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _history = [];

  @override
  void initState() {
    super.initState();
    _fetchHistory();
  }

  Future<void> _fetchHistory() async {
    try {
      final allAttendances = await ApiService.getMyAttendances();
      final filtered = allAttendances.where((att) {
        final className = att['namaKelas']?.toString() ??
            att['kelas']?['nama']?.toString() ??
            att['kelas']?['namaKelas']?.toString() ??
            att['className']?.toString() ??
            '';
        return className.toLowerCase().contains(widget.mataKuliah.toLowerCase()) ||
            widget.mataKuliah.toLowerCase().contains(className.toLowerCase());
      }).toList();

      if (mounted) {
        setState(() {
          _history = filtered;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('[CourseHistoryScreen] Error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Color _getStatusColor(String status) {
    switch (status.toUpperCase()) {
      case 'HADIR':
      case 'PRESENT':
        return Colors.greenAccent.shade400;
      case 'ALPHA':
      case 'ABSENT':
        return Colors.red.shade400;
      case 'IZIN':
      case 'SAKIT':
        return Colors.yellow.shade400;
      default:
        return Colors.white;
    }
  }

  Color _getInnerBgColor(String status) {
    switch (status.toUpperCase()) {
      case 'HADIR':
      case 'PRESENT':
        return Colors.greenAccent.withValues(alpha: 0.15);
      case 'ALPHA':
      case 'ABSENT':
        return Colors.red.withValues(alpha: 0.15);
      case 'IZIN':
      case 'SAKIT':
        return Colors.yellow.withValues(alpha: 0.15);
      default:
        return Colors.white.withValues(alpha: 0.1);
    }
  }

  String _formatDate(String? rawDate) {
    if (rawDate == null || rawDate.isEmpty) return 'Tanggal -';
    try {
      final dt = DateTime.parse(rawDate).toLocal();
      const months = [
        'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
        'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'
      ];
      return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
    } catch (_) {
      return rawDate.length > 10 ? rawDate.substring(0, 10) : rawDate;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF00A2FE), Color(0xFF0C2030)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0.0, 1.0],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // Custom App Bar
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16.0,
                  vertical: 12.0,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: const Icon(
                        Icons.arrow_back_ios_new,
                        color: Colors.white,
                        size: 28,
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    Text(
                      'RIWAYAT',
                      style: GoogleFonts.inter(
                        color: Colors.yellowAccent,
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.5,
                      ),
                    ),
                    const Icon(
                      Icons.notifications,
                      color: Colors.white,
                      size: 32,
                    ),
                  ],
                ),
              ),

              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  children: [
                    // Course Title Card
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 24,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.3),
                              width: 1,
                            ),
                          ),
                          child: Text(
                            widget.mataKuliah,
                            style: GoogleFonts.inter(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              height: 1.2,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    if (_isLoading)
                      const Center(
                        child: Padding(
                          padding: EdgeInsets.all(32.0),
                          child: CircularProgressIndicator(color: Colors.white),
                        ),
                      )
                    else if (_history.isEmpty)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32.0),
                          child: Column(
                            children: [
                              const Icon(
                                Icons.history_toggle_off_rounded,
                                color: Colors.white70,
                                size: 48,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Belum ada riwayat presensi',
                                style: GoogleFonts.inter(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Data presensi untuk mata kuliah ini akan muncul di sini setelah Anda melakukan absensi.',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.inter(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      ..._history.asMap().entries.map((entry) {
                        final index = entry.key;
                        final data = entry.value;
                        final status = (data['status'] ?? 'HADIR').toString().toUpperCase();
                        final dateStr = _formatDate(data['date']?.toString());
                        final checkInTime = data['checkIn']?.toString() ?? '-';
                        final notes = data['notes']?.toString();
                        final babNumber = _history.length - index;

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 16.0),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.3),
                                width: 1,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Pertemuan $babNumber • $dateStr',
                                      style: GoogleFonts.inter(
                                        color: const Color(0xFF0C2030),
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    if (checkInTime != '-')
                                      Text(
                                        checkInTime,
                                        style: GoogleFonts.inter(
                                          color: const Color(0xFF1E3A5F),
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _getInnerBgColor(status),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: _getStatusColor(status)
                                          .withValues(alpha: 0.4),
                                      width: 1,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        notes != null && notes.isNotEmpty
                                            ? 'Catatan: $notes'
                                            : 'Status Presensi:',
                                        style: GoogleFonts.inter(
                                          color: const Color(0xFF0C2030),
                                          fontSize: 11,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        status,
                                        style: GoogleFonts.inter(
                                          color: _getStatusColor(status),
                                          fontSize: 18,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 1.2,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
