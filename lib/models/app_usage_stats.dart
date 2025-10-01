class AppUsageStats {
  final String packageName;
  final String appName;
  final int totalTimeInForeground; // in milliseconds
  final int lastTimeUsed; // timestamp
  final int launchCount; // number of times app was opened
  final int firstTimeStamp; // timestamp when usage started
  final int lastTimeStamp; // timestamp when usage ended

  AppUsageStats({
    required this.packageName,
    required this.appName,
    required this.totalTimeInForeground,
    required this.lastTimeUsed,
    required this.launchCount,
    required this.firstTimeStamp,
    required this.lastTimeStamp,
  });

  factory AppUsageStats.fromMap(Map<String, dynamic> map) {
    return AppUsageStats(
      packageName: map['packageName'] ?? '',
      appName: map['appName'] ?? '',
      totalTimeInForeground: map['totalTimeInForeground'] ?? 0,
      lastTimeUsed: map['lastTimeUsed'] ?? 0,
      launchCount: map['launchCount'] ?? 0,
      firstTimeStamp: map['firstTimeStamp'] ?? 0,
      lastTimeStamp: map['lastTimeStamp'] ?? 0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'packageName': packageName,
      'appName': appName,
      'totalTimeInForeground': totalTimeInForeground,
      'lastTimeUsed': lastTimeUsed,
      'launchCount': launchCount,
      'firstTimeStamp': firstTimeStamp,
      'lastTimeStamp': lastTimeStamp,
    };
  }

  // Helper methods for formatting
  String get formattedTime {
    final hours = totalTimeInForeground ~/ (1000 * 60 * 60);
    final minutes = (totalTimeInForeground % (1000 * 60 * 60)) ~/ (1000 * 60);
    final seconds = (totalTimeInForeground % (1000 * 60)) ~/ 1000;
    
    if (hours > 0) {
      return '${hours}h ${minutes}m';
    } else if (minutes > 0) {
      return '${minutes}m ${seconds}s';
    } else {
      return '${seconds}s';
    }
  }

  String get formattedLastUsed {
    if (lastTimeUsed == 0) return 'Never used';
    
    final now = DateTime.now();
    final lastUsed = DateTime.fromMillisecondsSinceEpoch(lastTimeUsed);
    final difference = now.difference(lastUsed);
    
    if (difference.inDays > 0) {
      return '${difference.inDays} days ago';
    } else if (difference.inHours > 0) {
      return '${difference.inHours} hours ago';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes} minutes ago';
    } else {
      return 'Just now';
    }
  }

  String get formattedLaunchCount {
    if (launchCount == 0) return 'Never opened';
    if (launchCount == 1) return 'Opened once';
    return 'Opened $launchCount times';
  }

  DateTime get lastUsedDate {
    return DateTime.fromMillisecondsSinceEpoch(lastTimeUsed);
  }
}

class DeviceUsageStats {
  final int totalScreenTime; // in milliseconds
  final int totalPhoneUsage; // in milliseconds
  final DateTime date;
  final List<AppUsageStats> appUsageStats;

  DeviceUsageStats({
    required this.totalScreenTime,
    required this.totalPhoneUsage,
    required this.date,
    required this.appUsageStats,
  });

  factory DeviceUsageStats.fromMap(Map<String, dynamic> map) {
    return DeviceUsageStats(
      totalScreenTime: map['totalScreenTime'] ?? 0,
      totalPhoneUsage: map['totalPhoneUsage'] ?? 0,
      date: DateTime.fromMillisecondsSinceEpoch(map['date'] ?? 0),
      appUsageStats: (map['appUsageStats'] as List<dynamic>?)
              ?.map((e) => AppUsageStats.fromMap(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'totalScreenTime': totalScreenTime,
      'totalPhoneUsage': totalPhoneUsage,
      'date': date.millisecondsSinceEpoch,
      'appUsageStats': appUsageStats.map((e) => e.toMap()).toList(),
    };
  }

  String get formattedTotalScreenTime {
    final hours = totalScreenTime ~/ (1000 * 60 * 60);
    final minutes = (totalScreenTime % (1000 * 60 * 60)) ~/ (1000 * 60);
    
    if (hours > 0) {
      return '${hours}h ${minutes}m';
    } else {
      return '${minutes}m';
    }
  }

  String get formattedTotalPhoneUsage {
    final hours = totalPhoneUsage ~/ (1000 * 60 * 60);
    final minutes = (totalPhoneUsage % (1000 * 60 * 60)) ~/ (1000 * 60);
    
    if (hours > 0) {
      return '${hours}h ${minutes}m';
    } else {
      return '${minutes}m';
    }
  }
}
