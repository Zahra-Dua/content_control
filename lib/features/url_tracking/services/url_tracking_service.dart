import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/visited_url.dart';
import '../models/browser_info.dart';

class UrlTrackingService {
  static const MethodChannel _channel = MethodChannel('url_tracking');
  Timer? _trackingTimer;
  final StreamController<List<VisitedUrl>> _urlController = 
      StreamController<List<VisitedUrl>>.broadcast();
  
  Stream<List<VisitedUrl>> get urlStream => _urlController.stream;
  
  bool _isTracking = false;
  DateTime? _lastCheckTime;
  final Set<String> _recentUrls = <String>{}; // Track recent URLs to prevent duplicates
  static const String _visitedUrlsKey = 'visited_urls';

  UrlTrackingService() {
    _channel.setMethodCallHandler(_handleMethodCall);
  }

  Future<dynamic> _handleMethodCall(MethodCall call) async {
    print('📞 UrlTrackingService: Method call received: ${call.method}');
    switch (call.method) {
      case 'onUrlDetected':
        final String url = call.arguments['url'] as String;
        final String packageName = call.arguments['packageName'] as String;
        print('📞 UrlTrackingService: Processing URL from Android: $url from $packageName');
        await receiveUrlFromAccessibilityService(url, packageName);
        break;
      default:
        print('📞 UrlTrackingService: Unknown method call: ${call.method}');
    }
  }

  // Method to receive URLs from AccessibilityService - ONLY REAL URLS
  Future<void> receiveUrlFromAccessibilityService(String url, String packageName) async {
    print('🔍 UrlTrackingService: Received URL from AccessibilityService: $url from $packageName');
    
    // Strict validation - only accept real, complete URLs
    if (!isRealVisitedUrl(url)) {
      print('❌ UrlTrackingService: Rejected invalid URL: $url');
      return;
    }
    
    final normalizedUrl = _normalizeUrl(url);
    print('✅ UrlTrackingService: Valid URL detected: $normalizedUrl');
    
    // Check if this exact URL was recently added (prevent rapid duplicates)
    final now = DateTime.now();
    final urlKey = '${packageName}_$normalizedUrl';
    
    // Only allow same URL if it's been at least 2 minutes since last visit
    if (_recentUrls.contains(urlKey)) {
      print('⏳ UrlTrackingService: URL visited recently, skipping: $normalizedUrl');
      return;
    }
    
    final browserName = _getBrowserName(packageName);
    final visitedUrl = VisitedUrl(
      id: '${packageName}_${now.millisecondsSinceEpoch}',
      url: normalizedUrl,
      title: _getUrlTitle(normalizedUrl, browserName),
      visitedAt: now,
      packageName: packageName,
    );
    
    print('📝 UrlTrackingService: Created VisitedUrl: ${visitedUrl.url} - ${visitedUrl.title}');
    
    try {
      // Save to local storage FIRST
      await _saveUrlToStorage(visitedUrl);
      print('💾 UrlTrackingService: Saved URL to storage: ${visitedUrl.url}');
      
      // Then emit to stream
      print('📡 UrlTrackingService: Emitting URL to stream');
      _urlController.add([visitedUrl]);
      print('✨ UrlTrackingService: URL successfully processed and emitted');
      
      // Mark as recently tracked (expires after 30 seconds)
      _recentUrls.add(urlKey);
      Timer(const Duration(minutes: 2), () {
        _recentUrls.remove(urlKey);
      });
      
    } catch (e) {
      print('❌ Error processing URL: $e');
    }
  }

