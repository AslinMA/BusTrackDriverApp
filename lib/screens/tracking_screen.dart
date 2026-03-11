import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import '../services/api_service.dart';
import '../models/passenger_booking.dart';
import 'passengers_screen.dart';
import 'payment_collection_screen.dart';
import 'dart:ui' as ui;

class TrackingScreen extends StatefulWidget {
  final int tripId;
  final String routeNumber;
  final Future<void> Function() onRefresh;
  final void Function({required int totalPassengers, required int waitingCount, required double totalRevenue}) onUpdate;

  const TrackingScreen({
    Key? key,
    required this.tripId,
    required this.routeNumber,
    required this.onRefresh,
    required this.onUpdate,
  }) : super(key: key);

  @override
  State<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends State<TrackingScreen> {
  final ApiService apiService = ApiService();
  GoogleMapController? mapController;
  Position? currentPosition;
  Timer? locationTimer;
  Timer? passengerUpdateTimer;

  int totalPassengers = 0;
  int waitingCount = 0;
  double totalRevenue = 0.0;
  double currentSpeed = 0.0;
  bool isLoading = true;

  List<PassengerBooking> passengers = <PassengerBooking>[];
  final Set<Marker> markers = {};
  final Set<Polyline> polylines = {};

  // ✅ Custom marker icons
  BitmapDescriptor? busIcon;
  BitmapDescriptor? passengerWaitingIcon;

  @override
  void initState() {
    super.initState();
    initialize();
  }

  Future<void> initialize() async {
    print('🚀 TrackingScreen initialize() STARTED');
    await _createCustomIcons();

    await requestLocationPermission();
    await loadPassengers();
    startLocationUpdates();
    _startPassengerLocationUpdates();
  }

  Future<void> _createCustomIcons() async {
    try {
      print('🔨 Creating custom icons...');
      busIcon = await _createMarkerIcon(Icons.directions_bus, Colors.orange);
      passengerWaitingIcon = await _createMarkerIcon(Icons.person, Colors.blue);
      print('✅ Custom marker icons created: bus=$busIcon, passenger=$passengerWaitingIcon');
    } catch (e, stackTrace) {
      print('❌ Custom icon creation FAILED: $e');
      print(stackTrace);
      // Fallback to default colored markers
      busIcon = BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange);
      passengerWaitingIcon = BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue);
      print('⚠️ Using fallback default markers instead of custom icons');
    }
  }

  Future<BitmapDescriptor> _createMarkerIcon(IconData icon, Color color) async {
    try {
      const double size = 80.0; // Smaller size

      final pictureRecorder = ui.PictureRecorder();
      final canvas = Canvas(pictureRecorder);

      // Background circle
      final paint = Paint()..color = color.withOpacity(0.9);
      canvas.drawCircle(const Offset(size / 2, size / 2), size / 2, paint);

      // White border
      final borderPaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4;
      canvas.drawCircle(const Offset(size / 2, size / 2), size / 2, borderPaint);

      // Icon text
      final textPainter = TextPainter(textDirection: ui.TextDirection.ltr);
      textPainter.text = TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontSize: size * 0.5,
          fontFamily: icon.fontFamily ?? 'MaterialIcons',
          color: Colors.white,
          fontWeight: FontWeight.bold,
        ),
      );
      textPainter.layout();
      textPainter.paint(
        canvas,
        Offset((size - textPainter.width) / 2, (size - textPainter.height) / 2),
      );

      final picture = pictureRecorder.endRecording();
      final image = await picture.toImage(size.toInt(), size.toInt());
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);

      return BitmapDescriptor.fromBytes(bytes!.buffer.asUint8List());
    } catch (e) {
      print('❌ Marker icon error: $e');
      // Ultra-safe fallback
      return BitmapDescriptor.defaultMarker;
    }
  }

  Future<void> requestLocationPermission() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      showError('Location services are disabled');
      return;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        showError('Location permissions are denied');
        return;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      showError('Location permissions are permanently denied');
      return;
    }
  }

  Future<void> loadPassengers() async {
    try {
      print('📥 Loading passengers for trip ${widget.tripId}');

      // ✅ NO MORE DATE PARAMETER NEEDED! Just trip_id
      final result = await apiService.getTripPassengers(widget.tripId);

      if (!mounted) return;

      print('🔍 DEBUG: result keys = ${result.keys}');
      print('🔍 DEBUG: result = $result');

      // ✅ Safe null check for 'data' key
      if (result.containsKey('data') && result['data'] != null) {
        totalPassengers = result['totalPassengers'] ?? 0;
        waitingCount = result['waitingCount'] ?? 0;
        totalRevenue = (result['totalRevenue'] ?? 0.0).toDouble();

        // ✅ Safe parsing with explicit null checks
        var rawData = result['data'];
        List<dynamic> rawBookings = [];

        if (rawData is List) {
          rawBookings = rawData;
        } else {
          print('⚠️ WARNING: data is not a List! Type: ${rawData.runtimeType}');
          rawBookings = [];
        }

        print('\n🔍 RAW BOOKINGS BREAKDOWN:');
        for (var i = 0; i < rawBookings.length; i++) {
          var b = rawBookings[i];
          if (b != null) {
            print('   [$i] ${b['passenger_name'] ?? "Unknown"}');
            print('       Status: ${b['booking_status'] ?? "N/A"}, Payment: ${b['payment_status'] ?? "N/A"}');
            print('       Collected: ${b['is_payment_collected'] ?? false}');
            print('       GPS: lat=${b['passenger_current_latitude']}, lng=${b['passenger_current_longitude']}');
          }
        }
        print('');

        // ✅ Safe parsing - GUARANTEED non-null list
        List<PassengerBooking> parsedPassengers = rawBookings
            .where((b) => b != null && b is Map<String, dynamic>)
            .map((b) {
          try {
            return PassengerBooking.fromJson(b as Map<String, dynamic>);
          } catch (e, stackTrace) {
            print('⚠️ Error parsing booking: $e');
            print('⚠️ Stack trace: $stackTrace');
            print('   Booking data: $b');
            return null;
          }
        })
            .where((p) => p != null)
            .cast<PassengerBooking>()
            .toList();

        // ✅ Ensure never null
        setState(() {
          passengers = parsedPassengers;
          isLoading = false;
        });

        print('✅ Loaded ${passengers.length} passengers');
        print('   Total: $totalPassengers, Waiting: $waitingCount, Revenue: Rs. $totalRevenue');

        for (var p in passengers) {
          print('   📋 Passenger: ${p.passengerName}');
          print('      GPS: lat=${p.passengerCurrentLatitude ?? "null"}, lng=${p.passengerCurrentLongitude ?? "null"}');
          print('      Pickup stop: ${p.pickupStopName}');
          print('      Payment: ${p.paymentStatus}, Collected: ${p.isPaymentCollected}');
        }

        _updateAllMarkers();

        widget.onUpdate(
          totalPassengers: totalPassengers,
          waitingCount: waitingCount,
          totalRevenue: totalRevenue,
        );
      } else {
        print('⚠️ No data received or data is null');

        setState(() {
          totalPassengers = 0;
          waitingCount = 0;
          totalRevenue = 0.0;
          passengers = <PassengerBooking>[];
          isLoading = false;
        });

        widget.onUpdate(
          totalPassengers: 0,
          waitingCount: 0,
          totalRevenue: 0.0,
        );
      }
    } catch (e, stackTrace) {
      print('❌ Error loading passengers: $e');
      print('Stack trace: $stackTrace');

      if (mounted) {
        setState(() {
          passengers = <PassengerBooking>[];
          totalPassengers = 0;
          waitingCount = 0;
          totalRevenue = 0.0;
          isLoading = false;
        });
      }
    }
  }

  void startLocationUpdates() {
    locationTimer = Timer.periodic(const Duration(seconds: 10), (timer) async {
      try {
        final pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
        );

        if (!mounted) return;

        setState(() {
          currentPosition = pos;
          currentSpeed = pos.speed * 3.6;
        });

        _updateCameraPosition();

        await apiService.updateTripLocation(
          tripId: widget.tripId,
          latitude: pos.latitude,
          longitude: pos.longitude,
          speed: currentSpeed,
        );

        _updateAllMarkers();

        print('📍 Driver GPS: ${pos.latitude}, ${pos.longitude}, speed: ${currentSpeed.toStringAsFixed(1)} km/h');
      } catch (e) {
        print('❌ Location update error: $e');
      }
    });
  }

  // ✅ Periodically refresh passenger locations
  void _startPassengerLocationUpdates() {
    passengerUpdateTimer = Timer.periodic(const Duration(seconds: 15), (timer) async {
      print('🔄 Refreshing passenger locations...');
      await loadPassengers();
    });
  }

  void _updateAllMarkers() {
    print('\n🗺️ ========== GPS MARKERS DEBUG START ==========');
    print('🔍 ICON STATUS: busIcon=${busIcon != null ? "OK" : "NULL"}, passengerWaitingIcon=${passengerWaitingIcon != null ? "OK" : "NULL"}');

    markers.clear();

    // 1. BUS MARKER - ALWAYS SHOW
    if (currentPosition != null) {
      print('🚌 BUS LOCATION: ${currentPosition!.latitude}, ${currentPosition!.longitude}');
      print('🚌 BUS ICON: ${busIcon != null ? "CUSTOM" : "DEFAULT ORANGE"}');
      markers.add(Marker(
        markerId: const MarkerId('bus'),
        position: LatLng(currentPosition!.latitude, currentPosition!.longitude),
        icon: busIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
        infoWindow: const InfoWindow(title: '🚌 Your Bus'),
      ));
    } else {
      print('❌ NO BUS LOCATION');
    }

    // 2. PASSENGER MARKERS
    int passengerCount = 0;
    for (var passenger in passengers) {
      print('📋 PASSENGER: ${passenger.passengerName} (booking ${passenger.bookingId})');
      print('   GPS: ${passenger.passengerCurrentLatitude ?? "NULL"}');
      print('   PICKUP: ${passenger.pickupLatitude}, ${passenger.pickupLongitude}');

      // PRIORITY #1: LIVE GPS (even emulator default)
      if (passenger.passengerCurrentLatitude != null &&
          passenger.passengerCurrentLongitude != null) {
        print('✅ ADDING GPS MARKER at ${passenger.passengerCurrentLatitude}, ${passenger.passengerCurrentLongitude}');
        print('✅ GPS ICON: ${passengerWaitingIcon != null ? "CUSTOM BLUE" : "DEFAULT BLUE"}');
        markers.add(Marker(
          markerId: MarkerId('gps_${passenger.bookingId}'),
          position: LatLng(passenger.passengerCurrentLatitude!, passenger.passengerCurrentLongitude!),
          icon: passengerWaitingIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue),
          infoWindow: InfoWindow(
            title: '👤 ${passenger.passengerName}',
            snippet: 'Live GPS • Rs${passenger.fareAmount}',
          ),
        ));
        passengerCount++;
      }
      // PRIORITY #2: PICKUP STOP - SHOW EVEN IF 0.0 (for testing)
      else if (passenger.pickupLatitude != null && passenger.pickupLongitude != null) {
        print('📍 ADDING PICKUP MARKER at ${passenger.pickupLatitude}, ${passenger.pickupLongitude}');
        print('📍 PICKUP ICON: ${passengerWaitingIcon != null ? "CUSTOM BLUE" : "DEFAULT AZURE"}');
        markers.add(Marker(
          markerId: MarkerId('stop_${passenger.bookingId}'),
          position: LatLng(passenger.pickupLatitude!, passenger.pickupLongitude!),
          icon: passengerWaitingIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
          infoWindow: InfoWindow(title: '${passenger.passengerName} - ${passenger.pickupStopName}'),
        ));
        passengerCount++;
      } else {
        print('❌ NO LOCATION for ${passenger.passengerName}');
      }
    }

    print('🎯 FINAL: ${markers.length} markers total (bus: ${currentPosition != null ? 1 : 0}, passengers: $passengerCount)');
    print('🗺️ ========== GPS MARKERS DEBUG END ==========');

    if (mounted) setState(() {});
  }

  void _updateCameraPosition() {
    if (mapController == null) return;

    // ✅ FIX: If no markers, just center on driver
    if (markers.isEmpty) {
      print('⚠️ No markers to display');
      return;
    }

    // ✅ FIX: If only bus marker, center on it
    if (markers.length == 1 && currentPosition != null) {
      mapController?.animateCamera(
        CameraUpdate.newLatLngZoom(
          LatLng(currentPosition!.latitude, currentPosition!.longitude),
          15,
        ),
      );
      return;
    }

    try {
      // Calculate bounds to include all markers
      double minLat = double.infinity;
      double maxLat = -double.infinity;
      double minLng = double.infinity;
      double maxLng = -double.infinity;

      for (var marker in markers) {
        minLat = marker.position.latitude < minLat ? marker.position.latitude : minLat;
        maxLat = marker.position.latitude > maxLat ? marker.position.latitude : maxLat;
        minLng = marker.position.longitude < minLng ? marker.position.longitude : minLng;
        maxLng = marker.position.longitude > maxLng ? marker.position.longitude : maxLng;
      }

      // Add padding
      double latPadding = (maxLat - minLat) * 0.3;
      double lngPadding = (maxLng - minLng) * 0.3;

      LatLngBounds bounds = LatLngBounds(
        southwest: LatLng(minLat - latPadding, minLng - lngPadding),
        northeast: LatLng(maxLat + latPadding, maxLng + lngPadding),
      );

      mapController?.animateCamera(CameraUpdate.newLatLngBounds(bounds, 50));
    } catch (e) {
      print('❌ Error updating camera: $e');
      // Fallback: center on driver
      if (currentPosition != null) {
        mapController?.animateCamera(
          CameraUpdate.newLatLngZoom(
            LatLng(currentPosition!.latitude, currentPosition!.longitude),
            15,
          ),
        );
      }
    }
  }


  @override
  void dispose() {
    locationTimer?.cancel();
    passengerUpdateTimer?.cancel();
    mapController?.dispose();
    super.dispose();
  }

  void showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Route ${widget.routeNumber} - Active'),
        backgroundColor: Colors.green,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () async {
              await widget.onRefresh();
              await loadPassengers();
            },
          ),
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
        child: Column(
          children: [
            Container(
              margin: const EdgeInsets.all(16),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.green.shade200),
              ),
              child: Row(
                children: [
                  const Icon(Icons.check_circle, color: Colors.green, size: 32),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Trip Active', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        Text('Speed: ${currentSpeed.toStringAsFixed(1)} km/h', style: TextStyle(color: Colors.grey.shade700)),
                      ],
                    ),
                  ),
                  const Icon(Icons.location_on, color: Colors.green, size: 32),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(child: buildStatCard('Passengers', totalPassengers.toString(), Icons.people, Colors.blue)),
                  const SizedBox(width: 12),
                  Expanded(child: buildStatCard('Waiting', waitingCount.toString(), Icons.access_time, Colors.orange)),
                  const SizedBox(width: 12),
                  Expanded(child: buildStatCard('Revenue', 'Rs. ${totalRevenue.toStringAsFixed(0)}', Icons.attach_money, Colors.green)),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // ✅ Map showing driver and waiting passengers
            if (currentPosition != null)
              Container(
                height: 350,
                margin: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade300, width: 2),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: GoogleMap(
                    initialCameraPosition: CameraPosition(
                      target: LatLng(currentPosition!.latitude, currentPosition!.longitude),
                      zoom: 15,
                    ),
                    onMapCreated: (c) {
                      mapController = c;
                      Future.delayed(const Duration(milliseconds: 500), () {
                        _updateCameraPosition();
                      });
                    },
                    markers: markers,
                    polylines: polylines,
                    myLocationEnabled: false,
                    myLocationButtonEnabled: true,
                    zoomControlsEnabled: true,
                    compassEnabled: true,
                  ),
                ),
              ),

            const SizedBox(height: 12),

            // ✅ Legend
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildLegendItem(Icons.directions_bus, Colors.orange, 'Your Bus'),
                    _buildLegendItem(Icons.person, Colors.blue, 'Waiting Passengers'),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => PassengersScreen(passengers: passengers, onRefresh: loadPassengers)),
                        ).then((_) => loadPassengers());
                      },
                      icon: const Icon(Icons.people),
                      label: const Text('View Passengers'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blue,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: waitingCount > 0
                          ? () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => PaymentCollectionScreen(passengers: passengers, onUpdate: loadPassengers)),
                        ).then((_) => loadPassengers());
                      }
                          : null,
                      icon: const Icon(Icons.payment),
                      label: Text('Collect Payment ($waitingCount)'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.orange,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            if (passengers.isEmpty)
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text('No bookings yet', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
              ),

            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  // ✅ Legend item widget
  Widget _buildLegendItem(IconData icon, Color color, String label) {
    return Row(
      children: [
        Icon(icon, color: color, size: 16),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
        ),
      ],
    );
  }

  Widget buildStatCard(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(height: 8),
          Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
        ],
      ),
    );
  }
}
