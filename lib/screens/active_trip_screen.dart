import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';
import '../models/trip.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';
import '../models/trip.dart';
import '../models/route_stop.dart';
import '../models/passenger_booking.dart';

class ActiveTripScreen extends StatefulWidget {
  final Trip trip;
  final List<RouteStop> stops;

  const ActiveTripScreen({
    Key? key,
    required this.trip,
    required this.stops,
  }) : super(key: key);

  @override
  State<ActiveTripScreen> createState() => _ActiveTripScreenState();
}

class _ActiveTripScreenState extends State<ActiveTripScreen> {
  final ApiService _apiService = ApiService();
  final LocationService _locationService = LocationService();

  GoogleMapController? _mapController;
  Position? _currentPosition;
  Timer? _locationTimer;
  Timer? _bookingsTimer;

  Set<Marker> _markers = {};
  Set<Polyline> _polylines = {};

  // Booking data
  List<PassengerBooking> _bookings = [];
  int _totalPassengers = 0;
  double _totalRevenue = 0.0;
  int _waitingCount = 0;
  bool _isLoadingBookings = true;

  int _completedStopsCount = 0;
  bool _isEndingTrip = false;

  @override
  void initState() {
    super.initState();
    _initializeTrip();
    _loadBookings();
    _startBookingsPolling();
  }

  Future<void> _initializeTrip() async {
    await _locationService.requestPermission();

    // ✅ GET INITIAL LOCATION FIRST!
    try {
      final initialPosition = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      setState(() => _currentPosition = initialPosition);
      _updateBusMarker(initialPosition);
      print('✅ Initial GPS: ${initialPosition.latitude}, ${initialPosition.longitude}');

      // Move camera to driver's real location
      _mapController?.animateCamera(
        CameraUpdate.newLatLng(
          LatLng(initialPosition.latitude, initialPosition.longitude),
        ),
      );
    } catch (e) {
      print('❌ Could not get initial location: $e');
    }

    _startLocationTracking();
    _createRoutePolyline();

  }

  /// ✅ Load bookings from API
  Future<void> _loadBookings() async {
    setState(() => _isLoadingBookings = true);

    try {
      print('🔍 Loading bookings for trip: ${widget.trip.tripId}');

      // ✅ NEW API - Only needs trip_id!
      var result = await _apiService.getTripPassengers(widget.trip.tripId!);

      print('✅ API Response: $result');

      // ✅ Parse the new response format
      if (result.containsKey('data') && result['data'] != null) {
        List<dynamic> passengersData = result['data'] ?? [];

        setState(() {
          _bookings = passengersData
              .map((b) => PassengerBooking.fromJson(b))
              .toList();
          _totalPassengers = result['totalPassengers'] ?? 0;
          _totalRevenue = (result['totalRevenue'] ?? 0.0).toDouble();
          _waitingCount = result['waitingCount'] ?? 0;
          _isLoadingBookings = false;
        });

        print('✅ Loaded ${_bookings.length} bookings');
        print('   Total passengers: $_totalPassengers');
        print('   Total revenue: Rs. $_totalRevenue');
        print('   Waiting for payment: $_waitingCount');

        _createPassengerMarkers();
      } else {
        print('⚠️ No data in response');
        setState(() {
          _bookings = [];
          _totalPassengers = 0;
          _totalRevenue = 0.0;
          _waitingCount = 0;
          _isLoadingBookings = false;
        });
      }
    } catch (e) {
      print('❌ Error loading bookings: $e');
      setState(() {
        _bookings = [];
        _totalPassengers = 0;
        _totalRevenue = 0.0;
        _waitingCount = 0;
        _isLoadingBookings = false;
      });
    }
  }

  /// ✅ Poll bookings every 10 seconds
  void _startBookingsPolling() {
    _bookingsTimer = Timer.periodic(const Duration(seconds: 10), (timer) {
      _loadBookings();
    });
  }

