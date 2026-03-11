class BusRoute {
  final int routeId;
  final String routeNumber;
  final String routeName;
  final String? startLocation;
  final String? endLocation;

  BusRoute({
    required this.routeId,
    required this.routeNumber,
    required this.routeName,
    this.startLocation,
    this.endLocation,
  });

  factory BusRoute.fromJson(Map<String, dynamic> json) {
    return BusRoute(
      routeId: json['route_id'] ?? 0,
      routeNumber: json['route_number'] ?? '',
      routeName: json['route_name'] ?? '',
      startLocation: json['start_location'],
      endLocation: json['end_location'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'route_id': routeId,
      'route_number': routeNumber,
      'route_name': routeName,
      'start_location': startLocation,
      'end_location': endLocation,
    };
  }
}
