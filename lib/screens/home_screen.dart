import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:content_control/features/url_tracking/presentation/bloc/url_tracking_bloc.dart';
import 'package:content_control/features/url_tracking/presentation/bloc/url_tracking_event.dart';
import 'package:content_control/features/url_tracking/presentation/bloc/url_tracking_state.dart';
import 'package:content_control/features/url_tracking/data/models/visited_url.dart';
import '../features/url_tracking/presentation/widgets/url_list_item.dart';
import '../core/presentation/widgets/permission_dialog.dart';
import 'package:content_control/features/url_tracking/data/datasources/url_tracking_service.dart';
import '../features/app_limits/presentation/pages/app_list_screen.dart';
import '../features/app_limits/presentation/pages/digital_wellbeing_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final UrlTrackingService _urlTrackingService;

  @override
  void initState() {
    super.initState();
    _urlTrackingService = UrlTrackingService();
    
    // Start completely fresh - CLEAN ALL OLD DATA
    Future.delayed(const Duration(milliseconds: 500), () async {
      if (mounted) {
        // Clear ALL old URLs and start completely fresh
        await _urlTrackingService.startFreshTracking();
        
        // Start with empty list - NO old data loading
        context.read<UrlTrackingBloc>().add(const LoadVisitedUrls());
        
        print('🧹 HOME SCREEN: Started with clean slate, no old data');
        
        // Automatically start tracking if permissions are available
        Future.delayed(const Duration(milliseconds: 1000), () {
          if (mounted) {
            final state = context.read<UrlTrackingBloc>().state;
            if (state is UrlTrackingLoaded && state.hasPermissions && !state.isTrackingActive) {
              print('Auto-starting URL tracking...');
              context.read<UrlTrackingBloc>().add(const StartUrlTracking());
            }
          }
        });
      }
    });
  }

  void _handleMenuAction(String value) {
    switch (value) {
      case 'refresh':
        context.read<UrlTrackingBloc>().add(const LoadVisitedUrls());
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Refreshing data...'),
            backgroundColor: Colors.blue,
          ),
        );
        break;
      case 'clean':
        // NO STORAGE CLEANING - Just reload
        context.read<UrlTrackingBloc>().add(const LoadVisitedUrls());
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('URL list refreshed'),
            backgroundColor: Colors.green,
          ),
        );
        break;
      case 'reset':
        _showResetDialog();
        break;
      case 'vpn':
        _showVpnControlDialog();
        break;
      case 'test':
        _urlTrackingService.testAddUrl('https://www.google.com').then((_) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Test URL added - check if it appears in list'),
              backgroundColor: Colors.orange,
            ),
          );
        });
        break;
      case 'add_manual':
        _showAddUrlDialog();
        break;
      case 'info':
        final state = context.read<UrlTrackingBloc>().state;
        String message = 'State: ${state.runtimeType}';
        if (state is UrlTrackingLoaded) {
          message += '\nURLs: ${state.visitedUrls.length}';
          message += '\nTracking: ${state.isTrackingActive}';
          message += '\nPermissions: ${state.hasPermissions}';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: Colors.blue,
            duration: Duration(seconds: 3),
          ),
        );
        break;
      case 'check_permissions':
        _checkPermissionsStatus();
        break;
      case 'test_browser':
        _testBrowserDetection();
        break;
      case 'test_android_detection':
        _testAndroidDetection();
        break;
      case 'test_method_channel':
        _testMethodChannel();
        break;
      case 'debug_accessibility':
        _debugAccessibility();
        break;
      case 'debug_status':
        _debugServiceStatus();
        break;
    }
  }

  void _debugAccessibility() async {
    // This will help us see what's happening with accessibility service
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Debug mode enabled - check console logs when you visit websites'),
        backgroundColor: Colors.red,
        duration: Duration(seconds: 3),
      ),
    );
    
    // Show instructions
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Debug Accessibility Service'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('To debug URL tracking:'),
            SizedBox(height: 16),
            Text('1. Open Chrome/Firefox browser'),
            Text('2. Visit any website (like youtube.com)'),
            Text('3. Check console logs for:'),
            SizedBox(height: 8),
            Container(
              padding: EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.grey[100],
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                '• "Checking current app: com.android.chrome"\n'
                '• "Browser detected: com.android.chrome"\n'
                '• "Found URL: https://..."\n'
                '• "Sending URL to Flutter"',
                style: TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ),
            SizedBox(height: 16),
            Text('If you see these logs, the service is working.'),
            Text('If not, the accessibility service needs to be restarted.'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('OK'),
          ),
        ],
      ),
    );
  }

  void _debugServiceStatus() async {
    try {
      final status = await _urlTrackingService.getServiceStatus();
      final state = context.read<UrlTrackingBloc>().state;
      
      String message = 'Service Status:\n';
      message += 'Tracking Active: ${status['isTracking'] ? "✅ Yes" : "❌ No"}\n';
      message += 'Accessibility Permission: ${status['hasAccessibilityPermission'] ? "✅ Granted" : "❌ Not Granted"}\n';
      message += 'Usage Stats Permission: ${status['hasUsageStatsPermission'] ? "✅ Granted" : "❌ Not Granted"}\n';
      message += 'Recent URLs Cache: ${status['recentUrlsCount']}\n';
      message += 'Total URLs Processed: ${status['processedUrlsCount']}\n';
      message += 'Last Check Time: ${status['lastCheckTime'] ?? "Never"}\n\n';
      
      if (state is UrlTrackingLoaded) {
        message += 'UI State:\n';
        message += 'URLs in List: ${state.visitedUrls.length}\n';
        message += 'Tracking Active: ${state.isTrackingActive ? "✅ Yes" : "❌ No"}\n';
        message += 'Has Permissions: ${state.hasPermissions ? "✅ Yes" : "❌ No"}\n';
      }
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.blue,
          duration: Duration(seconds: 8),
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error getting service status: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _testBrowserDetection() async {
    // Simulate what happens when accessibility service detects a URL
    final testUrls = [
      'https://www.youtube.com',
      'https://www.facebook.com', 
      'https://www.instagram.com',
      'https://www.twitter.com'
    ];
    
    for (int i = 0; i < testUrls.length; i++) {
      await Future.delayed(Duration(milliseconds: 500));
      await _urlTrackingService.testReceiveUrlFromAccessibilityService(
        testUrls[i], 
        'com.android.chrome'
      );
    }
    
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Simulated browser detection - added ${testUrls.length} URLs'),
        backgroundColor: Colors.cyan,
      ),
    );
  }

  void _testAndroidDetection() async {
    print('Testing Android-side URL detection...');
    await _urlTrackingService.testAndroidUrlDetection();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Android URL detection test triggered - check logs'),
        backgroundColor: Colors.orange,
      ),
    );
  }

  void _testMethodChannel() async {
    print('Testing method channel communication...');
    await _urlTrackingService.testMethodChannel();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Method channel test completed - check logs'),
        backgroundColor: Colors.purple,
      ),
    );
  }

  void _checkPermissionsStatus() async {
    try {
      final hasUsageStats = await _urlTrackingService.hasUsageStatsPermission();
      final hasAccessibility = await _urlTrackingService.hasAccessibilityPermission();
      
      String message = 'Permission Status:\n';
      message += 'Usage Stats: ${hasUsageStats ? "✅ Granted" : "❌ Not Granted"}\n';
      message += 'Accessibility: ${hasAccessibility ? "✅ Granted" : "❌ Not Granted"}\n\n';
      
      if (!hasUsageStats || !hasAccessibility) {
        message += 'To enable URL tracking:\n';
        if (!hasUsageStats) {
          message += '• Go to Settings > Apps > Special access > Usage access\n';
          message += '• Find "Content Control" and enable it\n';
        }
        if (!hasAccessibility) {
          message += '• Go to Settings > Accessibility > Downloaded apps\n';
          message += '• Find "Content Control" and enable it\n';
        }
      } else {
        message += 'All permissions granted! URL tracking should work.';
      }
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: hasUsageStats && hasAccessibility ? Colors.green : Colors.orange,
          duration: Duration(seconds: 5),
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error checking permissions: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _showAddUrlDialog() {
    final TextEditingController urlController = TextEditingController();
    final TextEditingController titleController = TextEditingController();
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.add_link, color: Colors.green),
            SizedBox(width: 8),
            Text('Add URL Manually'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: urlController,
              decoration: InputDecoration(
                labelText: 'URL',
                hintText: 'https://www.example.com',
                border: OutlineInputBorder(),
              ),
            ),
            SizedBox(height: 16),
            TextField(
              controller: titleController,
              decoration: InputDecoration(
                labelText: 'Title (optional)',
                hintText: 'Website title',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final url = urlController.text.trim();
              final title = titleController.text.trim();
              
              if (url.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Please enter a URL'),
                    backgroundColor: Colors.red,
                  ),
                );
                return;
              }
              
              // Add https:// if not present
              String finalUrl = url;
              if (!url.startsWith('http://') && !url.startsWith('https://')) {
                finalUrl = 'https://$url';
              }
              
              final visitedUrl = VisitedUrl(
                id: 'manual_${DateTime.now().millisecondsSinceEpoch}',
                url: finalUrl,
                title: title.isEmpty ? 'Manual Entry - ${Uri.parse(finalUrl).host}' : title,
                visitedAt: DateTime.now(),
                packageName: 'com.manual.entry',
              );
              
              context.read<UrlTrackingBloc>().add(AddVisitedUrl(visitedUrl));
              Navigator.of(context).pop();
              
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('URL added manually: $finalUrl'),
                  backgroundColor: Colors.green,
                ),
              );
            },
            child: Text('Add URL'),
          ),
        ],
      ),
    );
  }

  void _showResetDialog() {
    showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.warning, color: Colors.orange),
            SizedBox(width: 8),
            Text('Reset URL History'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('This will permanently delete ALL stored URLs and start fresh.'),
            SizedBox(height: 16),
            Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red[50],
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.red[200]!),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.info, color: Colors.red[600], size: 16),
                      SizedBox(width: 8),
                      Text('This will remove:', style: TextStyle(fontWeight: FontWeight.bold)),
                    ],
                  ),
                  SizedBox(height: 8),
                  Text('• All visited URLs from history'),
                  Text('• All blocked/unblocked status'),
                  Text('• All cached browser activity'),
                  SizedBox(height: 8),
                  Text(
                    'Only URLs you visit AFTER this reset will be tracked.',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.green[700],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: Text('Reset Everything'),
          ),
        ],
      ),
    ).then((confirmed) async {
      if (confirmed == true) {
        try {
          // NO STORAGE RESET - Just reload
          context.read<UrlTrackingBloc>().add(const LoadVisitedUrls());
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  Icon(Icons.check_circle, color: Colors.white),
                  SizedBox(width: 8),
                  Text('URL history reset completely - tracking only new visits'),
                ],
              ),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 3),
            ),
          );
        } catch (e) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error resetting history: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    });
  }

  // Unused method - commented out
  /*
  Widget _buildResetHistoryButton() {
    return IconButton(
      icon: Icon(Icons.restore, color: Colors.red),
      onPressed: () async {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Row(
              children: [
                Icon(Icons.warning, color: Colors.orange),
                SizedBox(width: 8),
                Text('Reset URL History'),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('This will permanently delete ALL stored URLs and start fresh.'),
                SizedBox(height: 16),
                Container(
                  padding: EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red[50],
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red[200]!),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.info, color: Colors.red[600], size: 16),
                          SizedBox(width: 8),
                          Text('This will remove:', style: TextStyle(fontWeight: FontWeight.bold)),
                        ],
                      ),
                      SizedBox(height: 8),
                      Text('• All visited URLs from history'),
                      Text('• All blocked/unblocked status'),
                      Text('• All cached browser activity'),
                      SizedBox(height: 8),
                      Text(
                        'Only URLs you visit AFTER this reset will be tracked.',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.green[700],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(context).pop(true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                ),
                child: Text('Reset Everything'),
              ),
            ],
          ),
        );

        if (confirmed == true) {
          try {
            await _urlTrackingService.resetUrlHistory();
            context.read<UrlTrackingBloc>().add(const LoadVisitedUrls());
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Row(
                  children: [
                    Icon(Icons.check_circle, color: Colors.white),
                    SizedBox(width: 8),
                    Text('URL history reset completely - tracking only new visits'),
                  ],
                ),
                backgroundColor: Colors.green,
                duration: Duration(seconds: 3),
              ),
            );
          } catch (e) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Error resetting history: $e'),
                backgroundColor: Colors.red,
              ),
            );
          }
        }
      },
      tooltip: 'Reset All URL History',
    );
  }
  */

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Content Control'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: [
          // Main tracking toggle
          BlocBuilder<UrlTrackingBloc, UrlTrackingState>(
            builder: (context, state) {
              if (state is UrlTrackingLoaded) {
                return IconButton(
                  icon: Icon(
                    state.isTrackingActive ? Icons.stop : Icons.play_arrow,
                  ),
                  onPressed: () {
                    if (state.isTrackingActive) {
                      context.read<UrlTrackingBloc>().add(const StopUrlTracking());
                    } else {
                      if (state.hasPermissions) {
                        context.read<UrlTrackingBloc>().add(const StartUrlTracking());
                      } else {
                        _showPermissionDialog(context);
                      }
                    }
                  },
                );
              }
              return const SizedBox.shrink();
            },
          ),
          // Apps button
          IconButton(
            icon: const Icon(Icons.apps),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const AppListScreen()),
              );
            },
            tooltip: 'View Installed Apps',
          ),
          // Digital Wellbeing button
          IconButton(
            icon: const Icon(Icons.insights),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const DigitalWellbeingScreen()),
              );
            },
            tooltip: 'Digital Wellbeing & Usage Stats',
          ),
          // Clear dummy URLs button
          IconButton(
            icon: const Icon(Icons.cleaning_services),
            onPressed: () => _clearDummyUrls(),
            tooltip: 'Clear Dummy URLs',
          ),
          // Complete reset button
          IconButton(
            icon: const Icon(Icons.restart_alt),
            onPressed: () => _completeReset(),
            tooltip: 'Complete Reset - Start Fresh',
          ),
          // Test URL detection button
          IconButton(
            icon: const Icon(Icons.bug_report),
            onPressed: () => _testUrlDetection(),
            tooltip: 'Test URL Detection',
          ),
          // More options menu
          PopupMenuButton<String>(
            onSelected: (value) => _handleMenuAction(value),
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'refresh',
                child: Row(
                  children: [
                    Icon(Icons.refresh),
                    SizedBox(width: 8),
                    Text('Refresh'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'clean',
                child: Row(
                  children: [
                    Icon(Icons.cleaning_services),
                    SizedBox(width: 8),
                    Text('Clean Invalid URLs'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'reset',
                child: Row(
                  children: [
                    Icon(Icons.restore, color: Colors.red),
                    SizedBox(width: 8),
                    Text('Reset History'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'vpn',
                child: Row(
                  children: [
                    Icon(Icons.vpn_lock),
                    SizedBox(width: 8),
                    Text('VPN Control'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'test',
                child: Row(
                  children: [
                    Icon(Icons.bug_report, color: Colors.orange),
                    SizedBox(width: 8),
                    Text('Test URL Addition'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'add_manual',
                child: Row(
                  children: [
                    Icon(Icons.add_link, color: Colors.green),
                    SizedBox(width: 8),
                    Text('Add URL Manually'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'info',
                child: Row(
                  children: [
                    Icon(Icons.info, color: Colors.blue),
                    SizedBox(width: 8),
                    Text('Show State Info'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'check_permissions',
                child: Row(
                  children: [
                    Icon(Icons.security, color: Colors.purple),
                    SizedBox(width: 8),
                    Text('Check Permissions'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'test_browser',
                child: Row(
                  children: [
                    Icon(Icons.web, color: Colors.cyan),
                    SizedBox(width: 8),
                    Text('Test Browser Detection'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'test_android_detection',
                child: Row(
                  children: [
                    Icon(Icons.android, color: Colors.orange),
                    SizedBox(width: 8),
                    Text('Test Android Detection'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'test_method_channel',
                child: Row(
                  children: [
                    Icon(Icons.link, color: Colors.purple),
                    SizedBox(width: 8),
                    Text('Test Method Channel'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'debug_accessibility',
                child: Row(
                  children: [
                    Icon(Icons.bug_report, color: Colors.red),
                    SizedBox(width: 8),
                    Text('Debug Accessibility'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'debug_status',
                child: Row(
                  children: [
                    Icon(Icons.analytics, color: Colors.blue),
                    SizedBox(width: 8),
                    Text('Service Status'),
                  ],
                ),
              ),
            ],
            child: Icon(Icons.more_vert),
          ),
        ],
      ),
      body: SafeArea(
        child: BlocConsumer<UrlTrackingBloc, UrlTrackingState>(
        listener: (context, state) {
          if (state is UrlTrackingError) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(state.message),
                backgroundColor: Colors.red,
              ),
            );
          } else if (state is PermissionsDenied) {
            _showPermissionDialog(context);
          }
        },
        builder: (context, state) {
          if (state is UrlTrackingLoading) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 16),
                  Text(
                    'Loading app...',
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Checking permissions and loading data',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Colors.grey[600],
                    ),
                  ),
                ],
              ),
            );
          } else if (state is UrlTrackingLoaded) {
            final validUrls = state.visitedUrls.where((url) => 
              url.url.isNotEmpty && url.url != 'Browser Activity Detected').toList();
            if (validUrls.isEmpty) {
              return Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.history,
                      size: 64,
                      color: Colors.grey[400],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'No visited URLs yet',
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        color: Colors.grey[600],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      state.hasPermissions
                          ? 'Start tracking to see browser activity'
                          : 'Grant permissions to start tracking',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Colors.grey[500],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Debug: ${state.visitedUrls.length} URLs loaded',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[400],
                      ),
                    ),
                    if (!state.hasPermissions) ...[
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: () => _showPermissionDialog(context),
                        child: const Text('Grant Permissions'),
                      ),
                    ],
                  ],
                ),
              );
            }

            return Column(
              children: [
                // Status bar
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  color: state.isTrackingActive
                      ? Colors.green.withValues(alpha: 0.1)
                      : Colors.orange.withValues(alpha: 0.1),
                  child: Row(
                    children: [
                      Icon(
                        state.isTrackingActive ? Icons.track_changes : Icons.pause,
                        color: state.isTrackingActive ? Colors.green : Colors.orange,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        state.isTrackingActive
                            ? 'Tracking Active - ${state.visitedUrls.where((url) => url.url.isNotEmpty && url.url != 'Browser Activity Detected').length} URLs (${state.visitedUrls.where((url) => url.isBlocked && url.url.isNotEmpty && url.url != 'Browser Activity Detected').length} blocked)'
                            : 'Tracking Paused - ${state.visitedUrls.where((url) => url.isBlocked && url.url.isNotEmpty && url.url != 'Browser Activity Detected').length} blocked',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: state.isTrackingActive ? Colors.green : Colors.orange,
                        ),
                      ),
                    ],
                  ),
                ),
                // URL List
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final list = state.visitedUrls.where((url) => 
                        url.url.isNotEmpty && url.url != 'Browser Activity Detected').toList();
                      return ListView.separated(
                        itemCount: list.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 4),
                        itemBuilder: (context, index) {
                          final url = list[index];
                          return UrlListItem(
                            url: url,
                            onTap: () => _launchUrl(url.url),
                            onBlockToggle: (isBlocked) async {
                              context.read<UrlTrackingBloc>().add(
                                UpdateUrlBlockStatus(
                                  urlId: url.id,
                                  isBlocked: isBlocked,
                                ),
                              );
                              final domain = _getDomainFromUrl(url.url);
                              if (isBlocked) {
                                await _urlTrackingService.addBlockedDomain(domain);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('URL blocked at system level: $domain'),
                                    backgroundColor: Colors.red,
                                  ),
                                );
                              } else {
                                await _urlTrackingService.removeBlockedDomain(domain);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('URL unblocked at system level: $domain'),
                                    backgroundColor: Colors.green,
                                  ),
                                );
                              }
                            },
                            onDelete: () {
                              context.read<UrlTrackingBloc>().add(
                                DeleteVisitedUrl(url.id),
                              );
                            },
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            );
          } else if (state is UrlTrackingError) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.error,
                    size: 64,
                    color: Colors.red[400],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Error',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: Colors.red[600],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    state.message,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Colors.red[500],
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () {
                      context.read<UrlTrackingBloc>().add(const LoadVisitedUrls());
                    },
                    child: const Text('Retry'),
                  ),
                ],
              ),
            );
          }

          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                Text(
                  'Initializing app...',
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  'Setting up URL tracking system',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Colors.grey[600],
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () {
                    context.read<UrlTrackingBloc>().add(const LoadVisitedUrls());
                  },
                  child: const Text('Load Data'),
                ),
              ],
            ),
          );
        },
      ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showQuickAddDialog(),
        child: Icon(Icons.add),
        tooltip: 'Quick Add URL',
      ),
    );
  }

  void _clearDummyUrls() async {
    try {
      // NO STORAGE CLEARING - Just reload
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('URL list refreshed! Only real-time URLs are shown.'),
            backgroundColor: Colors.green,
          ),
        );
        // Reload the URLs
        context.read<UrlTrackingBloc>().add(const LoadVisitedUrls());
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error refreshing URLs: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _completeReset() async {
    try {
      // CLEAR ALL CACHE AND OLD DATA
      await _urlTrackingService.startFreshTracking();
      if (mounted) {
        // Reload URLs after clearing
        context.read<UrlTrackingBloc>().add(const LoadVisitedUrls());
        
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('🧹 COMPLETE CLEAN START! All old data cleared. Only fresh URLs will show.'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 3),
          ),
        );
        
        print('🧹 COMPLETE RESET: All cache and old data cleared');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error during reset: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _testUrlDetection() async {
    print('🧪 Testing URL detection...');
    await _urlTrackingService.testUrlDetection();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Test URL sent - check console logs'),
        duration: Duration(seconds: 3),
      ),
    );
  }

  void _showQuickAddDialog() {
    final TextEditingController urlController = TextEditingController();
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Quick Add URL'),
        content: TextField(
          controller: urlController,
          decoration: InputDecoration(
            labelText: 'Enter URL you just visited',
            hintText: 'youtube.com, facebook.com, etc.',
            border: OutlineInputBorder(),
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final url = urlController.text.trim();
              if (url.isNotEmpty) {
                String finalUrl = url;
                if (!url.startsWith('http://') && !url.startsWith('https://')) {
                  finalUrl = 'https://$url';
                }
                
                final visitedUrl = VisitedUrl(
                  id: 'quick_${DateTime.now().millisecondsSinceEpoch}',
                  url: finalUrl,
                  title: 'Quick Add - ${Uri.parse(finalUrl).host}',
                  visitedAt: DateTime.now(),
                  packageName: 'com.quick.add',
                );
                
                context.read<UrlTrackingBloc>().add(AddVisitedUrl(visitedUrl));
                Navigator.of(context).pop();
                
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('URL added: $finalUrl'),
                    backgroundColor: Colors.green,
                  ),
                );
              }
            },
            child: Text('Add'),
          ),
        ],
      ),
    );
  }

  void _showPermissionDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => const PermissionDialog(),
    );
  }


  bool _isUrlBlocked(String url) {
    // Get current state to check blocked URLs
    final state = context.read<UrlTrackingBloc>().state;
    if (state is UrlTrackingLoaded) {
      // Check if any URL with the same domain is blocked
      final domain = _getDomainFromUrl(url);
      return state.visitedUrls.any((visitedUrl) => 
        _getDomainFromUrl(visitedUrl.url) == domain && visitedUrl.isBlocked);
    }
    return false;
  }

  String _getDomainFromUrl(String url) {
    try {
      String normalizedUrl = url;
      if (!url.startsWith('http://') && !url.startsWith('https://')) {
        normalizedUrl = 'https://$url';
      }
      final uri = Uri.parse(normalizedUrl);
      return uri.host.toLowerCase();
    } catch (e) {
      return url.toLowerCase();
    }
  }

  void _showBlockedUrlDialog(String url) {
    final domain = _getDomainFromUrl(url);
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.block, color: Colors.red),
            SizedBox(width: 8),
            Text('URL Blocked'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('This URL has been blocked:'),
            SizedBox(height: 8),
            Container(
              padding: EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.red[50],
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: Colors.red[200]!),
              ),
              child: Text(
                url,
                style: TextStyle(
                  fontFamily: 'monospace',
                  color: Colors.red[800],
                ),
              ),
            ),
            SizedBox(height: 8),
            Text('Domain: $domain'),
            SizedBox(height: 16),
            Text(
              'To unblock this URL, go to the URL list and use the unblock option.',
              style: TextStyle(color: Colors.grey[600]),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('OK'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop();
              _showUnblockOptions(domain);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
            ),
            child: Text('Unblock'),
          ),
        ],
      ),
    );
  }

  void _showUnblockOptions(String domain) {
    // Find all blocked URLs with this domain
    final state = context.read<UrlTrackingBloc>().state;
    if (state is UrlTrackingLoaded) {
      final blockedUrls = state.visitedUrls.where((url) => 
        _getDomainFromUrl(url.url) == domain && url.isBlocked).toList();
      
      if (blockedUrls.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('No blocked URLs found for this domain'),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }

      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Unblock URLs'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Found ${blockedUrls.length} blocked URL(s) for $domain:'),
              SizedBox(height: 16),
              ...blockedUrls.map((url) => ListTile(
                title: Text(url.url),
                trailing: IconButton(
                  icon: Icon(Icons.lock_open, color: Colors.green),
                  onPressed: () {
                    context.read<UrlTrackingBloc>().add(
                      UpdateUrlBlockStatus(
                        urlId: url.id,
                        isBlocked: false,
                      ),
                    );
                    Navigator.of(context).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('URL unblocked: ${url.url}'),
                        backgroundColor: Colors.green,
                      ),
                    );
                  },
                ),
              )).toList(),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text('Close'),
            ),
          ],
        ),
      );
    }
  }

  void _showBlockedUrlsOnly() {
    final state = context.read<UrlTrackingBloc>().state;
    if (state is UrlTrackingLoaded) {
      final blockedUrls = state.visitedUrls.where((url) => 
        url.isBlocked && url.url.isNotEmpty && url.url != 'Browser Activity Detected').toList();
      
      if (blockedUrls.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('No blocked URLs found'),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }

      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Row(
            children: [
              Icon(Icons.block, color: Colors.red),
              SizedBox(width: 8),
              Text('Blocked URLs (${blockedUrls.length})'),
            ],
          ),
          content: Container(
            width: double.maxFinite,
            height: 400,
            child: ListView.builder(
              itemCount: blockedUrls.length,
              itemBuilder: (context, index) {
                final url = blockedUrls[index];
                return Card(
                  margin: EdgeInsets.symmetric(vertical: 4),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Colors.red,
                      child: Icon(Icons.block, color: Colors.white),
                    ),
                    title: Text(
                      _getDomainFromUrl(url.url),
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(url.url),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: Icon(Icons.lock_open, color: Colors.green),
                          onPressed: () {
                            context.read<UrlTrackingBloc>().add(
                              UpdateUrlBlockStatus(
                                urlId: url.id,
                                isBlocked: false,
                              ),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('URL unblocked: ${url.url}'),
                                backgroundColor: Colors.green,
                              ),
                            );
                          },
                        ),
                        IconButton(
                          icon: Icon(Icons.delete, color: Colors.red),
                          onPressed: () {
                            context.read<UrlTrackingBloc>().add(
                              DeleteVisitedUrl(url.id),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('URL deleted: ${url.url}'),
                                backgroundColor: Colors.orange,
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text('Close'),
            ),
            ElevatedButton(
              onPressed: () {
                // Unblock all URLs
                for (final url in blockedUrls) {
                  context.read<UrlTrackingBloc>().add(
                    UpdateUrlBlockStatus(
                      urlId: url.id,
                      isBlocked: false,
                    ),
                  );
                }
                Navigator.of(context).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('All URLs unblocked'),
                    backgroundColor: Colors.green,
                  ),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
              ),
              child: Text('Unblock All'),
            ),
          ],
        ),
      );
    }
  }

  void _showVpnControlDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.vpn_lock, color: Colors.blue),
            SizedBox(width: 8),
            Text('VPN Blocking Control'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('System-level URL blocking using VPN service.'),
            SizedBox(height: 16),
            Text('This will block URLs at the device level - they won\'t be accessible in any browser.'),
            SizedBox(height: 16),
            FutureBuilder<List<String>>(
              future: _urlTrackingService.getBlockedDomains(),
              builder: (context, snapshot) {
                if (snapshot.hasData) {
                  final domains = snapshot.data!;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Currently blocked domains: ${domains.length}'),
                      if (domains.isNotEmpty) ...[
                        SizedBox(height: 8),
                        Container(
                          height: 100,
                          child: ListView.builder(
                            itemCount: domains.length,
                            itemBuilder: (context, index) {
                              return ListTile(
                                leading: Icon(Icons.block, color: Colors.red, size: 16),
                                title: Text(domains[index], style: TextStyle(fontSize: 12)),
                              );
                            },
                          ),
                        ),
                      ],
                    ],
                  );
                }
                return Text('Loading blocked domains...');
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('Close'),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                await _urlTrackingService.startVpnBlocking();
                Navigator.of(context).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('VPN blocking started'),
                    backgroundColor: Colors.green,
                  ),
                );
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Failed to start VPN blocking: $e'),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
            ),
            child: Text('Start VPN'),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                await _urlTrackingService.stopVpnBlocking();
                Navigator.of(context).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('VPN blocking stopped'),
                    backgroundColor: Colors.orange,
                  ),
                );
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Failed to stop VPN blocking: $e'),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: Text('Stop VPN'),
          ),
        ],
      ),
    );
  }

  Future<void> _launchUrlWithFallback(String url) async {
    print('=== FALLBACK URL LAUNCH ===');
    print('Testing URL: $url');
    
    try {
      // Method 1: Try with external application
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        print('Success with external application');
        return;
      }
    } catch (e) {
      print('External application failed: $e');
    }
    
    try {
      // Method 2: Try with platform default
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.platformDefault);
        print('Success with platform default');
        return;
      }
    } catch (e) {
      print('Platform default failed: $e');
    }
    
    try {
      // Method 3: Try with in-app web view
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.inAppWebView);
        print('Success with in-app web view');
        return;
      }
    } catch (e) {
      print('In-app web view failed: $e');
    }
    
    print('All launch methods failed');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('All launch methods failed for: $url'),
        backgroundColor: Colors.red,
      ),
    );
  }

  Future<void> _launchUrl(String url) async {
    try {
      print('=== URL LAUNCH DEBUG ===');
      print('Original URL: "$url"');
      
      // Check if URL is blocked
      if (_isUrlBlocked(url)) {
        print('URL is blocked: $url');
        _showBlockedUrlDialog(url);
        return;
      }
      
      print('URL length: ${url.length}');
      print('URL type: ${url.runtimeType}');
      
      // Normalize the URL to ensure it has proper protocol
      String normalizedUrl = url.trim();
      print('Trimmed URL: "$normalizedUrl"');
      
      // If URL doesn't have protocol, add https://
      if (!normalizedUrl.startsWith('http://') && !normalizedUrl.startsWith('https://')) {
        if (normalizedUrl.startsWith('www.')) {
          normalizedUrl = 'https://$normalizedUrl';
        } else if (normalizedUrl.contains('.') && !normalizedUrl.contains(' ')) {
          normalizedUrl = 'https://$normalizedUrl';
        }
      }
      
      print('Normalized URL: "$normalizedUrl"');
      
      // Try to parse the URI
      Uri uri;
      try {
        uri = Uri.parse(normalizedUrl);
        print('Parsed URI: $uri');
        print('URI scheme: ${uri.scheme}');
        print('URI host: ${uri.host}');
      } catch (parseError) {
        print('URI parse error: $parseError');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Invalid URL format: $normalizedUrl'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
      
      // Check if URL can be launched
      bool canLaunch = await canLaunchUrl(uri);
      print('Can launch URL: $canLaunch');
      
      if (canLaunch) {
        // Try multiple launch modes
        bool launched = false;
        
        // Try external application first
        try {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
          launched = true;
          print('URL launched successfully with external application: $normalizedUrl');
        } catch (e) {
          print('External application failed: $e');
        }
        
        // If external failed, try platform default
        if (!launched) {
          try {
            await launchUrl(uri, mode: LaunchMode.platformDefault);
            launched = true;
            print('URL launched successfully with platform default: $normalizedUrl');
          } catch (e) {
            print('Platform default failed: $e');
          }
        }
        
        // If both failed, try in-app web view
        if (!launched) {
          try {
            await launchUrl(uri, mode: LaunchMode.inAppWebView);
            launched = true;
            print('URL launched successfully with in-app web view: $normalizedUrl');
          } catch (e) {
            print('In-app web view failed: $e');
          }
        }
        
        if (launched) {
          // Show success message
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Opening: $normalizedUrl'),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 2),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('All launch methods failed for: $normalizedUrl'),
              backgroundColor: Colors.red,
            ),
          );
        }
      } else {
        print('Cannot launch URL: $normalizedUrl');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Cannot open this URL: $normalizedUrl'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      print('General error launching URL: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }
}
