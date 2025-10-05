import 'package:flutter/material.dart';
import '../models/installed_app.dart';
import '../models/app_usage_stats.dart';
import '../services/app_list_service.dart';
import '../services/usage_stats_service.dart';

class AppListScreen extends StatefulWidget {
  const AppListScreen({super.key});

  @override
  State<AppListScreen> createState() => _AppListScreenState();
}

class _AppListScreenState extends State<AppListScreen> {
  final AppListService _appListService = AppListService();
  List<InstalledApp> _apps = [];
  DeviceUsageStats? _deviceUsageStats;
  final Map<String, AppUsageStats> _appUsageMap = {};
  bool _isLoading = true;
  bool _showUserAppsOnly = true;
  bool _showUsageStats = true;
  String _searchQuery = '';
  int _usageStatsDays = 1;

  @override
  void initState() {
    super.initState();
    _loadApps();
  }

  Future<void> _loadApps() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final apps = _showUserAppsOnly 
          ? await _appListService.getUserApps()
          : await _appListService.getInstalledApps();
      
      // Load usage statistics if enabled
      if (_showUsageStats) {
        await _loadUsageStats();
      }
      
      setState(() {
        _apps = apps;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
      _showErrorSnackBar('Error loading apps: $e');
    }
  }

  Future<void> _loadUsageStats() async {
    try {
      // First check if we have permission
      final hasPermission = await UsageStatsService.hasUsageStatsPermission();
      if (!hasPermission) {
        _showPermissionDialog();
        return;
      }

      final deviceStats = await UsageStatsService.getUsageStats(days: _usageStatsDays);
      if (deviceStats != null) {
        _deviceUsageStats = deviceStats;
        _appUsageMap.clear();
        for (final appUsage in deviceStats.appUsageStats) {
          _appUsageMap[appUsage.packageName] = appUsage;
        }
      }
    } catch (e) {
      print('Error loading usage stats: $e');
      _showErrorSnackBar('Error loading usage stats: $e');
    }
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
      ),
    );
  }

  void _showSuccessSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.green,
      ),
    );
  }

  void _showPermissionDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.warning, color: Colors.orange),
            SizedBox(width: 8),
            Text('Permission Required'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'To show app usage statistics, you need to grant "Usage Access" permission.',
              style: TextStyle(fontSize: 16),
            ),
            SizedBox(height: 16),
            Text(
              'Steps to enable:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 8),
            Text('1. Tap "Open Settings" below'),
            Text('2. Find "Content Control" in the list'),
            Text('3. Toggle "Allow usage access" ON'),
            Text('4. Return to this app'),
            SizedBox(height: 16),
            Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue.shade200),
              ),
              child: Row(
                children: [
                  Icon(Icons.info, color: Colors.blue.shade700, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Without this permission, usage time will show as 0 minutes.',
                      style: TextStyle(
                        color: Colors.blue.shade700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              setState(() {
                _showUsageStats = false;
              });
            },
            child: Text('Skip'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(context).pop();
              await UsageStatsService.requestUsageStatsPermission();
              // Wait a moment for user to grant permission, then refresh
              Future.delayed(Duration(seconds: 2), () {
                _loadUsageStats();
              });
            },
            child: Text('Open Settings'),
          ),
        ],
      ),
    );
  }

  void _showUsageDaysDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Select Usage Period'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioListTile<int>(
              title: Text('Today (1 day)'),
              value: 1,
              groupValue: _usageStatsDays,
              onChanged: (value) {
                if (value != null) {
                  Navigator.pop(context);
                  setState(() {
                    _usageStatsDays = value;
                  });
                  _loadApps();
                }
              },
            ),
            RadioListTile<int>(
              title: Text('Last 7 days'),
              value: 7,
              groupValue: _usageStatsDays,
              onChanged: (value) {
                if (value != null) {
                  Navigator.pop(context);
                  setState(() {
                    _usageStatsDays = value;
                  });
                  _loadApps();
                }
              },
            ),
            RadioListTile<int>(
              title: Text('Last 30 days'),
              value: 30,
              groupValue: _usageStatsDays,
              onChanged: (value) {
                if (value != null) {
                  Navigator.pop(context);
                  setState(() {
                    _usageStatsDays = value;
                  });
                  _loadApps();
                }
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Cancel'),
          ),
        ],
      ),
    );
  }

  List<InstalledApp> get _filteredApps {
    if (_searchQuery.isEmpty) {
      return _apps;
    }
    
    return _apps.where((app) {
      return app.appName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
             app.packageName.toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();
  }

  Future<void> _launchApp(InstalledApp app) async {
    try {
      final success = await _appListService.launchApp(app.packageName);
      if (success) {
        _showSuccessSnackBar('${app.appName} launched successfully');
      } else {
        _showErrorSnackBar('Failed to launch ${app.appName}');
      }
    } catch (e) {
      _showErrorSnackBar('Error launching ${app.appName}: $e');
    }
  }

  Future<void> _uninstallApp(InstalledApp app) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Uninstall App'),
        content: Text('Are you sure you want to uninstall ${app.appName}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('Uninstall'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        final success = await _appListService.uninstallApp(app.packageName);
        if (success) {
          _showSuccessSnackBar('${app.appName} uninstall initiated');
          _loadApps(); // Refresh the list
        } else {
          _showErrorSnackBar('Failed to uninstall ${app.appName}');
        }
      } catch (e) {
        _showErrorSnackBar('Error uninstalling ${app.appName}: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Installed Apps'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: Icon(_showUsageStats ? Icons.timer : Icons.timer_off),
            onPressed: () {
              setState(() {
                _showUsageStats = !_showUsageStats;
              });
              _loadApps();
            },
            tooltip: _showUsageStats ? 'Hide Usage Stats' : 'Show Usage Stats',
          ),
          PopupMenuButton<String>(
            icon: Icon(Icons.filter_list),
            onSelected: (value) {
              switch (value) {
                case 'user_apps':
                  setState(() {
                    _showUserAppsOnly = !_showUserAppsOnly;
                  });
                  _loadApps();
                  break;
                case 'usage_days':
                  _showUsageDaysDialog();
                  break;
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'user_apps',
                child: Row(
                  children: [
                    Icon(_showUserAppsOnly ? Icons.apps : Icons.android),
                    SizedBox(width: 8),
                    Text(_showUserAppsOnly ? 'Show All Apps' : 'Show User Apps Only'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'usage_days',
                child: Row(
                  children: [
                    Icon(Icons.date_range),
                    SizedBox(width: 8),
                    Text('Usage Period ($_usageStatsDays days)'),
                  ],
                ),
              ),
            ],
          ),
          IconButton(
            icon: Icon(Icons.refresh),
            onPressed: () async {
              if (_showUsageStats) {
                await _loadUsageStats();
              }
              _loadApps();
            },
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: Column(
        children: [
          // Search bar
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Search apps...',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onChanged: (value) {
                setState(() {
                  _searchQuery = value;
                });
              },
            ),
          ),
          
          // Usage Stats Summary
          if (_showUsageStats)
            Container(
              margin: EdgeInsets.all(16),
              padding: EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _deviceUsageStats != null ? Colors.blue.shade50 : Colors.orange.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _deviceUsageStats != null ? Colors.blue.shade200 : Colors.orange.shade200,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        _deviceUsageStats != null ? Icons.timer : Icons.warning,
                        color: _deviceUsageStats != null ? Colors.blue.shade800 : Colors.orange.shade700,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Usage Summary ($_usageStatsDays day${_usageStatsDays > 1 ? 's' : ''})',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: _deviceUsageStats != null ? Colors.blue.shade800 : Colors.orange.shade700,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 12),
                  if (_deviceUsageStats != null) ...[
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Total Screen Time',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: Colors.grey.shade700,
                                ),
                              ),
                              Text(
                                _deviceUsageStats!.formattedTotalScreenTime,
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.blue.shade800,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Phone Usage',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: Colors.grey.shade700,
                                ),
                              ),
                              Text(
                                _deviceUsageStats!.formattedTotalPhoneUsage,
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.green.shade700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ] else ...[
                    Text(
                      'Usage data not available',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.orange.shade700,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(
                      'Grant "Usage Access" permission to see app usage statistics.',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: () async {
                        await UsageStatsService.requestUsageStatsPermission();
                        Future.delayed(Duration(seconds: 2), () {
                          _loadUsageStats();
                        });
                      },
                      icon: Icon(Icons.settings),
                      label: Text('Open Settings'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.orange.shade600,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          
          // App count
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${_filteredApps.length} apps found',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey[600],
                  ),
                ),
                Text(
                  _showUserAppsOnly ? 'User Apps' : 'All Apps',
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.blue,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          
          const SizedBox(height: 8),
          
          // Apps list
          Expanded(
            child: _isLoading
                ? Center(child: CircularProgressIndicator())
                : _filteredApps.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.apps,
                              size: 64,
                              color: Colors.grey[400],
                            ),
                            SizedBox(height: 16),
                            Text(
                              'No apps found',
                              style: TextStyle(
                                fontSize: 18,
                                color: Colors.grey[600],
                              ),
                            ),
                            if (_searchQuery.isNotEmpty)
                              Text(
                                'Try a different search term',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Colors.grey[500],
                                ),
                              ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        itemCount: _filteredApps.length,
                        itemBuilder: (context, index) {
                          final app = _filteredApps[index];
                          final usageStats = _showUsageStats ? _appUsageMap[app.packageName] : null;
                          return AppListItem(
                            app: app,
                            usageStats: usageStats,
                            showUsageStats: _showUsageStats,
                            onLaunch: () => _launchApp(app),
                            onUninstall: () => _uninstallApp(app),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

class AppListItem extends StatelessWidget {
  final InstalledApp app;
  final AppUsageStats? usageStats;
  final bool showUsageStats;
  final VoidCallback onLaunch;
  final VoidCallback onUninstall;

  const AppListItem({
    super.key,
    required this.app,
    this.usageStats,
    this.showUsageStats = false,
    required this.onLaunch,
    required this.onUninstall,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Colors.blue[100],
          child: Icon(
            Icons.apps,
            color: Colors.blue[700],
          ),
        ),
        title: Text(
          app.appName,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              app.packageName,
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey[600],
              ),
            ),
            if (app.versionName != null)
              Text(
                'Version: ${app.versionName}',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey[500],
                ),
              ),
            if (showUsageStats && usageStats != null) ...[
              SizedBox(height: 4),
              Container(
                padding: EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.timer, size: 14, color: Colors.green.shade700),
                        SizedBox(width: 4),
                        Text(
                          'Usage Time: ${usageStats!.formattedTime}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.green.shade700,
                          ),
                        ),
                      ],
                    ),
                    if (usageStats!.launchCount > 0) ...[
                      SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(Icons.launch, size: 14, color: Colors.blue.shade700),
                          SizedBox(width: 4),
                          Text(
                            usageStats!.formattedLaunchCount,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.blue.shade700,
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (usageStats!.lastTimeUsed > 0) ...[
                      SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(Icons.access_time, size: 14, color: Colors.orange.shade700),
                          SizedBox(width: 4),
                          Text(
                            'Last used: ${usageStats!.formattedLastUsed}',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.orange.shade700,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ] else if (showUsageStats) ...[
              SizedBox(height: 4),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.warning, size: 14, color: Colors.orange.shade700),
                    SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        'Usage data not available - Check permissions',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.orange.shade700,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (app.isSystemApp)
              Container(
                margin: EdgeInsets.only(top: 4),
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.orange[100],
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'System App',
                  style: TextStyle(
                    fontSize: 10,
                    color: Colors.orange[800],
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: Icon(Icons.launch, color: Colors.blue),
              onPressed: onLaunch,
              tooltip: 'Launch App',
            ),
            if (!app.isSystemApp)
              IconButton(
                icon: Icon(Icons.delete, color: Colors.red),
                onPressed: onUninstall,
                tooltip: 'Uninstall App',
              ),
          ],
        ),
        onTap: onLaunch,
      ),
    );
  }
}
