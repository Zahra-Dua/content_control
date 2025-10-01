import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:permission_handler/permission_handler.dart';
import 'url_tracking_event.dart';
import 'url_tracking_state.dart';
import '../models/visited_url.dart';
import 'package:content_control/services/local_storage_service.dart';
import '../services/url_tracking_service.dart';

class UrlTrackingBloc extends Bloc<UrlTrackingEvent, UrlTrackingState> {
  final LocalStorageService _storageService;
  final UrlTrackingService _urlTrackingService;
  StreamSubscription<List<VisitedUrl>>? _urlStreamSubscription;

  UrlTrackingBloc({
    required LocalStorageService storageService,
    required UrlTrackingService urlTrackingService,
  })  : _storageService = storageService,
        _urlTrackingService = urlTrackingService,
        super(const UrlTrackingInitial()) {
    
    on<LoadVisitedUrls>(_onLoadVisitedUrls);
    on<AddVisitedUrl>(_onAddVisitedUrl);
    on<UpdateUrlBlockStatus>(_onUpdateUrlBlockStatus);
    on<DeleteVisitedUrl>(_onDeleteVisitedUrl);
    on<StartUrlTracking>(_onStartUrlTracking);
    on<StopUrlTracking>(_onStopUrlTracking);
    on<CheckPermissions>(_onCheckPermissions);
    on<RequestPermissions>(_onRequestPermissions);
  }

  Future<void> _onLoadVisitedUrls(
    LoadVisitedUrls event,
    Emitter<UrlTrackingState> emit,
  ) async {
    try {
      emit(const UrlTrackingLoading());
      
      // Load URLs from both storage service and URL tracking service
      final storageUrls = await _storageService.getVisitedUrls();
      final trackingUrls = await _urlTrackingService.loadVisitedUrls();
      
      // Combine and deduplicate URLs
      final allUrls = <VisitedUrl>[];
      final seenIds = <String>{};
      
      for (final url in [...storageUrls, ...trackingUrls]) {
        if (!seenIds.contains(url.id)) {
          allUrls.add(url);
          seenIds.add(url.id);
        }
      }
      
      // Sort by visit time (newest first)
      allUrls.sort((a, b) => b.visitedAt.compareTo(a.visitedAt));
      
      final hasPermissions = await _checkUsageStatsPermission();
      
      emit(UrlTrackingLoaded(
        visitedUrls: allUrls,
        hasPermissions: hasPermissions,
      ));
    } catch (e) {
      emit(UrlTrackingError('Failed to load visited URLs: $e'));
    }
  }

  Future<void> _onAddVisitedUrl(
    AddVisitedUrl event,
    Emitter<UrlTrackingState> emit,
  ) async {
    try {
      print('UrlTrackingBloc: Adding new URL: ${event.url.url}');
      await _storageService.addVisitedUrl(event.url);
      
      if (state is UrlTrackingLoaded) {
        final currentState = state as UrlTrackingLoaded;
        final updatedUrls = List<VisitedUrl>.from(currentState.visitedUrls)
          ..insert(0, event.url);
        
        print('UrlTrackingBloc: Updated URLs list with ${updatedUrls.length} items');
        emit(currentState.copyWith(visitedUrls: updatedUrls));
      } else {
        // If not in loaded state, reload all URLs
        print('UrlTrackingBloc: Not in loaded state, reloading URLs');
        add(const LoadVisitedUrls());
      }
    } catch (e) {
      print('UrlTrackingBloc: Error adding visited URL: $e');
      emit(UrlTrackingError('Failed to add visited URL: $e'));
    }
  }

  Future<void> _onUpdateUrlBlockStatus(
    UpdateUrlBlockStatus event,
    Emitter<UrlTrackingState> emit,
  ) async {
    try {
      await _storageService.updateUrlBlockStatus(event.urlId, event.isBlocked);
      
      if (state is UrlTrackingLoaded) {
        final currentState = state as UrlTrackingLoaded;
        final updatedUrls = currentState.visitedUrls.map((url) {
          if (url.id == event.urlId) {
            return url.copyWith(isBlocked: event.isBlocked);
          }
          return url;
        }).toList();
        
        emit(currentState.copyWith(visitedUrls: updatedUrls));
      }
    } catch (e) {
      emit(UrlTrackingError('Failed to update URL block status: $e'));
    }
  }

