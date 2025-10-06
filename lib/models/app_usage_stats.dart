class AppUsageStats {
  final String packageName;
  final String appName;
  final Duration foregroundTime;
  final DateTime lastTimeUsed;
  final int launchCount;
  final String? iconPath;

  AppUsageStats({
    required this.packageName,
    required this.appName,
    required this.foregroundTime,
    required this.lastTimeUsed,
    required this.launchCount,
    this.iconPath,
  });

  factory AppUsageStats.fromMap(Map<String, dynamic> map) {
    return AppUsageStats(
      packageName: map['packageName'] ?? '',
      appName: map['appName'] ?? '',
      foregroundTime: Duration(milliseconds: map['foregroundTime'] ?? 0),
      lastTimeUsed: DateTime.fromMillisecondsSinceEpoch(map['lastTimeUsed'] ?? 0),
      launchCount: map['launchCount'] ?? 0,
      iconPath: map['iconPath'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'packageName': packageName,
      'appName': appName,
      'foregroundTime': foregroundTime.inMilliseconds,
      'lastTimeUsed': lastTimeUsed.millisecondsSinceEpoch,
      'launchCount': launchCount,
      'iconPath': iconPath,
    };
  }

  /// Get formatted usage time (e.g., "2h 15m", "45m", "30s")
  String get formattedUsageTime {
    final hours = foregroundTime.inHours;
    final minutes = foregroundTime.inMinutes % 60;
    final seconds = foregroundTime.inSeconds % 60;

    if (hours > 0) {
      return '${hours}h ${minutes}m';
    } else if (minutes > 0) {
      return '${minutes}m';
    } else {
      return '${seconds}s';
    }
  }

  /// Get formatted last used time (e.g., "2 hours ago", "Yesterday")
  String get formattedLastUsed {
    final now = DateTime.now();
    final difference = now.difference(lastTimeUsed);

    if (difference.inDays > 0) {
      return '${difference.inDays} day${difference.inDays > 1 ? 's' : ''} ago';
    } else if (difference.inHours > 0) {
      return '${difference.inHours} hour${difference.inHours > 1 ? 's' : ''} ago';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes} minute${difference.inMinutes > 1 ? 's' : ''} ago';
    } else {
      return 'Just now';
    }
  }

  /// Get usage percentage of total time
  double getUsagePercentage(Duration totalTime) {
    if (totalTime.inMilliseconds == 0) return 0.0;
    return (foregroundTime.inMilliseconds / totalTime.inMilliseconds) * 100;
  }

  /// Check if app was used today
  bool get wasUsedToday {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final lastUsed = DateTime(lastTimeUsed.year, lastTimeUsed.month, lastTimeUsed.day);
    return lastUsed.isAtSameMomentAs(today);
  }

  /// Check if app was used this week
  bool get wasUsedThisWeek {
    final now = DateTime.now();
    final weekAgo = now.subtract(const Duration(days: 7));
    return lastTimeUsed.isAfter(weekAgo);
  }

  @override
  String toString() {
    return 'AppUsageStats(packageName: $packageName, appName: $appName, foregroundTime: $formattedUsageTime, launchCount: $launchCount)';
  }
}