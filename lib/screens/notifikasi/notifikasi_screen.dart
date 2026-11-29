import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/notification_item.dart';
import '../../services/api_service.dart';
import '../../services/notification_service.dart';

class NotifikasiScreen extends StatefulWidget {
  const NotifikasiScreen({super.key});

  @override
  State<NotifikasiScreen> createState() => _NotifikasiScreenState();
}

class _NotifikasiScreenState extends State<NotifikasiScreen> {
  String _activeFilter = 'Semua';
  bool _isLoading = true;
  String? _errorMessage;
  List<NotificationItem> _notifications = [];

  @override
  void initState() {
    super.initState();
    _loadNotifications();
  }

  Future<void> _loadNotifications() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final res = await ApiService.getNotifications();
    if (!mounted) return;

    if (res['success'] == true) {
      final items = (res['data'] as List<NotificationItem>?) ?? [];
      final unread = (res['unreadCount'] as int?) ??
          items.where((n) => !n.isRead).length;
      NotificationService.unreadCountNotifier.value = unread;
      setState(() {
        _notifications = items;
        _isLoading = false;
      });
    } else {
      setState(() {
        _isLoading = false;
        _errorMessage =
            res['message']?.toString() ?? 'Gagal memuat notifikasi.';
      });
    }
  }

  Future<void> _markAllAsRead() async {
    final ok = await ApiService.markAllNotificationsRead();
    if (!mounted) return;

    if (ok) {
      setState(() {
        for (final n in _notifications) {
          n.isRead = true;
        }
      });
      NotificationService.unreadCountNotifier.value = 0;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Semua notifikasi ditandai sudah dibaca.'),
          backgroundColor: Color(0xFF0072DF),
          duration: Duration(seconds: 2),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Gagal memperbarui status notifikasi.'),
          backgroundColor: Color(0xFFB91C1C),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _markSingleAsRead(NotificationItem item) async {
    if (item.isRead) return;
    setState(() => item.isRead = true);
    NotificationService.unreadCountNotifier.value =
        _notifications.where((n) => !n.isRead).length;
    await ApiService.markNotificationRead(item.id);
  }

  List<NotificationItem> get _filteredList {
    switch (_activeFilter) {
      case 'Belum dibaca':
        return _notifications.where((n) => !n.isRead).toList();
      case 'Sistem':
        return _notifications
            .where((n) => n.type == NotificationType.sistem)
            .toList();
      case 'Dosen':
        return _notifications
            .where((n) => n.type == NotificationType.dosen)
            .toList();
      default:
        return _notifications;
    }
  }

  int get _unreadCount => _notifications.where((n) => !n.isRead).length;

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredList;
    final Map<String, List<NotificationItem>> grouped = {};
    for (final item in filtered) {
      grouped.putIfAbsent(item.sectionLabel, () => []).add(item);
    }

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
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'NOTIFIKASI',
                                  style: GoogleFonts.inter(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w900,
                                    color: const Color(0xFFFFDD00),
                                    letterSpacing: 0.8,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Kabar kuliah dan status presensi Anda.',
                                  style: GoogleFonts.inter(
                                    fontSize: 13,
                                    color: Colors.white.withValues(alpha: 0.92),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_unreadCount > 0)
                            TextButton(
                              onPressed: _markAllAsRead,
                              style: TextButton.styleFrom(
                                minimumSize: const Size(44, 44),
                                foregroundColor: const Color(0xFFFFDD00),
                              ),
                              child: Text(
                                'Tandai dibaca',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: Row(
                    children: [
                      _buildFilterPill(
                        label: _unreadCount > 0
                            ? 'Semua ($_unreadCount baru)'
                            : 'Semua (${_notifications.length})',
                        filterKey: 'Semua',
                      ),
                      const SizedBox(width: 8),
                      _buildFilterPill(
                        label: 'Belum dibaca',
                        filterKey: 'Belum dibaca',
                      ),
                      const SizedBox(width: 8),
                      _buildFilterPill(label: 'Sistem', filterKey: 'Sistem'),
                      const SizedBox(width: 8),
                      _buildFilterPill(label: 'Dosen', filterKey: 'Dosen'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: _buildBody(grouped),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(Map<String, List<NotificationItem>> grouped) {
    if (_isLoading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: Colors.white),
            const SizedBox(height: 12),
            Text(
              'Memuat notifikasi...',
              style: GoogleFonts.inter(
                color: Colors.white.withValues(alpha: 0.9),
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                color: Colors.white70,
                size: 40,
              ),
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 14),
              ElevatedButton(
                onPressed: _loadNotifications,
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(120, 44),
                  backgroundColor: const Color(0xFFFFDD00),
                  foregroundColor: const Color(0xFF0C2030),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  'Coba lagi',
                  style: GoogleFonts.inter(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (grouped.isEmpty) {
      return RefreshIndicator(
        onRefresh: _loadNotifications,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(
              height: MediaQuery.of(context).size.height * 0.42,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.notifications_none_rounded,
                        color: Colors.white.withValues(alpha: 0.75),
                        size: 42,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _activeFilter == 'Semua'
                            ? 'Belum ada notifikasi. Pengingat kelas dan status presensi akan muncul di sini.'
                            : 'Tidak ada notifikasi pada filter "$_activeFilter".',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadNotifications,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        itemCount: grouped.keys.length,
        itemBuilder: (context, idx) {
          final sectionTitle = grouped.keys.elementAt(idx);
          final items = grouped[sectionTitle]!;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(
                  left: 4,
                  right: 4,
                  top: 8,
                  bottom: 8,
                ),
                child: Text(
                  sectionTitle,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: 0.9),
                  ),
                ),
              ),
              ...items.map((item) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _NotificationCard(
                    item: item,
                    onTap: () => _markSingleAsRead(item),
                  ),
                );
              }),
            ],
          );
        },
      ),
    );
  }

  Widget _buildFilterPill({required String label, required String filterKey}) {
    final isActive = _activeFilter == filterKey;

    return InkWell(
      onTap: () => setState(() => _activeFilter = filterKey),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isActive
              ? const Color(0xFFFFDD00)
              : Colors.white.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isActive
                ? const Color(0xFFFFDD00)
                : Colors.white.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
        child: Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: isActive ? const Color(0xFF0C2030) : Colors.white,
          ),
        ),
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  final NotificationItem item;
  final VoidCallback onTap;

  const _NotificationCard({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isUnread = !item.isRead;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: isUnread ? 0.88 : 0.72),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isUnread
                  ? const Color(0xFFFFDD00)
                  : Colors.white.withValues(alpha: 0.45),
              width: isUnread ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFF0C2030),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: item.avatarInitials != null
                    ? Text(
                        item.avatarInitials!,
                        style: GoogleFonts.inter(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFFFFDD00),
                        ),
                      )
                    : const Icon(
                        Icons.notifications_active_outlined,
                        size: 20,
                        color: Color(0xFFFFDD00),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            item.sender,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF0C2030),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          item.formattedTime,
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF334155),
                          ),
                        ),
                        if (isUnread) ...[
                          const SizedBox(width: 6),
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: Color(0xFF0066CC),
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      item.categoryTag,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF0055A5),
                        letterSpacing: 0.3,
                      ),
                    ),
                    if (item.title.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        item.title,
                        style: GoogleFonts.inter(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF0C2030),
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      item.body,
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        color: const Color(0xFF1E293B),
                        height: 1.38,
                      ),
                    ),
                    if (item.timeSchedule != null) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.alarm_rounded,
                                size: 14,
                                color: Color(0xFF0055A5),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                item.timeSchedule!,
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF0C2030),
                                ),
                              ),
                            ],
                          ),
                          if (item.classMode != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: item.classMode == 'Daring'
                                    ? const Color(0xFFFEF08A)
                                    : const Color(0xFFDCFCE7),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                item.classMode!,
                                style: GoogleFonts.inter(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: item.classMode == 'Daring'
                                      ? const Color(0xFF854D0E)
                                      : const Color(0xFF166534),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                    if (item.roomLocation != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on_rounded,
                            size: 13,
                            color: Color(0xFF0055A5),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              item.roomLocation!,
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: const Color(0xFF1E3A5F),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (item.actionLabel != null && item.actionUrl != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0C2030),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.videocam_rounded,
                              size: 18,
                              color: Color(0xFFFFDD00),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.actionLabel!,
                                    style: GoogleFonts.inter(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: const Color(0xFFFFDD00),
                                    ),
                                  ),
                                  Text(
                                    item.actionUrl!,
                                    style: GoogleFonts.inter(
                                      fontSize: 10.5,
                                      color: Colors.white70,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.north_east_rounded,
                              size: 14,
                              color: Colors.white70,
                            ),
                          ],
                        ),
                      ),
                    ],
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
