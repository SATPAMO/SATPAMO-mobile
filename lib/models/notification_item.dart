enum NotificationType { sistem, dosen }

class NotificationItem {
  final String id;
  final String sender;
  final String title;
  final String categoryTag;
  final String body;
  final NotificationType type;
  final String? timeSchedule;
  final String? classMode;
  final String? roomLocation;
  final String? actionLabel;
  final String? actionUrl;
  final String? avatarInitials;
  final DateTime createdAt;
  bool isRead;

  NotificationItem({
    required this.id,
    required this.sender,
    required this.title,
    required this.categoryTag,
    required this.body,
    required this.type,
    required this.createdAt,
    required this.isRead,
    this.timeSchedule,
    this.classMode,
    this.roomLocation,
    this.actionLabel,
    this.actionUrl,
    this.avatarInitials,
  });

  factory NotificationItem.fromJson(Map<String, dynamic> json) {
    final rawType = (json['type'] ?? 'SISTEM').toString().toUpperCase();
    final created =
        DateTime.tryParse(json['createdAt']?.toString() ?? '')?.toLocal() ??
            DateTime.now();

    return NotificationItem(
      id: json['id']?.toString() ?? '',
      sender: json['sender']?.toString() ?? 'Sistem',
      title: json['title']?.toString() ?? '',
      categoryTag: json['categoryTag']?.toString() ?? 'INFO',
      body: json['body']?.toString() ?? '',
      type: rawType == 'DOSEN' ? NotificationType.dosen : NotificationType.sistem,
      timeSchedule: json['timeSchedule']?.toString(),
      classMode: json['classMode']?.toString(),
      roomLocation: json['roomLocation']?.toString(),
      actionLabel: json['actionLabel']?.toString(),
      actionUrl: json['actionUrl']?.toString(),
      avatarInitials: json['avatarInitials']?.toString(),
      createdAt: created,
      isRead: json['isRead'] == true,
    );
  }

  String get formattedTime {
    final h = createdAt.hour.toString().padLeft(2, '0');
    final m = createdAt.minute.toString().padLeft(2, '0');
    return '$h.$m';
  }

  String get sectionLabel {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final itemDay = DateTime(createdAt.year, createdAt.month, createdAt.day);
    final diff = today.difference(itemDay).inDays;

    const days = [
      'Senin',
      'Selasa',
      'Rabu',
      'Kamis',
      'Jumat',
      'Sabtu',
      'Minggu',
    ];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];

    final datePart =
        '${days[createdAt.weekday - 1]}, ${createdAt.day} ${months[createdAt.month - 1]}';

    if (diff == 0) return 'Hari ini • $datePart';
    if (diff == 1) return 'Kemarin • $datePart';
    return datePart;
  }
}
