import 'package:flutter_test/flutter_test.dart';
import 'package:sama_mobile/models/notification_item.dart';

void main() {
  group('NotificationItem.fromJson', () {
    test('parses DOSEN notification fields and formatted time', () {
      // Arrange
      final now = DateTime.now();
      final json = {
        'id': 'notif-1',
        'sender': 'Mas Arfan',
        'title': 'Perubahan Jadwal',
        'categoryTag': 'Pemrograman Mobile • Info Kelas',
        'body': 'Kelas dimulai pukul 09.00 WIB.',
        'type': 'DOSEN',
        'timeSchedule': '09:00-11:30 WIB',
        'classMode': 'Luring',
        'roomLocation': 'Ruang 207',
        'avatarInitials': 'MA',
        'isRead': false,
        'createdAt': now.toIso8601String(),
      };

      // Act
      final item = NotificationItem.fromJson(json);

      // Assert
      expect(item.id, 'notif-1');
      expect(item.type, NotificationType.dosen);
      expect(item.avatarInitials, 'MA');
      expect(item.isRead, isFalse);
      expect(item.sectionLabel.startsWith('Hari ini'), isTrue);
    });

    test('defaults missing optional fields for SISTEM notification', () {
      // Arrange
      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      final json = {
        'id': 'notif-2',
        'title': 'Presensi QR Berhasil',
        'body': 'Kehadiran tercatat.',
        'createdAt': yesterday.toIso8601String(),
      };

      // Act
      final item = NotificationItem.fromJson(json);

      // Assert
      expect(item.sender, 'Sistem');
      expect(item.type, NotificationType.sistem);
      expect(item.categoryTag, 'INFO');
      expect(item.isRead, isFalse);
      expect(item.sectionLabel.startsWith('Kemarin'), isTrue);
    });
  });
}