  Future<void> _onDeleteVisitedUrl(
    DeleteVisitedUrl event,
    Emitter<UrlTrackingState> emit,
  ) async {
    try {
      await _storageService.deleteVisitedUrl(event.urlId);
      
      if (state is UrlTrackingLoaded) {
        final currentState = state as UrlTrackingLoaded;
        final updatedUrls = currentState.visitedUrls
            .where((url) => url.id != event.urlId)
            .toList();
        
        emit(currentState.copyWith(visitedUrls: updatedUrls));
      }
    } catch (e) {
      emit(UrlTrackingError('Failed to delete visited URL: $e'));
    }
  }

  Future<void> _onStartUrlTracking(
    StartUrlTracking event,
    Emitter<UrlTrackingState> emit,
  ) async {
    try {
      final hasPermissions = await _checkUsageStatsPermission();
      if (!hasPermissions) {
        emit(const PermissionsDenied());
        return;
      }

      await _urlTrackingService.startTracking();
      
      // Listen to URL updates from the service
      _urlStreamSubscription?.cancel();
      _urlStreamSubscription = _urlTrackingService.urlStream.listen((urls) {
        print('UrlTrackingBloc: Received ${urls.length} URLs from service stream');
        for (final url in urls) {
          print('UrlTrackingBloc: Processing URL from stream: ${url.url}');
          add(AddVisitedUrl(url));
        }
      });

      if (state is UrlTrackingLoaded) {
        final currentState = state as UrlTrackingLoaded;
        emit(currentState.copyWith(isTrackingActive: true));
      }
    } catch (e) {
      emit(UrlTrackingError('Failed to start URL tracking: $e'));
    }
  }

  Future<void> _onStopUrlTracking(
    StopUrlTracking event,
    Emitter<UrlTrackingState> emit,
  ) async {
    try {
      await _urlTrackingService.stopTracking();
      _urlStreamSubscription?.cancel();
      _urlStreamSubscription = null;

      if (state is UrlTrackingLoaded) {
        final currentState = state as UrlTrackingLoaded;
        emit(currentState.copyWith(isTrackingActive: false));
      }
    } catch (e) {
      emit(UrlTrackingError('Failed to stop URL tracking: $e'));
    }
  }

  Future<void> _onCheckPermissions(
    CheckPermissions event,
    Emitter<UrlTrackingState> emit,
  ) async {
    final hasPermissions = await _checkUsageStatsPermission();
    if (hasPermissions) {
      emit(const PermissionsGranted());
    } else {
      emit(const PermissionsDenied());
    }
  }

  Future<void> _onRequestPermissions(
    RequestPermissions event,
    Emitter<UrlTrackingState> emit,
  ) async {
    try {
      // Request accessibility permission first (for real URL tracking)
      await _urlTrackingService.requestAccessibilityPermission();
      
      // Also request usage stats permission as fallback
      await _urlTrackingService.requestUsageStatsPermission();
      
      // Check if any permission was granted
      final hasPermission = await _checkUsageStatsPermission();
      if (hasPermission) {
        emit(const PermissionsGranted());
      } else {
        emit(const PermissionsDenied());
      }
    } catch (e) {
      emit(UrlTrackingError('Failed to request permissions: $e'));
    }
  }

  Future<bool> _checkUsageStatsPermission() async {
    // For usage stats permission, we need to check if it's granted
    // This is a special permission that requires user to manually enable
    try {
      final hasUsageStats = await _urlTrackingService.hasUsageStatsPermission();
      final hasAccessibility = await _urlTrackingService.hasAccessibilityPermission();
      return hasUsageStats || hasAccessibility;
    } catch (e) {
      return false;
    }
  }

  @override
  Future<void> close() {
    _urlStreamSubscription?.cancel();
    return super.close();
  }
}
