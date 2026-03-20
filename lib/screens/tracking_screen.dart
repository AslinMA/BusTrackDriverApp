import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';

import '../services/api_service.dart';
import '../models/passenger_booking.dart';
import 'passengers_screen.dart';
import 'payment_collection_screen.dart';
import 'add_walkin_passenger_screen.dart';
import 'pickup_requests_screen.dart';

class TrackingScreen extends StatefulWidget {
  final int tripId;
  final int routeId;
  final int driverId;
  final String routeNumber;
  final Future<void> Function() onRefresh;
  final void Function({
  required int totalPassengers,
  required int waitingCount,
  required double totalRevenue,
  }) onUpdate;

  const TrackingScreen({
    Key? key,
    required this.tripId,
    required this.routeId,
    required this.driverId,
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

  int pendingPickupRequests = 0;
  int totalWaitingPickupPassengers = 0;

  List<PassengerBooking> passengers = <PassengerBooking>[];
  List<dynamic> tripStops = [];

  final Set<Marker> markers = {};
  final Set<Polyline> polylines = {};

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
    await loadTripStops();
    await loadPassengers();
    await loadPickupSummary();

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
      busIcon = BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange);
      passengerWaitingIcon = BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue);
      print('⚠️ Using fallback default markers instead of custom icons');
    }
  }

  Future<BitmapDescriptor> _createMarkerIcon(IconData icon, Color color) async {
    try {
      const double size = 80.0;

      final pictureRecorder = ui.PictureRecorder();
      final canvas = Canvas(pictureRecorder);

      final paint = Paint()..color = color.withOpacity(0.9);
      canvas.drawCircle(const Offset(size / 2, size / 2), size / 2, paint);

      final borderPaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4;
      canvas.drawCircle(const Offset(size / 2, size / 2), size / 2, borderPaint);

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
      return BitmapDescriptor.defaultMarker;
    }
  }

  Future<void> requestLocationPermission() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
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
    }
  }

  Future<void> loadPassengers() async {
    try {
      print('📥 Loading passengers for trip ${widget.tripId}');

      final result = await apiService.getTripPassengers(widget.tripId);

      if (!mounted) return;

      print('🔍 DEBUG: result keys = ${result.keys}');
      print('🔍 DEBUG: result = $result');

      if (result.containsKey('data') && result['data'] != null) {
        totalPassengers = result['totalPassengers'] ?? 0;
        waitingCount = result['waitingCount'] ?? 0;
        totalRevenue = (result['totalRevenue'] ?? 0.0).toDouble();

        final rawData = result['data'];
        List<dynamic> rawBookings = [];

        if (rawData is List) {
          rawBookings = rawData;
        } else {
          print('⚠️ WARNING: data is not a List! Type: ${rawData.runtimeType}');
        }

        print('\n🔍 RAW BOOKINGS BREAKDOWN:');
        for (var i = 0; i < rawBookings.length; i++) {
          final b = rawBookings[i];
          if (b != null) {
            print('   [$i] ${b['passenger_name'] ?? "Unknown"}');
            print('       Status: ${b['booking_status'] ?? "N/A"}, Payment: ${b['payment_status'] ?? "N/A"}');
            print('       Collected: ${b['is_payment_collected'] ?? false}');
            print('       GPS: lat=${b['passenger_current_latitude']}, lng=${b['passenger_current_longitude']}');
          }
        }
        print('');

        final parsedPassengers = rawBookings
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

        setState(() {
          passengers = parsedPassengers;
          isLoading = false;
        });

        print('✅ Loaded ${passengers.length} passengers');
        print('   Total: $totalPassengers, Waiting: $waitingCount, Revenue: Rs. $totalRevenue');

        for (final p in passengers) {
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

  Future<void> loadTripStops() async {
    try {
      final stops = await apiService.getTripStops(widget.tripId);

      if (!mounted) return;

      setState(() {
        tripStops = stops;
      });

      print('✅ Loaded ${tripStops.length} trip stops');
    } catch (e) {
      print('❌ Error loading trip stops: $e');
    }
  }

  Future<void> loadPickupSummary() async {
    try {
      final result = await apiService.getPickupRequestSummary(widget.routeId);

      if (!mounted) return;

      setState(() {
        pendingPickupRequests = result['pending_requests'] ?? 0;
        totalWaitingPickupPassengers = result['total_waiting_passengers'] ?? 0;
      });

      print('✅ Pickup summary loaded: requests=$pendingPickupRequests passengers=$totalWaitingPickupPassengers');
    } catch (e) {
      print('❌ Error loading pickup summary: $e');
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

  void _startPassengerLocationUpdates() {
    passengerUpdateTimer = Timer.periodic(const Duration(seconds: 15), (timer) async {
      print('🔄 Refreshing passenger locations...');
      await loadPassengers();
      await loadPickupSummary();
    });
  }

  void _updateAllMarkers() {
    print('\n🗺️ ========== GPS MARKERS DEBUG START ==========');
    print('🔍 ICON STATUS: busIcon=${busIcon != null ? "OK" : "NULL"}, passengerWaitingIcon=${passengerWaitingIcon != null ? "OK" : "NULL"}');

    markers.clear();

    if (currentPosition != null) {
      print('🚌 BUS LOCATION: ${currentPosition!.latitude}, ${currentPosition!.longitude}');
      print('🚌 BUS ICON: ${busIcon != null ? "CUSTOM" : "DEFAULT ORANGE"}');

      markers.add(
        Marker(
          markerId: const MarkerId('bus'),
          position: LatLng(currentPosition!.latitude, currentPosition!.longitude),
          icon: busIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
          infoWindow: const InfoWindow(title: '🚌 Your Bus'),
        ),
      );
    } else {
      print('❌ NO BUS LOCATION');
    }

    int passengerCount = 0;
    for (final passenger in passengers) {
      print('📋 PASSENGER: ${passenger.passengerName} (booking ${passenger.bookingId})');
      print('   GPS: ${passenger.passengerCurrentLatitude ?? "NULL"}');
      print('   PICKUP: ${passenger.pickupLatitude}, ${passenger.pickupLongitude}');

      if (passenger.passengerCurrentLatitude != null &&
          passenger.passengerCurrentLongitude != null) {
        print('✅ ADDING GPS MARKER at ${passenger.passengerCurrentLatitude}, ${passenger.passengerCurrentLongitude}');

        markers.add(
          Marker(
            markerId: MarkerId('gps_${passenger.bookingId}'),
            position: LatLng(
              passenger.passengerCurrentLatitude!,
              passenger.passengerCurrentLongitude!,
            ),
            icon: passengerWaitingIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue),
            infoWindow: InfoWindow(
              title: '👤 ${passenger.passengerName}',
              snippet: 'Live GPS • Rs${passenger.fareAmount}',
            ),
          ),
        );
        passengerCount++;
      } else if (passenger.pickupLatitude != null && passenger.pickupLongitude != null) {
        print('📍 ADDING PICKUP MARKER at ${passenger.pickupLatitude}, ${passenger.pickupLongitude}');

        markers.add(
          Marker(
            markerId: MarkerId('stop_${passenger.bookingId}'),
            position: LatLng(passenger.pickupLatitude!, passenger.pickupLongitude!),
            icon: passengerWaitingIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
            infoWindow: InfoWindow(
              title: '${passenger.passengerName} - ${passenger.pickupStopName}',
            ),
          ),
        );
        passengerCount++;
      } else {
        print('❌ NO LOCATION for ${passenger.passengerName}');
      }
    }

    print('🎯 FINAL: ${markers.length} markers total (bus: ${currentPosition != null ? 1 : 0}, passengers: $passengerCount)');
    print('🗺️ ========== GPS MARKERS DEBUG END ==========');

    if (mounted) {
      setState(() {});
    }
  }

  void _updateCameraPosition() {
    if (mapController == null) return;

    if (markers.isEmpty) {
      print('⚠️ No markers to display');
      return;
    }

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
      double minLat = double.infinity;
      double maxLat = -double.infinity;
      double minLng = double.infinity;
      double maxLng = -double.infinity;

      for (final marker in markers) {
        minLat = marker.position.latitude < minLat ? marker.position.latitude : minLat;
        maxLat = marker.position.latitude > maxLat ? marker.position.latitude : maxLat;
        minLng = marker.position.longitude < minLng ? marker.position.longitude : minLng;
        maxLng = marker.position.longitude > maxLng ? marker.position.longitude : maxLng;
      }

      final latPadding = (maxLat - minLat) * 0.3;
      final lngPadding = (maxLng - minLng) * 0.3;

      final bounds = LatLngBounds(
        southwest: LatLng(minLat - latPadding, minLng - lngPadding),
        northeast: LatLng(maxLat + latPadding, maxLng + lngPadding),
      );

      mapController?.animateCamera(CameraUpdate.newLatLngBounds(bounds, 50));
    } catch (e) {
      print('❌ Error updating camera: $e');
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

  void showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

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
          Text(
            value,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    locationTimer?.cancel();
    passengerUpdateTimer?.cancel();
    mapController?.dispose();
    super.dispose();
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
              await loadPickupSummary();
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
                        const Text(
                          'Trip Active',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          'Speed: ${currentSpeed.toStringAsFixed(1)} km/h',
                          style: TextStyle(color: Colors.grey.shade700),
                        ),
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
                  Expanded(
                    child: buildStatCard(
                      'Passengers',
                      totalPassengers.toString(),
                      Icons.people,
                      Colors.blue,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: buildStatCard(
                      'Waiting',
                      waitingCount.toString(),
                      Icons.access_time,
                      Colors.orange,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: buildStatCard(
                      'Revenue',
                      'Rs. ${totalRevenue.toStringAsFixed(0)}',
                      Icons.attach_money,
                      Colors.green,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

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
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.teal.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.teal.shade200),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.notifications_active, color: Colors.teal, size: 30),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Pickup Demand',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$pendingPickupRequests pending requests • $totalWaitingPickupPassengers waiting passengers',
                            style: TextStyle(color: Colors.grey.shade700),
                          ),
                        ],
                      ),
                    ),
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
                          MaterialPageRoute(
                            builder: (context) => PassengersScreen(
                              passengers: passengers,
                              onRefresh: loadPassengers,
                            ),
                          ),
                        ).then((_) => loadPassengers());
                      },
                      icon: const Icon(Icons.people),
                      label: const Text('View Passengers'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blue,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        final result = await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => AddWalkInPassengerScreen(
                              tripId: widget.tripId,
                              tripStops: tripStops,
                            ),
                          ),
                        );

                        if (result == true) {
                          await loadPassengers();
                        }
                      },
                      icon: const Icon(Icons.person_add),
                      label: const Text('Add Walk-in Passenger'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.purple,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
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
                          MaterialPageRoute(
                            builder: (context) => PaymentCollectionScreen(
                              passengers: passengers,
                              onUpdate: loadPassengers,
                            ),
                          ),
                        ).then((_) => loadPassengers());
                      }
                          : null,
                      icon: const Icon(Icons.payment),
                      label: Text('Collect Payment ($waitingCount)'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.orange,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => PickupRequestsScreen(
                              tripId: widget.tripId,
                              routeId: widget.routeId,
                              driverId: widget.driverId,
                            ),
                          ),
                        );
                        await loadPickupSummary();
                      },
                      icon: const Icon(Icons.notifications_active),
                      label: const Text('Pickup Requests'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.teal,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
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
                child: const Text(
                  'No bookings yet',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey),
                ),
              ),

            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}