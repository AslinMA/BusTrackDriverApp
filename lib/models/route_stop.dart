class RouteStop {
  final int stopId;
  final String stopName;
  final int sequence;
  final double latitude;
  final double longitude;

  RouteStop({
    required this.stopId,
    required this.stopName,
    required this.sequence,
    this.latitude = 0.0,
    this.longitude = 0.0,
  });

  factory RouteStop.fromJson(Map<String, dynamic> json) {
    return RouteStop(
      stopId: json['stop_id'] as int,
      stopName: json['stop_name'] as String,
      sequence: json['sequence'] as int? ?? 0,
      // Handle both String and double for latitude/longitude from database
      latitude: _parseDouble(json['latitude']),
      longitude: _parseDouble(json['longitude']),
    );
  }

  // Helper method to parse latitude/longitude (can be String or double from DB)
  static double _parseDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0.0;
    return 0.0;
  }

  Map<String, dynamic> toJson() {
    return {
      'stop_id': stopId,
      'stop_name': stopName,
      'sequence': sequence,
      'latitude': latitude,
      'longitude': longitude,
    };
  }

  @override
  String toString() {
    return 'RouteStop{stopId: $stopId, stopName: $stopName, sequence: $sequence}';
  }
}
