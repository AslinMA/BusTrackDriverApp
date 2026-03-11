import 'route_stop.dart';
import 'passenger_booking.dart';

class Trip {
  final int? tripId;
  final int busId;
  final int routeId;
  final String routeNumber;
  final int driverId;
  final DateTime startTime;
  final DateTime? endTime;
  final String status;
  final double? currentLatitude;
  final double? currentLongitude;
  final double? speedKmh;

  Trip({
    this.tripId,
    required this.busId,
    required this.routeId,
    required this.routeNumber,
    required this.driverId,
    required this.startTime,
    this.endTime,
    required this.status,
    this.currentLatitude,
    this.currentLongitude,
    this.speedKmh,
  });

  factory Trip.fromJson(Map<String, dynamic> json) {
    return Trip(
      tripId: json['tripId'] ?? json['tripid'] ?? json['trip_id'],
      driverId: json['driverId'] ?? json['driverid'] ?? json['driver_id'],
      busId: json['busId'] ?? json['busid'] ?? json['bus_id'],
      routeId: json['routeId'] ?? json['routeid'] ?? json['route_id'],
      routeNumber: json['routeNumber'] ?? json['routenumber'] ?? json['route_number'] ?? '',
      startTime: DateTime.parse(json['startTime'] ?? json['starttime'] ?? json['start_time']),
      endTime: (json['endTime'] ?? json['endtime'] ?? json['end_time']) != null
          ? DateTime.parse(json['endTime'] ?? json['endtime'] ?? json['end_time'])
          : null,
      status: json['status'] ?? 'active',
      currentLatitude: _parseDouble(json['currentLatitude'] ?? json['current_latitude']),
      currentLongitude: _parseDouble(json['currentLongitude'] ?? json['current_longitude']),
      speedKmh: _parseDouble(json['speedKmh'] ?? json['speed_kmh']),
    );
  }

  // Helper method to safely parse double from String or numeric types
  static double? _parseDouble(dynamic value) {
    if (value == null) return null;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  Map<String, dynamic> toJson() => {
    'tripId': tripId,
    'busId': busId,
    'routeId': routeId,
    'routeNumber': routeNumber,
    'driverId': driverId,
    'startTime': startTime.toIso8601String(),
    'endTime': endTime?.toIso8601String(),
    'status': status,
    'currentLatitude': currentLatitude,
    'currentLongitude': currentLongitude,
    'speedKmh': speedKmh,
  };
}
