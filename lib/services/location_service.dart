import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'api_service.dart';

class LocationService extends ChangeNotifier {
  final ApiService _apiService = ApiService();

  Position? _currentPosition;
  StreamSubscription<Position>? _positionStream;
  bool _isTracking = false;
  int? _busId;

  Position? get currentPosition => _currentPosition;
  bool get isTracking => _isTracking;

  // Request location permission
  Future<bool> requestPermission() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return false;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        return false;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      return false;
    }

    return true;
  }

  // Start tracking location
  Future<void> startTracking(int busId) async {
    if (_isTracking) return;

    bool hasPermission = await requestPermission();
    if (!hasPermission) return;

    _busId = busId;
    _isTracking = true;

    const locationSettings = LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 10,
    );

    _positionStream = Geolocator.getPositionStream(locationSettings: locationSettings).listen(
          (Position position) {
        _currentPosition = position;
        _sendLocationUpdate(position);
        notifyListeners();
      },
    );

    // Also send updates every 5 seconds
    Timer.periodic(const Duration(seconds: 5), (timer) {
      if (!_isTracking) {
        timer.cancel();
      } else if (_currentPosition != null) {
        _sendLocationUpdate(_currentPosition!);
      }
    });
  }

  // Send location to backend
  Future<void> _sendLocationUpdate(Position position) async {
    if (_busId == null) return;

    await _apiService.sendLocationUpdate(
      _busId!,
      position.latitude,
      position.longitude,
      position.speed,
    );

  }

  // Stop tracking
  void stopTracking() {
    _positionStream?.cancel();
    _isTracking = false;
    _busId = null;
    notifyListeners();
  }

  @override
  void dispose() {
    stopTracking();
    super.dispose();
  }
}
