import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:content_control/features/url_tracking/presentation/bloc/url_tracking_bloc.dart';
import 'package:content_control/features/url_tracking/presentation/bloc/url_tracking_event.dart';

class PermissionDialog extends StatelessWidget {
  const PermissionDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Permissions Required'),
      content: const Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'This app needs the following permissions to track visited URLs:',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 16),
          Row(
            children: [
              Icon(Icons.accessibility, color: Colors.green),
              SizedBox(width: 8),
              Expanded(
                child: Text('Accessibility Permission'),
              ),
            ],
          ),
          SizedBox(height: 8),
          Text(
            '• Allows the app to detect URLs in browser address bars\n'
            '• Required to track actual visited URLs\n'
            '• You can revoke this permission anytime in Settings',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
          SizedBox(height: 16),
          Row(
            children: [
              Icon(Icons.security, color: Colors.blue),
              SizedBox(width: 8),
              Expanded(
                child: Text('Usage Stats Permission'),
              ),
            ],
          ),
          SizedBox(height: 8),
          Text(
            '• Allows the app to see which browser apps are being used\n'
            '• Required as fallback for browser activity tracking\n'
            '• You can revoke this permission anytime in Settings',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
          SizedBox(height: 16),
          Text(
            'Note: The app will track actual URLs you visit in browsers like Chrome, Firefox, Edge, etc. '
            'This helps you monitor your browsing activity.',
            style: TextStyle(
              fontSize: 12,
              fontStyle: FontStyle.italic,
              color: Colors.green,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () {
            Navigator.of(context).pop();
            context.read<UrlTrackingBloc>().add(const RequestPermissions());
          },
          child: const Text('Grant Permission'),
        ),
      ],
    );
  }
}
