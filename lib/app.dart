import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:content_control/features/url_tracking/bloc/url_tracking_bloc.dart';
import 'package:content_control/features/url_tracking/bloc/url_tracking_event.dart';
import 'services/local_storage_service.dart';
import 'package:content_control/features/url_tracking/services/url_tracking_service.dart';
import 'screens/home_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ContentControlApp());
}

class ContentControlApp extends StatelessWidget {
  const ContentControlApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<UrlTrackingBloc>(
          create: (context) => UrlTrackingBloc(
            storageService: LocalStorageService(),
            urlTrackingService: UrlTrackingService(),
          )..add(const LoadVisitedUrls()),
        ),
      ],
      child: MaterialApp(
        title: 'Content Control',
        theme: ThemeData(
          primarySwatch: Colors.blue,
          useMaterial3: true,
        ),
        home: const HomeScreen(),
      ),
    );
  }
}