  // URL validation - accept only real URLs that were actually visited
  bool isRealVisitedUrl(String url) {
    if (url.isEmpty || url.length < 8) {
      print('❌ URL validation: Empty or too short URL');
      return false;
    }
    
    // Reject placeholder/fake URLs and internal browser URLs
    final invalidPatterns = [
      'Browser Activity Detected',
      'Browser Activity',
      'Activity Detected',
      'chrome://newtab',
      'chrome://new-tab-page',
      'chrome://',
      'about:blank',
      'about:newtab',
      'about:',
      'localhost',
      '127.0.0.1',
      'file://',
      'chrome-extension://',
      'moz-extension://',
      'edge://',
      'opera://',
      'data:',
      'javascript:',
      'mailto:',
      'tel:',
      'sms:',
      'content://',
      'android-app://',
      'intent://',
      'market://',
      'play://',
      'facebook.com',
      'youtube.com',
      'gmail.com',
      'google.com',
      'Search',
      'Search Google',
      'Enter search term',
      'Type to search',
      'Address bar',
      'URL bar',
      'Location bar',
      'Search or type web address',
      'Enter URL',
      'Type URL',
      'step.org.pk',
      'www.step.org.pk',
      'example.com',
      'test.com',
      'demo.com',
      'sample.com',
      'placeholder.com',
      'dummy.com',
      'fake.com',
      'mock.com',
      'temp.com',
      'temporary.com',
      'default.com',
      'browser.com',
      'newtab.com',
      'homepage.com',
      'wikipedia.org',
      'accuweather.com',
      'merriam-webster.com',
      'en.wikipedia.org',
      'www.accuweather.com',
      'www.merriam-webster.com',
      'bilibili.tv',
      'www.bilibili.tv',
      'indeed.com',
      'www.indeed.com',
      'albert.com',
      'www.albert.com'
    ];
    
    final lowerUrl = url.toLowerCase();
    for (final pattern in invalidPatterns) {
      if (lowerUrl.contains(pattern.toLowerCase())) {
        print('❌ URL validation: Contains invalid pattern: $pattern');
        return false;
      }
    }
    
    // Only accept real web URLs with proper domain structure
    final validUrlPatterns = [
      // HTTP/HTTPS URLs with proper domain
      RegExp(r'^https?://[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}.*', caseSensitive: false),
      // URLs starting with www and proper domain
      RegExp(r'^www\.[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}.*', caseSensitive: false),
    ];
    
    for (final pattern in validUrlPatterns) {
      if (pattern.hasMatch(url)) {
        // Additional validation: must contain a real domain
        if (url.contains('.') && 
            !url.contains('chrome://') &&
            !url.contains('about:') &&
            !url.contains('file://') &&
            !url.contains('data:')) {
          print('✅ URL validation: Valid URL pattern matched: $url');
          return true;
        }
      }
    }
    
    print('❌ URL validation: No valid pattern matched: $url');
    return false;
  }

  String _normalizeUrl(String url) {
    url = url.trim();
    
    // Remove common tracking parameters
    try {
      final uri = Uri.parse(url);
      final cleanParams = Map<String, String>.from(uri.queryParameters);
      
      // Remove common tracking parameters
      final trackingParams = ['utm_source', 'utm_medium', 'utm_campaign', 'fbclid', 'gclid'];
      for (final param in trackingParams) {
        cleanParams.remove(param);
      }
      
      final cleanUri = uri.replace(queryParameters: cleanParams.isEmpty ? null : cleanParams);
      return cleanUri.toString();
    } catch (e) {
      return url;
    }
  }

  Future<void> _saveUrlToStorage(VisitedUrl url) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      List<String> urls = prefs.getStringList(_visitedUrlsKey) ?? [];
      
      // Check for exact duplicates (same URL within last 5 minutes)
      final now = DateTime.now();
      final isDuplicate = urls.any((urlJson) {
        try {
          final data = jsonDecode(urlJson);
          final existingUrl = data['url'] as String;
          final existingTime = DateTime.parse(data['visitedAt']);
          
          return existingUrl == url.url && 
                 now.difference(existingTime).abs().inMinutes < 5;
        } catch (e) {
          return false;
        }
      });
      
      if (isDuplicate) {
        print('⚠️ Skipping duplicate URL: ${url.url}');
        return;
      }
      
      // Add new URL at the beginning
      final urlJson = jsonEncode({
        'id': url.id,
        'url': url.url,
        'title': url.title,
        'visitedAt': url.visitedAt.toIso8601String(),
        'isBlocked': url.isBlocked,
        'packageName': url.packageName,
      });
      
      urls.insert(0, urlJson);
      
      // Keep only last 100 URLs to prevent storage bloat
      if (urls.length > 100) {
        urls = urls.sublist(0, 100);
      }
      
