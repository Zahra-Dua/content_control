# Content Control App Setup Guide

## Overview
This Flutter app tracks browser activity on Android devices and displays visited URLs in a clean, organized interface. It uses Usage Stats to monitor browser app usage and stores the data in Firestore.

## Features
- ✅ Track browser activity using Usage Stats
- ✅ Display visited URLs as clickable links
- ✅ Block/unblock URLs
- ✅ Store data in Firestore
- ✅ Clean Material Design UI
- ✅ BLoC state management
- ✅ Real-time updates

## Setup Instructions

### 1. Firebase Configuration
1. Create a new Firebase project at https://console.firebase.google.com
2. Enable Firestore Database
3. Download `google-services.json` and place it in `android/app/`
4. Update `lib/firebase_options.dart` with your Firebase project credentials:
   - Replace `your-project-id` with your actual project ID
   - Replace `your-android-api-key` with your Android API key
   - Replace `your-android-app-id` with your Android app ID
   - Replace `your-sender-id` with your messaging sender ID

### 2. Android Permissions
The app requires the following permissions (already configured):
- `ACCESS_NETWORK_STATE` - Check network connectivity
- `PACKAGE_USAGE_STATS` - Track app usage (requires manual user approval)
- `INTERNET` - Network access
- `FOREGROUND_SERVICE` - Background tracking

### 3. Usage Stats Permission
This is a special permission that users must manually grant:
1. When the app requests permission, it will open Android Settings
2. User must find "Content Control" in the list
3. Toggle the permission ON
4. Return to the app

### 4. Installation
```bash
flutter pub get
flutter run
```

## How It Works

### URL Tracking
- The app uses Android's Usage Stats API to detect when browser apps are used
- It creates activity records based on browser app usage time
- Since direct URL access requires special permissions, it tracks browser activity instead
- Each browser session creates a "visited URL" entry with timestamp and duration

### Data Storage
- All data is stored in Firestore
- Each URL entry includes:
  - URL (browser activity description)
  - Title (browser name)
  - Timestamp
  - Blocked status
  - Package name

### UI Features
- **Home Screen**: Shows list of tracked browser activities
- **Clickable Links**: Tap any entry to open browser
- **Block/Unblock**: Long press or use menu to block URLs
- **Real-time Updates**: New activities appear automatically
- **Status Indicator**: Shows if tracking is active

## Architecture

### Clean Architecture
```
lib/
├── models/          # Data models
├── bloc/           # State management
├── services/       # Business logic
├── screens/        # UI screens
├── widgets/        # Reusable components
└── app.dart        # App entry point
```

### BLoC Pattern
- **Events**: User actions (load URLs, start tracking, etc.)
- **States**: UI states (loading, loaded, error)
- **Bloc**: Business logic and state management

### Services
- **FirestoreService**: Database operations
- **UrlTrackingService**: Browser activity tracking
- **Native Android Plugin**: Usage Stats integration

## Browser Support
The app tracks these browsers:
- Google Chrome
- Mozilla Firefox
- Microsoft Edge
- Opera Browser
- Samsung Internet
- UC Browser
- Brave Browser

## Limitations
- Cannot access actual URLs due to Android security restrictions
- Only tracks browser app usage, not specific pages visited
- Requires manual permission grant for Usage Stats
- Android only (iOS has different restrictions)

## Troubleshooting

### Permission Issues
- If tracking doesn't work, check Usage Stats permission in Android Settings
- Go to Settings > Apps > Special Access > Usage Access
- Find "Content Control" and enable it

### Firebase Issues
- Ensure `google-services.json` is in the correct location
- Verify Firebase project configuration
- Check Firestore rules allow read/write

### Build Issues
- Run `flutter clean` and `flutter pub get`
- Ensure Android SDK is properly configured
- Check that all dependencies are compatible

## Development Notes
- The app uses a native Android plugin for Usage Stats access
- Firestore is used for cross-device data synchronization
- BLoC pattern ensures clean separation of concerns
- Material Design 3 provides modern UI components

## Future Enhancements
- Add URL filtering and search
- Implement time-based analytics
- Add export functionality
- Support for more browsers
- Enhanced blocking features
