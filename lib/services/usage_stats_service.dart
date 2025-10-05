import 'package:flutter/services.dart';
import '../models/app_usage_stats.dart';

class UsageStatsService {
  static const MethodChannel _channel = MethodChannel('app_list_service');

  /// Get usage statistics for all apps for the specified number of days
  static Future<DeviceUsageStats?> getUsageStats({int days = 1}) async {
    try {
      print('UsageStatsService: Requesting usage stats for $days days');
      final result = await _channel.invokeMethod('getUsageStats', {'days': days});
      print('UsageStatsService: Received result: $result');
      if (result != null) {
        // Convert the result to the proper type
        final Map<String, dynamic> resultMap = Map<String, dynamic>.from(result as Map);
        final deviceStats = DeviceUsageStats.fromMap(resultMap);
        print('UsageStatsService: Parsed device stats - ${deviceStats.appUsageStats.length} apps, total time: ${deviceStats.totalScreenTime}ms');
        return deviceStats;
      }
      return null;
    } catch (e) {
      print('Error getting usage stats: $e');
      return null;
    }
  }

  /// Get usage statistics for a specific app
  static Future<AppUsageStats?> getAppUsageStats(String packageName, {int days = 1}) async {
    try {
      final result = await _channel.invokeMethod('getAppUsageStats', {
        'packageName': packageName,
        'days': days,
      });
      if (result != null) {
        return AppUsageStats.fromMap(Map<String, dynamic>.from(result as Map));
      }
      return null;
    } catch (e) {
      print('Error getting app usage stats for $packageName: $e');
      return null;
    }
  }

  /// Get total screen time for the specified number of days
  static Future<Map<String, dynamic>?> getTotalScreenTime({int days = 1}) async {
    try {
      final result = await _channel.invokeMethod('getTotalScreenTime', {'days': days});
      if (result != null) {
        return Map<String, dynamic>.from(result as Map);
      }
      return null;
    } catch (e) {
      print('Error getting total screen time: $e');
      return null;
    }
  }

  /// Check if usage stats permission is granted
  static Future<bool> hasUsageStatsPermission() async {
    try {
      final result = await _channel.invokeMethod('hasUsageStatsPermission');
      return result as bool? ?? false;
    } catch (e) {
      print('Error checking usage stats permission: $e');
      return false;
    }
  }

  /// Request usage stats permission (opens settings)
  static Future<void> requestUsageStatsPermission() async {
    try {
      await _channel.invokeMethod('requestUsageStatsPermission');
    } catch (e) {
      print('Error requesting usage stats permission: $e');
    }
  }

  /// Format time duration from milliseconds to readable string
  static String formatTime(int milliseconds) {
    final hours = milliseconds ~/ (1000 * 60 * 60);
    final minutes = (milliseconds % (1000 * 60 * 60)) ~/ (1000 * 60);
    final seconds = (milliseconds % (1000 * 60)) ~/ 1000;
    
    if (hours > 0) {
      return '${hours}h ${minutes}m';
    } else if (minutes > 0) {
      return '${minutes}m ${seconds}s';
    } else if (seconds > 0) {
      return '${seconds}s';
    } else {
      return '0s';
    }
  }

  /// Format last used time to readable string
  static String formatLastUsed(int timestamp) {
    if (timestamp == 0) return 'Never used';
    
    final now = DateTime.now();
    final lastUsed = DateTime.fromMillisecondsSinceEpoch(timestamp);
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

  /// Format launch count to readable string
  static String formatLaunchCount(int count) {
    if (count == 0) return 'Never opened';
    if (count == 1) return 'Opened once';
    return 'Opened $count times';
  }
}
