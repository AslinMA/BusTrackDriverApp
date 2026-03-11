import 'package:http/http.dart' as http;
import 'dart:convert';
import '../config/api_config.dart';
import '../models/driver.dart';

class ApiService {
  final String baseUrl = ApiConfig.baseUrl;

  /// Login driver
  Future<Driver?> loginDriver(String licenseNumber) async {
    try {
      final url = Uri.parse('${baseUrl}drivers/login');
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'license_number': licenseNumber}),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          return Driver.fromJson(data['data']);
        }
      }
      return null;
    } catch (e) {
      print('❌ Login error: $e');
      return null;
    }
  }

  /// Start a trip
  Future<Map<String, dynamic>> startTrip(Map<String, dynamic> tripData) async {
    try {
      final url = Uri.parse('${baseUrl}trips/start');
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: json.encode(tripData),
      ).timeout(const Duration(seconds: 15));

      return json.decode(response.body);
    } catch (e) {
      print('❌ Start trip error: $e');
      rethrow;
    }
  }

  /// Update trip location
  Future<bool> updateTripLocation({
    required int tripId,
    required double latitude,
    required double longitude,
    required double speed,
  }) async {
    try {
      final url = Uri.parse('${baseUrl}trips/$tripId/location');
      final response = await http.put(
        url,
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'latitude': latitude,
          'longitude': longitude,
          'speed': speed,
        }),
      ).timeout(const Duration(seconds: 10));

      return response.statusCode == 200;
    } catch (e) {
      print('❌ Update location error: $e');
      return false;
    }
  }

  /// Send location update (wrapper for updateTripLocation)
  Future<bool> sendLocationUpdate(
      int tripId,
      double latitude,
      double longitude,
      double speed,
      ) async {
    return await updateTripLocation(
      tripId: tripId,
      latitude: latitude,
      longitude: longitude,
      speed: speed,
    );
  }

  /// Mark stop as completed
  Future<bool> markStopCompleted(int tripId, int stopId) async {
    try {
      final url = Uri.parse('${baseUrl}trips/$tripId/stops/$stopId/complete');
      final response = await http.put(url).timeout(const Duration(seconds: 10));

      return response.statusCode == 200;
    } catch (e) {
      print('❌ Mark stop error: $e');
      return false;
    }
  }

  /// End trip
  Future<bool> endTrip(int tripId) async {
    try {
      final url = Uri.parse('${baseUrl}trips/$tripId/end');
      print('🛑 Ending trip $tripId');
      print('🔗 Full URL: $url');

      final response = await http.put(url).timeout(const Duration(seconds: 15));

      print('📡 End trip response status: ${response.statusCode}');
      print('📦 Response body: ${response.body}');

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          print('✅ Trip ended successfully');
          return true;
        }
      }

      print('❌ Failed to end trip - Status: ${response.statusCode}');
      return false;
    } catch (e) {
      print('❌ End trip error: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>> getTripPassengers(int tripId) async {
    try {
      print('🔍 ========== START getTripPassengers ==========');
      print('🔍 Trip ID: $tripId');
      final url = Uri.parse('${baseUrl}bookings/trip/$tripId');
      print('🔍 Fetching from: $url');

      final response = await http.get(url).timeout(const Duration(seconds: 10));
      print('📡 Response status: ${response.statusCode}');

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        print('✅ JSON decoded successfully');

        if (data['success'] == true) {
          print('✅ API success = true');

          // ✅ FIX: Handle BOTH response formats!
          List<dynamic> passengers = [];
          int totalPassengers = 0;
          double totalRevenue = 0.0;
          int waitingCount = 0;

          // Format 1: Backend sends stats + passengers array
          if (data['data'] is List) {
            passengers = data['data'];
            totalPassengers = data['totalPassengers'] ?? passengers.length;
            totalRevenue = (data['totalRevenue'] ?? 0.0).toDouble();
            waitingCount = data['waitingCount'] ?? 0;
          }
          // Format 2: Backend sends direct array
          else if (data['passengers'] != null) {
            passengers = data['passengers'];
            totalPassengers = data['stats']?['total_passengers'] ?? passengers.length;
            totalRevenue = (data['stats']?['total_revenue'] ?? 0.0).toDouble();
            waitingCount = data['stats']?['waiting_count'] ?? 0;
          }

          print('✅ Total passengers: $totalPassengers');
          print('✅ Passengers array length: ${passengers.length}');

          return {
            'success': true,
            'data': passengers,  // ✅ Always array!
            'totalPassengers': totalPassengers,
            'totalRevenue': totalRevenue,
            'waitingCount': waitingCount,
          };
        }
      }
      return _emptyBookingsResponse();
    } catch (e) {
      print('❌ ERROR: $e');
      return _emptyBookingsResponse();
    }
  }

  Map<String, dynamic> _emptyBookingsResponse() {
    return {
      'success': true,
      'data': [],
      'totalPassengers': 0,
      'totalRevenue': 0.0,
      'waitingCount': 0,
    };
  }

  /// Mark payment as collected
  Future<bool> markPaymentCollected(int bookingId) async {
    try {
      final url = Uri.parse('${baseUrl}bookings/$bookingId/payment');
      final response = await http.put(
        url,
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'payment_status': 'PAID',
          'is_payment_collected': true,
        }),
      ).timeout(const Duration(seconds: 10));

      print('📡 Payment update response: ${response.statusCode}');

      if (response.statusCode == 200) {
        print('✅ Payment marked as collected for booking $bookingId');
        return true;
      }

      print('❌ Failed to mark payment - Status: ${response.statusCode}');
      return false;
    } catch (e) {
      print('❌ Payment update error: $e');
      return false;
    }
  }

  /// Get active trip for driver
  Future<Map<String, dynamic>?> getActiveTrip(int driverId) async {
    try {
      final url = Uri.parse('${baseUrl}trips/driver/$driverId/active');
      final response = await http.get(url).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          return data['data'];
        }
      }
      return null;
    } catch (e) {
      print('❌ Get active trip error: $e');
      return null;
    }
  }
}
