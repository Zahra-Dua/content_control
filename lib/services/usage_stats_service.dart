import 'dart:async';
import 'package:flutter/services.dart';
import '../models/app_usage_stats.dart';
import 'local_storage_service.dart';

class UsageStatsService {
  static const MethodChannel _channel = MethodChannel('usage_stats_service');
  static const MethodChannel _urlChannel = MethodChannel('url_tracking');
  final LocalStorageService _localStorage = LocalStorageService();
  
  // Singleton pattern
  static final UsageStatsService _instance = UsageStatsService._internal();
  factory UsageStatsService() => _instance;
  UsageStatsService._internal();

  /// Check if usage stats permission is granted
  Future<bool> hasUsageStatsPermission() async {
    try {
      final bool result = await _channel.invokeMethod('hasUsageStatsPermission');
      return result;
    } catch (e) {
      print('Error checking usage stats permission: $e');
      return false;
    }
  }

  /// Request usage stats permission
  Future<void> requestUsageStatsPermission() async {
    try {
      await _channel.invokeMethod('requestUsageStatsPermission');
    } catch (e) {
      print('Error requesting usage stats permission: $e');
    }
  }

  /// Get app usage stats for a specific time period
  Future<List<AppUsageStats>> getAppUsageStats({
    required DateTime startTime,
    required DateTime endTime,
  }) async {
    try {
      final List<dynamic> statsData = await _channel.invokeMethod('getAppUsageStats', {
        'startTime': startTime.millisecondsSinceEpoch,
        'endTime': endTime.millisecondsSinceEpoch,
      });
      
      return statsData.map((data) => AppUsageStats.fromMap(Map<String, dynamic>.from(data))).toList();
    } catch (e) {
      print('Error getting app usage stats: $e');
      return [];
    }
  }

  /// Get today's app usage stats
  Future<List<AppUsageStats>> getTodayUsageStats() async {
    final now = DateTime.now();
    final startOfDay = DateTime(now.year, now.month, now.day);
    final stats = await getAppUsageStats(startTime: startOfDay, endTime: now);
    // Mirror used minutes into local limits store for enforcement hooks
    try {
      final limits = await _localStorage.getAppDailyLimits();
      // Global total
      final totalUsed = stats.fold<int>(0, (total, s) => total + s.foregroundTime.inMinutes);
      await _localStorage.updateGlobalUsedMinutes(totalUsed);
      final global = await _localStorage.getGlobalDailyLimit();
      final globalLimit = (global['dailyLimitMinutes'] ?? 0) as int;
      if (globalLimit > 0 && totalUsed >= globalLimit) {
        final endOfDay = DateTime(now.year, now.month, now.day).add(const Duration(days: 1));
        await setGlobalRestriction(endOfDay);
      }
      for (final s in stats) {
        if (limits.containsKey(s.packageName)) {
          await _localStorage.updateAppUsage(
            s.packageName,
            s.foregroundTime.inMinutes,
          );
          final item = Map<String, dynamic>.from(limits[s.packageName]);
          final limit = (item['dailyLimitMinutes'] ?? 0) as int;
          if (limit > 0 && s.foregroundTime.inMinutes >= limit) {
            // Enforce restriction until next day
            final endOfDay = DateTime(now.year, now.month, now.day).add(const Duration(days: 1));
            await setAppRestriction(s.packageName, endOfDay);
          }
        }
      }
    } catch (_) {}
    return stats;
  }

  Future<void> setGlobalRestriction(DateTime until) async {
    try {
      await _urlChannel.invokeMethod('setGlobalRestriction', {
        'untilMs': until.millisecondsSinceEpoch,
      });
    } catch (e) {
      print('Error setting global restriction: $e');
    }
  }

  Future<void> clearGlobalRestriction() async {
    try {
      await _urlChannel.invokeMethod('clearGlobalRestriction');
    } catch (e) {
      print('Error clearing global restriction: $e');
    }
  }

  /// Get weekly app usage stats
  Future<List<AppUsageStats>> getWeeklyUsageStats() async {
    final now = DateTime.now();
    final weekAgo = now.subtract(const Duration(days: 7));
    return await getAppUsageStats(startTime: weekAgo, endTime: now);
  }

  /// Get daily usage stats for the past week
  Future<Map<DateTime, List<AppUsageStats>>> getDailyUsageStatsForWeek() async {
    final now = DateTime.now();
    final Map<DateTime, List<AppUsageStats>> dailyStats = {};
    
    for (int i = 6; i >= 0; i--) {
      final date = now.subtract(Duration(days: i));
      final startOfDay = DateTime(date.year, date.month, date.day);
      final endOfDay = startOfDay.add(const Duration(days: 1)).subtract(const Duration(milliseconds: 1));
      
      final dayStats = await getAppUsageStats(startTime: startOfDay, endTime: endOfDay);
      dailyStats[startOfDay] = dayStats;
    }
    
    return dailyStats;
  }

  /// Get total screen time for today
  Future<Duration> getTodayScreenTime() async {
    try {
      final todayStats = await getTodayUsageStats();
      final totalTime = todayStats.fold<Duration>(
        Duration.zero,
        (total, stat) => total + stat.foregroundTime,
      );
      return totalTime;
    } catch (e) {
      print('Error getting today screen time: $e');
      return Duration.zero;
    }
  }