  /// ✅ Create passenger markers on map
  void _createPassengerMarkers() {
    Set<Marker> passengerMarkers = {};

    for (var booking in _bookings) {
      double? lat = booking.pickupLatitude;
      double? lng = booking.pickupLongitude;

      // If booking doesn't have coordinates, try to find from stops
      if (lat == null || lng == null || lat == 0.0 || lng == 0.0) {
        try {
          final matchingStop = widget.stops.firstWhere(
                (stop) => stop.stopId == booking.pickupStopId,
          );
          lat = matchingStop.latitude;
          lng = matchingStop.longitude;
          print('📍 Using stop coordinates for booking ${booking.bookingId}: $lat, $lng');
        } catch (e) {
          print('⚠️ No stop found for booking ${booking.bookingId}');
          continue;
        }
      }

      // Only add marker if we have valid coordinates
      if (lat != null && lng != null && lat != 0.0 && lng != 0.0) {
        passengerMarkers.add(
          Marker(
            markerId: MarkerId('passenger_${booking.bookingId}'),
            position: LatLng(lat, lng),
            icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
            infoWindow: InfoWindow(
              title: booking.passengerName,
              snippet: '${booking.numberOfPassengers} passenger(s) - ${booking.pickupStopName}',
            ),
          ),
        );
      }
    }

    setState(() {
      _markers.removeWhere((m) => m.markerId.value.startsWith('passenger_'));
      _markers.addAll(passengerMarkers);
    });

    print('✅ Added ${passengerMarkers.length} passenger markers to map');
  }