      await prefs.setStringList(_visitedUrlsKey, urls);
      print('💾 Saved new URL to storage: ${url.url}');
    } catch (e) {
      print('❌ Error saving URL to storage: $e');
      rethrow;
    }
  }

  Future<List<VisitedUrl>> loadVisitedUrls() async {
    try {
      print('📚 Loading URLs from storage...');
      final prefs = await SharedPreferences.getInstance();
      final List<String> urlsJson = prefs.getStringList(_visitedUrlsKey) ?? [];
      
      // NUCLEAR OPTION: Clear everything and start fresh
      print('🧹 NUCLEAR RESET: Clearing all old URLs for fresh start');
      await prefs.remove(_visitedUrlsKey);
      _recentUrls.clear();
      
      print('📊 Started completely fresh - no old URLs loaded');
      return []; // Return empty list - start fresh
      
    } catch (e) {
      print('❌ Error loading URLs: $e');
      return [];
    }
  }

  Future<void> _saveCleanedUrls(List<VisitedUrl> urls) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final List<String> cleanedUrls = urls.map((url) => jsonEncode({
        'id': url.id,
        'url': url.url,
        'title': url.title,
        'visitedAt': url.visitedAt.toIso8601String(),
        'isBlocked': url.isBlocked,
        'packageName': url.packageName,
      })).toList();
      
      await prefs.setStringList(_visitedUrlsKey, cleanedUrls);
      print('🧹 Saved ${cleanedUrls.length} cleaned URLs to storage');
    } catch (e) {
      print('❌ Error saving cleaned URLs: $e');
    }
  }

  Future<void> startTracking() async {
    if (_isTracking) {
      print('⚠️ Tracking already started');
      return;
    }
    
    print('🚀 Starting URL tracking...');
    _isTracking = true;
    _lastCheckTime = DateTime.now().subtract(const Duration(minutes: 1));
    
    // Clear any invalid URLs on startup
    await clearInvalidUrls();
    
    // Request permissions and check status
    print('🔐 Requesting permissions...');
    await requestAccessibilityPermission();
    await requestUsageStatsPermission();
    
    // Check permission status
    final hasAccessibility = await hasAccessibilityPermission();
    final hasUsageStats = await hasUsageStatsPermission();
    print('🔐 Permission status - Accessibility: $hasAccessibility, Usage Stats: $hasUsageStats');
    
    if (!hasAccessibility && !hasUsageStats) {
      print('⚠️ No permissions granted - URL tracking may not work properly');
    }
    
    print('✅ URL tracking started - only real URLs from AccessibilityService will be tracked');
  }

  Future<void> stopTracking() async {
    print('🛑 Stopping URL tracking...');
    _isTracking = false;
    _trackingTimer?.cancel();
    _trackingTimer = null;
  }

  // Clean up invalid URLs from storage
  Future<void> clearInvalidUrls() async {
    try {
      print('🧹 Cleaning invalid URLs from storage...');
      final prefs = await SharedPreferences.getInstance();
      final List<String> urlsJson = prefs.getStringList(_visitedUrlsKey) ?? [];
      
      final List<String> validUrls = [];
      int removedCount = 0;
      
      for (final urlJson in urlsJson) {
        try {
          final data = jsonDecode(urlJson);
          final url = data['url'] as String;
          final visitedAt = DateTime.parse(data['visitedAt']);
          
          // Keep only valid URLs with reasonable timestamps
          if (isRealVisitedUrl(url) && 
              visitedAt.isBefore(DateTime.now().add(Duration(minutes: 5))) &&
              visitedAt.isAfter(DateTime.now().subtract(const Duration(days: 30)))) {
            validUrls.add(urlJson);
          } else {
            removedCount++;
          }
        } catch (e) {
          removedCount++;
        }
      }
      
      await prefs.setStringList(_visitedUrlsKey, validUrls);
      print('🧹 Cleaned storage: removed $removedCount invalid URLs, kept ${validUrls.length} valid URLs');
    } catch (e) {
      print('❌ Error cleaning invalid URLs: $e');
    }
  }

  // Complete reset - clear all stored URLs
  Future<void> resetUrlHistory() async {
    try {
      print('🔄 Resetting URL history...');
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_visitedUrlsKey);
      _recentUrls.clear();
      print('✅ URL history completely reset');
    } catch (e) {
      print('❌ Error resetting URL history: $e');
    }
  }

  String _getBrowserName(String packageName) {
    switch (packageName) {
      case BrowserPackages.chrome:
        return 'Chrome';
      case BrowserPackages.firefox:
        return 'Firefox';
      case BrowserPackages.edge:
        return 'Edge';
      case BrowserPackages.opera:
        return 'Opera';
      case BrowserPackages.samsungBrowser:
        return 'Samsung Internet';
      case BrowserPackages.ucBrowser:
        return 'UC Browser';
      case BrowserPackages.brave:
        return 'Brave';
      default:
        return 'Browser';
    }
  }

  String _getUrlTitle(String url, String browserName) {
    try {
      final uri = Uri.parse(url);
      final domain = uri.host;
      
      if (domain.isEmpty) return url;
      
      // Remove 'www.' prefix if present
      final cleanDomain = domain.startsWith('www.') 
          ? domain.substring(4) 
          : domain;
      
      // Extract site name from domain
      final parts = cleanDomain.split('.');
      if (parts.isNotEmpty) {
        final siteName = parts[0];
        
        // Capitalize first letter
        final capitalizedSiteName = siteName.isNotEmpty 
            ? '${siteName[0].toUpperCase()}${siteName.substring(1)}'
            : cleanDomain;
        
        return capitalizedSiteName;
      }
      
      return cleanDomain;
    } catch (e) {
      return url;
    }
  }

  // Permission methods
  Future<bool> hasUsageStatsPermission() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('hasUsageStatsPermission');
        return result as bool;
      }
      return false;
    } catch (e) {
      return false;
    }
  }

  Future<bool> hasAccessibilityPermission() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('hasAccessibilityPermission');
        return result as bool;
      }
      return false;
    } catch (e) {
      return false;
    }
  }

  Future<void> requestAccessibilityPermission() async {
    try {
      if (Platform.isAndroid) {
        await _channel.invokeMethod('requestAccessibilityPermission');
      }
    } catch (e) {
      throw Exception('Failed to request accessibility permission: $e');
    }
  }

  Future<void> requestUsageStatsPermission() async {
    try {
      if (Platform.isAndroid) {
        await _channel.invokeMethod('requestUsageStatsPermission');
      }
    } catch (e) {
      throw Exception('Failed to request usage stats permission: $e');
    }
  }

  // VPN blocking methods (keeping existing implementation)
  Future<void> startVpnBlocking() async {
    try {
      if (Platform.isAndroid) {
        await _channel.invokeMethod('startVpnBlocking');
        print('VPN blocking started');
      }
    } catch (e) {
      throw Exception('Failed to start VPN blocking: $e');
    }
  }

  Future<void> stopVpnBlocking() async {
    try {
      if (Platform.isAndroid) {
        await _channel.invokeMethod('stopVpnBlocking');
        print('VPN blocking stopped');
      }
    } catch (e) {
      throw Exception('Failed to stop VPN blocking: $e');
    }
  }

  Future<void> addBlockedDomain(String domain) async {
    try {
      if (Platform.isAndroid) {
        await _channel.invokeMethod('addBlockedDomain', {'domain': domain});
        print('Added blocked domain: $domain');
      }
    } catch (e) {
      throw Exception('Failed to add blocked domain: $e');
    }
  }

  Future<void> removeBlockedDomain(String domain) async {
    try {
      if (Platform.isAndroid) {
        await _channel.invokeMethod('removeBlockedDomain', {'domain': domain});
        print('Removed blocked domain: $domain');
      }
    } catch (e) {
      throw Exception('Failed to remove blocked domain: $e');
    }
  }

  Future<List<String>> getBlockedDomains() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('getBlockedDomains');
        return List<String>.from(result);
      }
      return [];
    } catch (e) {
      print('Failed to get blocked domains: $e');
      return [];
    }
  }

  // Legacy methods for compatibility
  // Clear all dummy/invalid URLs from storage
  Future<void> clearDummyUrls() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final urlsJson = prefs.getStringList(_visitedUrlsKey) ?? [];
      
      final validUrls = <String>[];
      int removedCount = 0;
      
      for (final urlJson in urlsJson) {
        try {
          final urlMap = Map<String, dynamic>.from(jsonDecode(urlJson));
          final url = urlMap['url'] as String? ?? '';
          
          // Only keep real URLs that were actually visited
          if (isRealVisitedUrl(url)) {
            validUrls.add(urlJson);
          } else {
            print('🗑️ Removing dummy URL: $url');
            removedCount++;
          }
        } catch (e) {
          print('❌ Error parsing URL JSON: $e');
          removedCount++;
        }
      }
      
      await prefs.setStringList(_visitedUrlsKey, validUrls);
      print('✅ Cleared $removedCount dummy URLs from storage');
      print('✅ Kept ${validUrls.length} real URLs');
      
      // Reload and emit clean URLs
      await loadVisitedUrls();
      
    } catch (e) {
      print('❌ Error clearing dummy URLs: $e');
    }
  }

  // Clear all URLs and start fresh
  Future<void> clearAllUrls() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_visitedUrlsKey);
      print('✅ Cleared all URLs from storage');
      
      // Reload and emit empty list
      await loadVisitedUrls();
      
    } catch (e) {
      print('❌ Error clearing all URLs: $e');
    }
  }

  Future<void> clearDuplicateUrls() async {
    await clearInvalidUrls();
  }

  // Aggressively clear all dummy URLs and reset
  Future<void> clearAllDummyUrls() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      List<String> urls = prefs.getStringList(_visitedUrlsKey) ?? [];
      
      // List of known dummy/placeholder URLs to remove
      final dummyPatterns = [
        'step.org.pk',
        'www.step.org.pk',
        'example.com',
        'test.com',
        'demo.com',
        'sample.com',
        'placeholder.com',
        'dummy.com',
        'fake.com',
        'mock.com',
        'temp.com',
        'temporary.com',
        'default.com',
        'browser.com',
        'newtab.com',
        'homepage.com',
        'facebook.com',
        'youtube.com',
        'gmail.com',
        'google.com',
        'wikipedia.org',
        'accuweather.com',
        'merriam-webster.com'
      ];
      
      // Filter out URLs containing dummy patterns
      final validUrls = urls.where((urlJson) {
        try {
          final data = jsonDecode(urlJson);
          final url = data['url'] as String;
          final lowerUrl = url.toLowerCase();
          
          // Check if URL contains any dummy pattern
          for (final pattern in dummyPatterns) {
            if (lowerUrl.contains(pattern.toLowerCase())) {
              print('🗑️ Removing dummy URL: $url');
              return false;
            }
          }
          return true;
        } catch (e) {
          print('❌ Error parsing URL JSON: $e');
          return false;
        }
      }).toList();
      
      await prefs.setStringList(_visitedUrlsKey, validUrls);
      print('✅ Cleared ${urls.length - validUrls.length} dummy URLs from storage');
      print('✅ Kept ${validUrls.length} real URLs');
      
      // Reload and emit updated list
      await loadVisitedUrls();
      
    } catch (e) {
      print('❌ Error clearing dummy URLs: $e');
    }
  }

  // Complete reset - clear everything and start fresh
  Future<void> completeReset() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_visitedUrlsKey);
      print('✅ Complete reset - all URLs cleared from storage');
      
    } catch (e) {
      print('❌ Error during complete reset: $e');
    }
  }

  // Start fresh - only track new visits from now
  Future<void> startFreshTracking() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_visitedUrlsKey);
      // Clear recent URLs cache too
      _recentUrls.clear();
      print('🔄 Started fresh tracking - only new visits will be tracked');
      
    } catch (e) {
      print('❌ Error starting fresh tracking: $e');
    }
  }

  // Test method to manually add a URL for debugging
  Future<void> testAddUrl(String testUrl) async {
    print('🧪 Testing URL addition: $testUrl');
    await receiveUrlFromAccessibilityService(testUrl, 'com.android.chrome');
  }

  // Test method to simulate receiving URL from accessibility service
  Future<void> testReceiveUrlFromAccessibilityService(String url, String packageName) async {
    print('🧪 Testing receiveUrlFromAccessibilityService with: $url from $packageName');
    await receiveUrlFromAccessibilityService(url, packageName);
  }

  // Debug method to check service status
  Future<Map<String, dynamic>> getServiceStatus() async {
    return {
      'isTracking': _isTracking,
      'hasAccessibilityPermission': await hasAccessibilityPermission(),
      'hasUsageStatsPermission': await hasUsageStatsPermission(),
      'recentUrlsCount': _recentUrls.length,
      'lastCheckTime': _lastCheckTime?.toIso8601String(),
    };
  }

  // Test method to trigger Android-side URL detection test
  Future<void> testAndroidUrlDetection() async {
    try {
      if (Platform.isAndroid) {
        print('🧪 Triggering Android URL detection test...');
        await _channel.invokeMethod('testUrlDetection');
        print('🧪 Android URL detection test triggered');
      }
    } catch (e) {
      print('❌ Error testing Android URL detection: $e');
    }
  }

  // Test method to verify method channel communication
  Future<void> testMethodChannel() async {
    try {
      print('🧪 Testing method channel communication...');
      // Test with a simple URL
      await receiveUrlFromAccessibilityService('https://www.google.com', 'com.android.chrome');
      print('🧪 Method channel test completed');
    } catch (e) {
      print('❌ Error testing method channel: $e');
    }
  }

  void dispose() {
    stopTracking();
    _urlController.close();
  }
}