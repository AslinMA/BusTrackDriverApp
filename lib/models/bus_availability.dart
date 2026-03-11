class BusAvailability {
  final int busId;
  final int totalSeats;
  final int availableSeats;
  final int bookedSeats;

  BusAvailability({
    required this.busId,
    required this.totalSeats,
    required this.availableSeats,
    required this.bookedSeats,
  });

  factory BusAvailability.fromJson(Map<String, dynamic> json) {
    return BusAvailability(
      busId: json['bus_id'] ?? 0,
      totalSeats: json['total_seats'] ?? 40,
      availableSeats: json['available_seats'] ?? 40,
      bookedSeats: json['booked_seats'] ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'bus_id': busId,
      'total_seats': totalSeats,
      'available_seats': availableSeats,
      'booked_seats': bookedSeats,
    };
  }
}
