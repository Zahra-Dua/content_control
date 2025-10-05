// Firebase service is temporarily disabled
// Uncomment when Firebase is enabled in pubspec.yaml

/*
import 'dart:convert';
import '../features/url_tracking/models/visited_url.dart';

class FirebaseService {
  static final FirebaseService _instance = FirebaseService._internal();
  factory FirebaseService() => _instance;
  FirebaseService._internal();

  late DatabaseReference _database;
  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;
    
    _database = FirebaseDatabase.instance.ref();
    _initialized = true;
    print('Firebase Realtime Database initialized');
  }

  // Save URL to Firebase
  Future<void> saveUrl(VisitedUrl url) async {
    try {
      await initialize();
      
      final urlData = {
        'id': url.id,
        'url': url.url,
        'title': url.title,
        'visitedAt': url.visitedAt.toIso8601String(),
        'isBlocked': url.isBlocked,
        'packageName': url.packageName,
        'timestamp': ServerValue.timestamp,
      };

      await _database.child('visited_urls').child(url.id).set(urlData);
      print('URL saved to Firebase: ${url.url}');
    } catch (e) {
      print('Error saving URL to Firebase: $e');
    }
  }

  // Load URLs from Firebase
  Future<List<VisitedUrl>> loadUrls() async {
    try {
      await initialize();
      
      final snapshot = await _database.child('visited_urls').get();
      if (!snapshot.exists) {
        print('No URLs found in Firebase');
        return [];
      }

      final List<VisitedUrl> urls = [];
      final data = snapshot.value as Map<dynamic, dynamic>;
      
      for (final entry in data.entries) {
        try {
          final urlData = entry.value as Map<dynamic, dynamic>;
          final url = VisitedUrl(
            id: urlData['id'] ?? entry.key,
            url: urlData['url'] ?? '',
            title: urlData['title'] ?? '',
            visitedAt: DateTime.parse(urlData['visitedAt'] ?? DateTime.now().toIso8601String()),
            isBlocked: urlData['isBlocked'] ?? false,
            packageName: urlData['packageName'] ?? '',
          );
          
          // Filter out fake URLs
          if (url.url.isNotEmpty && 
              url.url != 'Browser Activity Detected' && 
              !url.url.contains('Browser Activity') &&
              !url.url.contains('Activity Detected')) {
            urls.add(url);
          }
        } catch (e) {
          print('Error parsing URL data: $e');
        }
      }

      // Sort by visit time (newest first)
      urls.sort((a, b) => b.visitedAt.compareTo(a.visitedAt));
      
      print('Loaded ${urls.length} URLs from Firebase');
      return urls;
    } catch (e) {
      print('Error loading URLs from Firebase: $e');
      return [];
    }
  }

  // Update URL in Firebase
  Future<void> updateUrl(VisitedUrl url) async {
    try {
      await initialize();
      
      final urlData = {
        'id': url.id,
        'url': url.url,
        'title': url.title,
        'visitedAt': url.visitedAt.toIso8601String(),
        'isBlocked': url.isBlocked,
        'packageName': url.packageName,
        'lastUpdated': ServerValue.timestamp,
      };

      await _database.child('visited_urls').child(url.id).update(urlData);
      print('URL updated in Firebase: ${url.url}');
    } catch (e) {
      print('Error updating URL in Firebase: $e');
    }
  }

  // Delete URL from Firebase
  Future<void> deleteUrl(String urlId) async {
    try {
      await initialize();
      
      await _database.child('visited_urls').child(urlId).remove();
      print('URL deleted from Firebase: $urlId');
    } catch (e) {
      print('Error deleting URL from Firebase: $e');
    }
  }

  // Clear all URLs from Firebase
  Future<void> clearAllUrls() async {
    try {
      await initialize();
      
      await _database.child('visited_urls').remove();
      print('All URLs cleared from Firebase');
    } catch (e) {
      print('Error clearing URLs from Firebase: $e');
    }
  }

  // Save blocked domains to Firebase
  Future<void> saveBlockedDomains(List<String> domains) async {
    try {
      await initialize();
      
      await _database.child('blocked_domains').set(domains);
      print('Blocked domains saved to Firebase: $domains');
    } catch (e) {
      print('Error saving blocked domains to Firebase: $e');
    }
  }

  // Load blocked domains from Firebase
  Future<List<String>> loadBlockedDomains() async {
    try {
      await initialize();
      
      final snapshot = await _database.child('blocked_domains').get();
      if (!snapshot.exists) {
        return [];
      }

      final domains = List<String>.from(snapshot.value as List);
      print('Loaded ${domains.length} blocked domains from Firebase');
      return domains;
    } catch (e) {
      print('Error loading blocked domains from Firebase: $e');
      return [];
    }
  }

  // Listen to real-time URL updates
  Stream<List<VisitedUrl>> listenToUrls() {
    return _database.child('visited_urls').onValue.map((event) {
      if (!event.snapshot.exists) {
        return <VisitedUrl>[];
      }

      final List<VisitedUrl> urls = [];
      final data = event.snapshot.value as Map<dynamic, dynamic>;
      
      for (final entry in data.entries) {
        try {
          final urlData = entry.value as Map<dynamic, dynamic>;
          final url = VisitedUrl(
            id: urlData['id'] ?? entry.key,
            url: urlData['url'] ?? '',
            title: urlData['title'] ?? '',
            visitedAt: DateTime.parse(urlData['visitedAt'] ?? DateTime.now().toIso8601String()),
            isBlocked: urlData['isBlocked'] ?? false,
            packageName: urlData['packageName'] ?? '',
          );
          
          // Filter out fake URLs
          if (url.url.isNotEmpty && 
              url.url != 'Browser Activity Detected' && 
              !url.url.contains('Browser Activity') &&
              !url.url.contains('Activity Detected')) {
            urls.add(url);
          }
        } catch (e) {
          print('Error parsing URL data: $e');
        }
      }

      // Sort by visit time (newest first)
      urls.sort((a, b) => b.visitedAt.compareTo(a.visitedAt));
      
      return urls;
    });
  }

  // Listen to real-time blocked domains updates
  Stream<List<String>> listenToBlockedDomains() {
    return _database.child('blocked_domains').onValue.map((event) {
      if (!event.snapshot.exists) {
        return <String>[];
      }

      final domains = List<String>.from(event.snapshot.value as List);
      return domains;
    });
  }
}
*/
