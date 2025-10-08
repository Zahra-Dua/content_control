import 'package:flutter/material.dart';
// import 'package:firebase_core/firebase_core.dart';
import 'app.dart';
import 'features/app_limits/data/datasources/usage_stats_service.dart';
// import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize Firebase (temporarily disabled)
  // await Firebase.initializeApp(
  //   options: DefaultFirebaseOptions.currentPlatform,
  // );
  
  // Start usage stats monitoring for app restrictions
  try {
    final usageStatsService = UsageStatsService();
    await usageStatsService.startMonitoring();
    print('📊 Usage stats monitoring started');
  } catch (e) {
    print('❌ Failed to start usage stats monitoring: $e');
  }
  
  runApp(const ContentControlApp());
}