class PassengerBooking {
  final int bookingId;
  final String bookingReference;
  final String passengerName;
  final String passengerPhone;
  final int pickupStopId;
  final String pickupStopName;
  final int? dropoffStopId;
  final String? dropoffStopName;
  final double? pickupLatitude;
  final double? pickupLongitude;

  // Passenger real-time GPS location
  final double? passengerCurrentLatitude;
  final double? passengerCurrentLongitude;
  final DateTime? passengerLastLocationUpdate;

  final int numberOfPassengers;
  final double fareAmount;
  final String paymentStatus;
  final String bookingStatus;
  bool isPaymentCollected;

  PassengerBooking({
    required this.bookingId,
    required this.bookingReference,
    required this.passengerName,
    required this.passengerPhone,
    required this.pickupStopId,
    required this.pickupStopName,
    this.dropoffStopId,
    this.dropoffStopName,
    this.pickupLatitude,
    this.pickupLongitude,
    this.passengerCurrentLatitude,
    this.passengerCurrentLongitude,
    this.passengerLastLocationUpdate,
    required this.numberOfPassengers,
    required this.fareAmount,
    required this.paymentStatus,
    required this.bookingStatus,
    this.isPaymentCollected = false,
  });

  factory PassengerBooking.fromJson(Map<String, dynamic> json) {
    String safeString(dynamic value, String defaultValue) {
      if (value == null) return defaultValue;
      String str = value.toString().trim();
      return (str.isEmpty || str == 'null') ? defaultValue : str;
    }

    double? parseLat;
    double? parseLng;

    try {
      if (json['pickup_latitude'] != null) {
        parseLat = json['pickup_latitude'] is String
            ? double.tryParse(json['pickup_latitude'])
            : (json['pickup_latitude'] as num?)?.toDouble();
        // ✅ FIXED: Only null pickup coords (0.0 is valid for stops)
        if (parseLat == null) parseLat = null;
      }
      if (json['pickup_longitude'] != null) {
        parseLng = json['pickup_longitude'] is String
            ? double.tryParse(json['pickup_longitude'])
            : (json['pickup_longitude'] as num?)?.toDouble();
        if (parseLng == null) parseLng = null;
      }
    } catch (e) {
      print('⚠️ Error parsing pickup coordinates: $e');
    }

    double? passengerLat;
    double? passengerLng;
    DateTime? lastUpdate;

    try {
      if (json['passenger_current_latitude'] != null) {
        passengerLat = json['passenger_current_latitude'] is String
            ? double.tryParse(json['passenger_current_latitude'])
            : (json['passenger_current_latitude'] as num?)?.toDouble();
        // ✅ FIXED: KEEP ALL GPS COORDINATES! 37.42 is VALID GPS!
        print('🔍 GPS PARSE: raw=${json['passenger_current_latitude']}, parsed=$passengerLat');
      }
      if (json['passenger_current_longitude'] != null) {
        passengerLng = json['passenger_current_longitude'] is String
            ? double.tryParse(json['passenger_current_longitude'])
            : (json['passenger_current_longitude'] as num?)?.toDouble();
        print('🔍 GPS PARSE: raw=${json['passenger_current_longitude']}, parsed=$passengerLng');
      }

      var locationUpdate = json['passenger_last_location_update'] ?? json['passenger_last_location'];
      if (locationUpdate != null) {
        String updateStr = locationUpdate.toString().trim();
        if (updateStr.isNotEmpty && updateStr != 'null') {
          lastUpdate = DateTime.tryParse(updateStr);
        }
      }
    } catch (e) {
      print('⚠️ Error parsing passenger GPS: $e');
    }

    double parsedFare = 0.0;
    try {
      if (json['fare_amount'] != null) {
        parsedFare = json['fare_amount'] is String
            ? double.parse(json['fare_amount'])
            : (json['fare_amount'] as num).toDouble();
      }
    } catch (e) {
      print('⚠️ Error parsing fare amount: $e');
    }

    int parsedPassengers = 1;
    try {
      if (json['number_of_passengers'] != null) {
        parsedPassengers = json['number_of_passengers'] is String
            ? int.parse(json['number_of_passengers'])
            : (json['number_of_passengers'] as num).toInt();
      }
    } catch (e) {
      print('⚠️ Error parsing number of passengers: $e');
    }

    // ✅ FIXED: pickup_stop_name
    String pickupStopNameValue = 'Stop #${json['pickup_stop_id'] ?? json['pickupStopId'] ?? 0}';
    var rawPickupStopName = json['pickup_stop_name'] ?? json['pickupStopName'];
    if (rawPickupStopName != null) {
      String stopName = safeString(rawPickupStopName, '');
      if (stopName.isNotEmpty) {
        pickupStopNameValue = stopName;
      }
    }

    // ✅ FIXED: dropoff_stop_name
    String? dropoffStopNameValue;
    var rawDropoffStopName = json['dropoff_stop_name'] ?? json['dropoffStopName'];
    if (rawDropoffStopName != null) {
      String stopName = safeString(rawDropoffStopName, '');
      if (stopName.isNotEmpty) {
        dropoffStopNameValue = stopName;
      }
    }

    // Fallback to stop ID if no name
    if (dropoffStopNameValue == null) {
      int? dropoffId = json['dropoff_stop_id'] ?? json['dropoffStopId'];
      if (dropoffId != null) {
        dropoffStopNameValue = 'Stop #$dropoffId';
      }
    }

    return PassengerBooking(
      bookingId: json['booking_id'] ?? json['bookingId'] ?? 0,
      bookingReference: safeString(json['booking_reference'] ?? json['bookingReference'], ''),
      passengerName: safeString(json['passenger_name'] ?? json['passengerName'], 'Unknown'),
      passengerPhone: safeString(json['passenger_phone'] ?? json['passengerPhone'], ''),
      pickupStopId: json['pickup_stop_id'] ?? json['pickupStopId'] ?? 0,
      pickupStopName: pickupStopNameValue,
      dropoffStopId: json['dropoff_stop_id'] ?? json['dropoffStopId'],
      dropoffStopName: dropoffStopNameValue,
      pickupLatitude: parseLat,
      pickupLongitude: parseLng,
      passengerCurrentLatitude: passengerLat,
      passengerCurrentLongitude: passengerLng,
      passengerLastLocationUpdate: lastUpdate,
      numberOfPassengers: parsedPassengers,
      fareAmount: parsedFare,
      paymentStatus: safeString(json['payment_status'] ?? json['paymentStatus'], 'PENDING'),
      bookingStatus: safeString(json['booking_status'] ?? json['bookingStatus'], 'CONFIRMED'),
      isPaymentCollected: json['is_payment_collected'] ?? json['isPaymentCollected'] ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'booking_id': bookingId,
    'booking_reference': bookingReference,
    'passenger_name': passengerName,
    'passenger_phone': passengerPhone,
    'pickup_stop_id': pickupStopId,
    'pickup_stop_name': pickupStopName,
    'dropoff_stop_id': dropoffStopId,
    'dropoff_stop_name': dropoffStopName,
    'pickup_latitude': pickupLatitude,
    'pickup_longitude': pickupLongitude,
    'passenger_current_latitude': passengerCurrentLatitude,
    'passenger_current_longitude': passengerCurrentLongitude,
    'passenger_last_location_update': passengerLastLocationUpdate?.toIso8601String(),
    'number_of_passengers': numberOfPassengers,
    'fare_amount': fareAmount,
    'payment_status': paymentStatus,
    'booking_status': bookingStatus,
    'is_payment_collected': isPaymentCollected,
  };
}
