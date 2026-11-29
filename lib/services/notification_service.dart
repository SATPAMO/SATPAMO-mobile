import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/notification_item.dart';
import '../screens/notifikasi/notifikasi_screen.dart';
import 'api_service.dart';
import 'prefs_cache.dart';

/// Mengelola local notification OS (Android) dan sinkronisasi polling notifikasi backend.
class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const String _channelId = 'satpamo_presensi_channel';
  static const String _channelName = 'Notifikasi SATPAMO';
  static const String _channelDescription =
      'Pengingat jadwal kelas, status presensi, dan info dosen.';
  static const String _seenIdsKey = 'seen_notification_ids';
  static const int _scheduleReminderBaseId = 1000;
  static const int _maxScheduleReminderSlots = 50;

  static final ValueNotifier<int> unreadCountNotifier = ValueNotifier<int>(0);

  static GlobalKey<NavigatorState>? _navigatorKey;
  static bool _initialized = false;
  static Timer? _pollTimer;

  static Future<void> init({GlobalKey<NavigatorState>? navigatorKey}) async {
    _navigatorKey = navigatorKey ?? _navigatorKey;
    if (_initialized) return;

    tz_data.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Jakarta'));

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinInit = DarwinInitializationSettings();
    const settings = InitializationSettings(
      android: androidInit,
      iOS: darwinInit,
      macOS: darwinInit,
    );

    try {
      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: _onNotificationTap,
      );
      await requestPermission();
      _initialized = true;
    } catch (e) {
      debugPrint('[NotificationService] init error: $e');
    }
  }

  static void _onNotificationTap(NotificationResponse response) {
    final nav = _navigatorKey?.currentState;
    if (nav == null) return;
    nav.push(MaterialPageRoute(builder: (_) => const NotifikasiScreen()));
  }

  static Future<bool> requestPermission() async {
    try {
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlugin != null) {
        final granted = await androidPlugin.requestNotificationsPermission();
        return granted ?? true;
      }
    } catch (e) {
      debugPrint('[NotificationService] requestPermission error: $e');
    }
    return true;
  }

  static NotificationDetails get _defaultDetails => const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDescription,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      );

  /// Menampilkan notifikasi langsung ke tray HP.
  static Future<void> showInstant({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (!_initialized) await init();
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: _defaultDetails,
        payload: payload,
      );
    } catch (e) {
      debugPrint('[NotificationService] showInstant error: $e');
    }
  }

  /// Menjadwalkan pengingat lokal 15 menit sebelum kelas yang berlangsung hari ini.
  static Future<void> scheduleTodayClassReminders(
    List<Map<String, dynamic>> schedules,
  ) async {
    if (!_initialized) await init();

    for (var i = 0; i < _maxScheduleReminderSlots; i++) {
      try {
        await _plugin.cancel(id: _scheduleReminderBaseId + i);
      } catch (_) {}
    }

    final jakarta = tz.getLocation('Asia/Jakarta');
    final now = tz.TZDateTime.now(jakarta);
    const hariList = [
      'SENIN',
      'SELASA',
      'RABU',
      'KAMIS',
      'JUMAT',
      'SABTU',
      'MINGGU',
    ];
    final todayHari = hariList[now.weekday - 1];

    var slot = 0;
    for (final sched in schedules) {
      if (slot >= _maxScheduleReminderSlots) break;
      final hari = (sched['hari'] ?? '').toString().toUpperCase();
      if (hari != todayHari) continue;

      final jamMulai = (sched['jamMulai'] ?? '').toString();
      final parts = jamMulai.split(':');
      if (parts.length < 2) continue;
      final hour = int.tryParse(parts[0]);
      final minute = int.tryParse(parts[1]);
      if (hour == null || minute == null) continue;

      final classStart = tz.TZDateTime(
        jakarta,
        now.year,
        now.month,
        now.day,
        hour,
        minute,
      );
      final remindAt = classStart.subtract(const Duration(minutes: 15));
      if (!remindAt.isAfter(now)) continue;

      final namaKelas = sched['namaKelas']?.toString() ?? 'Kuliah';
      final ruangan = sched['ruangan']?.toString() ?? 'Ruang Kelas';

      try {
        await _plugin.zonedSchedule(
          id: _scheduleReminderBaseId + slot,
          scheduledDate: remindAt,
          notificationDetails: _defaultDetails,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: 'Kelas $namaKelas sebentar lagi',
          body: 'Mulai $jamMulai WIB di $ruangan. Siapkan presensi SATPAMO.',
          payload: sched['kelasId']?.toString(),
        );
        slot++;
      } catch (e) {
        debugPrint('[NotificationService] zonedSchedule error: $e');
      }
    }
  }

  /// Sinkronisasi notifikasi dari backend dan tampilkan push lokal untuk item baru.
  static Future<List<NotificationItem>> syncFromBackend({
    bool showLocalAlerts = true,
  }) async {
    if (!ApiService.isLoggedIn) return [];

    final res = await ApiService.getNotifications();
    if (res['success'] != true) return [];

    final items = (res['data'] as List<NotificationItem>?) ?? [];
    final unread = (res['unreadCount'] as int?) ??
        items.where((item) => !item.isRead).length;
    unreadCountNotifier.value = unread;

    if (!showLocalAlerts || items.isEmpty) return items;

    final prefs = await PrefsCache.instance;
    final seenList = prefs.getStringList(_seenIdsKey) ?? <String>[];
    final seenSet = seenList.toSet();
    final isFirstSync = seenSet.isEmpty;

    final newUnread = items
        .where((item) => !item.isRead && !seenSet.contains(item.id))
        .toList();

    // Batasi maksimal 2 alert saat sinkronisasi awal agar tidak membanjiri tray HP.
    final alertsToShow =
        isFirstSync ? newUnread.take(2).toList() : newUnread.take(5).toList();

    for (final item in alertsToShow) {
      await showInstant(
        id: item.id.hashCode & 0x7fffffff,
        title: item.title.isNotEmpty ? item.title : item.categoryTag,
        body: item.body,
        payload: item.id,
      );
    }

    final updatedSeen = <String>{
      ...seenSet,
      ...items.map((e) => e.id),
    }.toList();
    if (updatedSeen.length > 150) {
      updatedSeen.removeRange(0, updatedSeen.length - 150);
    }
    await prefs.setStringList(_seenIdsKey, updatedSeen);

    return items;
  }

  /// Mulai polling berkala selama aplikasi aktif agar notifikasi baru masuk otomatis ke HP.
  static void startForegroundPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      syncFromBackend(showLocalAlerts: true);
    });
  }

  static void stopForegroundPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }
}