  void _startLocationTracking() {
    _locationTimer = Timer.periodic(const Duration(seconds: 5), (timer) async {
      try {
        final position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
        );

        setState(() => _currentPosition = position);

        // Update bus marker
        _updateBusMarker(position);

        // Send to backend
        await _apiService.updateTripLocation(
          tripId: widget.trip.tripId!,
          latitude: position.latitude,
          longitude: position.longitude,
          speed: position.speed,
        );

        print('📍 Updated location: ${position.latitude}, ${position.longitude}, Speed: ${position.speed} m/s');

        // Move camera to follow bus
        _mapController?.animateCamera(
          CameraUpdate.newLatLng(
            LatLng(position.latitude, position.longitude),
          ),
        );
      } catch (e) {
        print('❌ Location error: $e');
      }
    });
  }

  void _updateBusMarker(Position position) {
    setState(() {
      _markers.removeWhere((m) => m.markerId.value == 'bus');
      _markers.add(
        Marker(
          markerId: const MarkerId('bus'),
          position: LatLng(position.latitude, position.longitude),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue),
          infoWindow: InfoWindow(
            title: 'Your Bus',
            snippet: '${(position.speed * 3.6).toStringAsFixed(1)} km/h',
          ),
          rotation: position.heading,
        ),
      );
    });
  }

  void _createRoutePolyline() {
    List<LatLng> polylineCoordinates = [];

    for (var stop in widget.stops) {
      if (stop.latitude != 0.0 && stop.longitude != 0.0) {
        polylineCoordinates.add(LatLng(stop.latitude, stop.longitude));
      }
    }

    setState(() {
      _polylines.add(
        Polyline(
          polylineId: const PolylineId('route'),
          points: polylineCoordinates,
          color: Colors.blue,
          width: 5,
        ),
      );
    });
  }


  Future<void> _markStopCompleted(int stopId) async {
    final success = await _apiService.markStopCompleted(widget.trip.tripId!, stopId);

    if (success) {
      setState(() => _completedStopsCount++);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✅ Stop marked as completed'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  Future<void> _endTrip() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('End Trip?'),
        content: const Text('Are you sure you want to end this trip?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('End Trip', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      setState(() => _isEndingTrip = true);

      final success = await _apiService.endTrip(widget.trip.tripId!);

      setState(() => _isEndingTrip = false);

      if (success && mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ Trip ended successfully'),
            backgroundColor: Colors.green,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('❌ Failed to end trip'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final allStopsCompleted = _completedStopsCount >= widget.stops.length;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Route ${widget.trip.routeNumber} - Active',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.green[700],
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadBookings,
            tooltip: 'Refresh bookings',
          ),
        ],
      ),
      body: Column(
        children: [
          // Trip Status Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.green[50],
              border: Border(bottom: BorderSide(color: Colors.green[200]!)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.green[100],
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(Icons.play_circle, color: Colors.green[700], size: 28),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Trip Active',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        'Speed: ${_currentPosition != null ? (_currentPosition!.speed * 3.6).toStringAsFixed(1) : '0.0'} km/h',
                        style: TextStyle(fontSize: 14, color: Colors.grey[600]),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Stats Cards
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: _buildStatCard(
                    icon: Icons.people,
                    label: 'Passengers',
                    value: '$_totalPassengers',
                    color: Colors.blue,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildStatCard(
                    icon: Icons.access_time,
                    label: 'Waiting',
                    value: '$_waitingCount',
                    color: Colors.orange,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildStatCard(
                    icon: Icons.attach_money,
                    label: 'Revenue',
                    value: 'Rs. ${_totalRevenue.toStringAsFixed(0)}',
                    color: Colors.green,
                  ),
                ),
              ],
            ),
          ),

          // Map
          Expanded(
            flex: 2,
            child: GoogleMap(
              initialCameraPosition: CameraPosition(
                target: _currentPosition != null
                    ? LatLng(_currentPosition!.latitude, _currentPosition!.longitude)  // ✅ Use real GPS!
                    : (widget.stops.isNotEmpty
                    ? LatLng(widget.stops.first.latitude, widget.stops.first.longitude)
                    : const LatLng(6.9271, 79.8612)),  // Default: Colombo
                zoom: 14,
              ),
              markers: _markers,
              polylines: _polylines,
              myLocationEnabled: true,
              myLocationButtonEnabled: true,
              onMapCreated: (controller) {
                _mapController = controller;
                // Move camera to current position after map is created
                if (_currentPosition != null) {
                  controller.animateCamera(
                    CameraUpdate.newLatLng(
                      LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
                    ),
                  );
                }
              },
            ),
          ),

          // Bookings Section
          Expanded(
            flex: 1,
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.grey[100],
                    border: Border(top: BorderSide(color: Colors.grey[300]!)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        allStopsCompleted
                            ? 'All stops completed'
                            : _bookings.isEmpty
                            ? 'No bookings yet'
                            : '${_bookings.length} Booking(s)',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (_isLoadingBookings)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                    ],
                  ),
                ),

                // Bookings List
                Expanded(
                  child: _bookings.isEmpty
                      ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.inbox, size: 48, color: Colors.grey[400]),
                        const SizedBox(height: 8),
                        Text(
                          'No bookings yet',
                          style: TextStyle(color: Colors.grey[600]),
                        ),
                      ],
                    ),
                  )
                      : ListView.builder(
                    padding: const EdgeInsets.all(8),
                    itemCount: _bookings.length,
                    itemBuilder: (context, index) {
                      final booking = _bookings[index];
                      return _buildBookingCard(booking);
                    },
                  ),
                ),
              ],
            ),
          ),

          // End Trip Button
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 4,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                onPressed: _isEndingTrip ? null : _endTrip,
                icon: _isEndingTrip
                    ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                )
                    : const Icon(Icons.stop_circle, color: Colors.white),
                label: Text(
                  _isEndingTrip ? 'Ending Trip...' : 'End Trip',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red[600],
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: 8),
            Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBookingCard(PassengerBooking booking) {
    final isPending = booking.paymentStatus == 'PENDING';

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 0),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: isPending ? Colors.orange[100] : Colors.green[100],
          child: Icon(
            isPending ? Icons.schedule : Icons.check_circle,
            color: isPending ? Colors.orange[700] : Colors.green[700],
          ),
        ),
        title: Text(
          booking.passengerName,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('📍 ${booking.pickupStopName}'),
            Text('📞 ${booking.passengerPhone}'),
            Text(
              '${booking.numberOfPassengers} passenger(s) • Rs. ${booking.fareAmount.toStringAsFixed(2)}',
              style: TextStyle(color: Colors.grey[600], fontSize: 12),
            ),
          ],
        ),
        trailing: isPending
            ? const Chip(
          label: Text('Waiting', style: TextStyle(fontSize: 11)),
          backgroundColor: Colors.orange,
          labelStyle: TextStyle(color: Colors.white),
        )
            : const Icon(Icons.check, color: Colors.green),
        isThreeLine: true,
      ),
    );
  }

  @override
  void dispose() {
    _locationTimer?.cancel();
    _bookingsTimer?.cancel();
    _mapController?.dispose();
    super.dispose();
  }
}