  /// Get total screen time for the week
  Future<Duration> getWeeklyScreenTime() async {
    try {
      final weekStats = await getWeeklyUsageStats();
      final totalTime = weekStats.fold<Duration>(
        Duration.zero,
        (total, stat) => total + stat.foregroundTime,
      );
      return totalTime;
    } catch (e) {
      print('Error getting weekly screen time: $e');
      return Duration.zero;
    }
  }

  /// Get top used apps for today
  Future<List<AppUsageStats>> getTopUsedAppsToday({int limit = 10}) async {
    final todayStats = await getTodayUsageStats();
    todayStats.sort((a, b) => b.foregroundTime.compareTo(a.foregroundTime));
    return todayStats.take(limit).toList();
  }

  /// Get top used apps for the week
  Future<List<AppUsageStats>> getTopUsedAppsWeek({int limit = 10}) async {
    final weekStats = await getWeeklyUsageStats();
    weekStats.sort((a, b) => b.foregroundTime.compareTo(a.foregroundTime));
    return weekStats.take(limit).toList();
  }

  /// Get app usage stats for a specific app
  Future<AppUsageStats?> getAppUsageStatsForApp(String packageName, {
    required DateTime startTime,
    required DateTime endTime,
  }) async {
    try {
      final allStats = await getAppUsageStats(startTime: startTime, endTime: endTime);
      return allStats.firstWhere(
        (stat) => stat.packageName == packageName,
        orElse: () => AppUsageStats(
          packageName: packageName,
          appName: '',
          foregroundTime: Duration.zero,
          lastTimeUsed: DateTime.now(),
          launchCount: 0,
        ),
      );
    } catch (e) {
      print('Error getting app usage stats for $packageName: $e');
      return null;
    }
  }

  /// Get screen unlock count for today
  Future<int> getTodayUnlockCount() async {
    try {
      final int result = await _channel.invokeMethod('getTodayUnlockCount');
      return result;
    } catch (e) {
      print('Error getting today unlock count: $e');
      return 0;
    }
  }

  /// Get screen unlock count for the week
  Future<int> getWeeklyUnlockCount() async {
    try {
      final int result = await _channel.invokeMethod('getWeeklyUnlockCount');
      return result;
    } catch (e) {
      print('Error getting weekly unlock count: $e');
      return 0;
    }
  }

  /// Get current foreground app
  Future<String?> getCurrentForegroundApp() async {
    try {
      final String? result = await _channel.invokeMethod('getCurrentForegroundApp');
      return result;
    } catch (e) {
      print('Error getting current foreground app: $e');
      return null;
    }
  }

  /// Start monitoring app usage (for real-time updates)
  Future<void> startMonitoring() async {
    try {
      await _channel.invokeMethod('startMonitoring');
    } catch (e) {
      print('Error starting monitoring: $e');
    }
  }

  /// Enforce app restriction until a specific time (epoch ms)
  Future<void> setAppRestriction(String packageName, DateTime until) async {
    try {
      await _urlChannel.invokeMethod('setAppRestriction', {
        'packageName': packageName,
        'untilMs': until.millisecondsSinceEpoch,
      });
    } catch (e) {
      print('Error setting app restriction: $e');
    }
  }

  Future<void> clearAppRestriction(String packageName) async {
    try {
      await _urlChannel.invokeMethod('clearAppRestriction', {
        'packageName': packageName,
      });
    } catch (e) {
      print('Error clearing app restriction: $e');
    }
  }

  Future<void> clearAllRestrictions() async {
    try {
      await _urlChannel.invokeMethod('clearAllRestrictions');
    } catch (e) {
      print('Error clearing all restrictions: $e');
    }
  }

  /// Stop monitoring app usage
  Future<void> stopMonitoring() async {
    try {
      await _channel.invokeMethod('stopMonitoring');
    } catch (e) {
      print('Error stopping monitoring: $e');
    }
  }

  /// Get comprehensive usage report
  Future<Map<String, dynamic>> getUsageReport() async {
    try {
      final todayScreenTime = await getTodayScreenTime();
      final weekScreenTime = await getWeeklyScreenTime();
      final todayUnlocks = await getTodayUnlockCount();
      final weekUnlocks = await getWeeklyUnlockCount();
      final topAppsToday = await getTopUsedAppsToday(limit: 5);
      final topAppsWeek = await getTopUsedAppsWeek(limit: 5);

      return {
        'todayScreenTime': todayScreenTime.inMinutes,
        'weekScreenTime': weekScreenTime.inMinutes,
        'todayUnlocks': todayUnlocks,
        'weekUnlocks': weekUnlocks,
        'topAppsToday': topAppsToday.map((app) => {
          'packageName': app.packageName,
          'appName': app.appName,
          'usageTime': app.foregroundTime.inMinutes,
          'launchCount': app.launchCount,
        }).toList(),
        'topAppsWeek': topAppsWeek.map((app) => {
          'packageName': app.packageName,
          'appName': app.appName,
          'usageTime': app.foregroundTime.inMinutes,
          'launchCount': app.launchCount,
        }).toList(),
      };
    } catch (e) {
      print('Error getting usage report: $e');
      return {};
    }
  }
}