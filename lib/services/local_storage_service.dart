import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:content_control/features/url_tracking/models/visited_url.dart';

class LocalStorageService {
  static const String _visitedUrlsKey = 'visited_urls';

  Future<void> addVisitedUrl(VisitedUrl url) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final List<String> urlsJson = prefs.getStringList(_visitedUrlsKey) ?? [];
      
      // Add new URL to the beginning of the list
      urlsJson.insert(0, jsonEncode(url.toJson()));
      
      // Keep only the last 100 URLs to prevent storage bloat
      if (urlsJson.length > 100) {
        urlsJson.removeRange(100, urlsJson.length);
      }
      
      await prefs.setStringList(_visitedUrlsKey, urlsJson);
    } catch (e) {
      throw Exception('Failed to add visited URL: $e');
    }
  }

  Future<List<VisitedUrl>> getVisitedUrls() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final List<String> urlsJson = prefs.getStringList(_visitedUrlsKey) ?? [];
      
      return urlsJson
          .map((json) => VisitedUrl.fromJson(jsonDecode(json)))
          .toList();
    } catch (e) {
      throw Exception('Failed to get visited URLs: $e');
    }
  }

  Future<void> updateUrlBlockStatus(String urlId, bool isBlocked) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final List<String> urlsJson = prefs.getStringList(_visitedUrlsKey) ?? [];
      
      final updatedUrlsJson = urlsJson.map((json) {
        final urlData = jsonDecode(json);
        if (urlData['id'] == urlId) {
          urlData['isBlocked'] = isBlocked;
        }
        return jsonEncode(urlData);
      }).toList();
      
      await prefs.setStringList(_visitedUrlsKey, updatedUrlsJson);
    } catch (e) {
      throw Exception('Failed to update URL block status: $e');
    }
  }

  Future<void> deleteVisitedUrl(String urlId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final List<String> urlsJson = prefs.getStringList(_visitedUrlsKey) ?? [];
      
      final updatedUrlsJson = urlsJson.where((json) {
        final urlData = jsonDecode(json);
        return urlData['id'] != urlId;
      }).toList();
      
      await prefs.setStringList(_visitedUrlsKey, updatedUrlsJson);
    } catch (e) {
      throw Exception('Failed to delete visited URL: $e');
    }
  }

  Stream<List<VisitedUrl>> getVisitedUrlsStream() async* {
    while (true) {
      yield await getVisitedUrls();
      await Future.delayed(const Duration(seconds: 5));
    }
  }

  Future<List<VisitedUrl>> getBlockedUrls() async {
    try {
      final urls = await getVisitedUrls();
      return urls.where((url) => url.isBlocked).toList();
    } catch (e) {
      throw Exception('Failed to get blocked URLs: $e');
    }
  }

  Future<List<VisitedUrl>> getUrlsByDateRange(
    DateTime startDate,
    DateTime endDate,
  ) async {
    try {
      final urls = await getVisitedUrls();
      return urls.where((url) {
        return url.visitedAt.isAfter(startDate) && url.visitedAt.isBefore(endDate);
      }).toList();
    } catch (e) {
      throw Exception('Failed to get URLs by date range: $e');
    }
  }
}
