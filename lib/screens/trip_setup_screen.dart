import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../config/api_config.dart';
import '../models/bus_route.dart';
import '../models/route_stop.dart';
import '../models/bus_availability.dart';
import '../models/trip.dart';
import 'tracking_screen.dart';

class TripSetupScreen extends StatefulWidget {
  final int driverId;
  final int busId;

  const TripSetupScreen({
    Key? key,
    required this.driverId,
    required this.busId,
  }) : super(key: key);

  @override
  TripSetupScreenState createState() => TripSetupScreenState();
}

class TripSetupScreenState extends State<TripSetupScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  bool isStartingTrip = false;

  List<BusRoute> routes = [];
  BusRoute? selectedRoute;

  List<RouteStop> routeStops = [];
  List<RouteStop> _originalRouteStops = [];

  BusAvailability? busAvailability;
  bool isLoading = true;
  String? errorMessage;

  String _selectedDirection = 'forward'; // forward | reverse

  @override
  void initState() {
    super.initState();
    loadInitialData();
  }

  void showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  Future<void> loadInitialData() async {
    await Future.wait([loadRoutes(), loadBusAvailability()]);
  }

  Future<void> loadRoutes() async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}routes');
      print('🔍 Fetching routes from $url');

      final response = await http.get(url).timeout(
        const Duration(seconds: 10),
        onTimeout: () {
          print('❌ TIMEOUT: Could not connect to server');
          throw Exception('Server timeout - check your internet');
        },
      );

      print('✅ Response status: ${response.statusCode}');
      print('✅ Response body: ${response.body}');

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          setState(() {
            routes = (data['data'] as List)
                .map((route) => BusRoute.fromJson(route))
                .toList();
            isLoading = false;
          });
          print('✅ Loaded ${routes.length} routes');
        }
      } else {
        throw Exception('Server returned ${response.statusCode}');
      }
    } catch (e) {
      print('❌ Routes error: $e');
      if (mounted) {
        setState(() {
          errorMessage = 'Failed to connect: $e';
          isLoading = false;
        });
      }
    }
  }

  Future<void> loadBusAvailability() async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}bookings/seats/${widget.busId}');
      print('Fetching availability from $url');
      final response = await http.get(url).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && mounted) {
          setState(() {
            busAvailability = BusAvailability.fromJson(data['data']);
          });
        }
      }
    } catch (e) {
      print('Availability error: $e');
    }
  }

  Future<void> loadRouteStops(int routeId) async {
    try {
      print('=== LOADING STOPS ===');
      print('Route ID: $routeId');

      // ✅ FIXED: route_id matches your backend
      final url = Uri.parse('${ApiConfig.baseUrl}stops?route_id=$routeId');
      print('Fetching stops from $url');

      final response = await http.get(url).timeout(const Duration(seconds: 10));
      print('Response status: ${response.statusCode}');

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        print('Parsed data - success: ${data['success']}');
        print('Parsed data - count: ${data['count']}');

        if (data['success'] == true) {
          final stopsList = data['data'] as List;
          print('Stops list length: ${stopsList.length}');

          if (stopsList.isEmpty) {
            print('⚠️ WARNING: No stops returned from API for route_id=$routeId');
          } else {
            print('First stop JSON: ${stopsList[0]}');
          }

          List<RouteStop> parsedStops = [];
          for (var stopJson in stopsList) {
            try {
              final stop = RouteStop.fromJson(stopJson);
              parsedStops.add(stop);
              print('✅ Parsed stop: ${stop.stopName} (ID: ${stop.stopId}, Seq: ${stop.sequence})');
            } catch (e) {
              print('❌ Failed to parse stop: $stopJson');
              print('Error: $e');
            }
          }

          parsedStops.sort((a, b) {
            if (a.sequence > 0 && b.sequence > 0) {
              return a.sequence.compareTo(b.sequence);
            }
            return a.stopId.compareTo(b.stopId);
          });

          final normalized = _normalizeStops(parsedStops);

          setState(() {
            _originalRouteStops = normalized;
          });

          _applySelectedDirection();

          print('✅ Successfully loaded ${routeStops.length} stops');
          print('Stops: ${routeStops.map((s) => s.stopName).join(', ')}');
          print('=== LOADING COMPLETE ===');
        } else {
          print('❌ Failed to load stops - Status: ${response.statusCode}');
        }
      }
    } catch (e, stackTrace) {
      print('=== ERROR ===');
      print('Stops loading error: $e');
      print('Stack trace: $stackTrace');
      print('=== ERROR END ===');
    }
  }

  List<RouteStop> _normalizeStops(List<RouteStop> stops) {
    return List.generate(stops.length, (index) {
      final stop = stops[index];
      return RouteStop(
        stopId: stop.stopId,
        stopName: stop.stopName,
        sequence: index + 1,
        latitude: stop.latitude,
        longitude: stop.longitude,
      );
    });
  }

  void _applySelectedDirection() {
    if (_originalRouteStops.isEmpty) {
      setState(() {
        routeStops = [];
      });
      return;
    }

    List<RouteStop> ordered = List.from(_originalRouteStops);

    if (_selectedDirection == 'reverse') {
      ordered = ordered.reversed.toList();
    }

    ordered = _normalizeStops(ordered);

    setState(() {
      routeStops = ordered;
    });

    print('✅ Applied direction: $_selectedDirection');
    print('✅ Visible stops: ${routeStops.map((s) => s.stopName).join(' -> ')}');
  }

  String get _forwardDirectionLabel {
    if (_originalRouteStops.length < 2) return 'Forward';
    return '${_originalRouteStops.first.stopName} → ${_originalRouteStops.last.stopName}';
  }

  String get _reverseDirectionLabel {
    if (_originalRouteStops.length < 2) return 'Reverse';
    return '${_originalRouteStops.last.stopName} → ${_originalRouteStops.first.stopName}';
  }

  Future<void> saveCustomStopsToDatabase(List<RouteStop> stops) async {
    if (selectedRoute == null) return;

    try {
      final customStops = stops.where((stop) => stop.stopId <= 0).toList();
      if (customStops.isEmpty) {
        print('No custom stops to save');
        return;
      }

      print('Saving ${customStops.length} custom stops to database...');

      for (var stop in customStops) {
        final insertUrl = Uri.parse('${ApiConfig.baseUrl}stops');
        final response = await http.post(
          insertUrl,
          headers: {'Content-Type': 'application/json'},
          body: json.encode({
            // ✅ FIXED: match your backend stopController
            'stop_name': stop.stopName,
            'latitude': stop.latitude,
            'longitude': stop.longitude,
            'route_id': selectedRoute!.routeId,
            'sequence': stop.sequence,
          }),
        );

        if (response.statusCode == 201 || response.statusCode == 200) {
          final newStop = json.decode(response.body);

          // ✅ FIXED: backend returns stop_id
          final newStopId = newStop['data']['stop_id'];
          print('✅ Saved custom stop: ${stop.stopName} with ID $newStopId');

          final index = stops.indexOf(stop);
          if (index != -1) {
            stops[index] = RouteStop(
              stopId: newStopId,
              stopName: stop.stopName,
              sequence: stop.sequence,
              latitude: stop.latitude,
              longitude: stop.longitude,
            );
          }
        }
      }

      print('✅ All custom stops saved to database');
    } catch (e) {
      print('Error saving custom stops: $e');
    }
  }

  void showEditStopsSheet() {
    List<RouteStop> tempStops = List.from(routeStops);
    List<RouteStop> availableStops = List.from(routeStops);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setModalState) {
            return DraggableScrollableSheet(
              initialChildSize: 0.9,
              minChildSize: 0.5,
              maxChildSize: 0.95,
              expand: false,
              builder: (context, scrollController) {
                return Container(
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                  ),
                  child: Column(
                    children: [
                      Container(
                        margin: const EdgeInsets.symmetric(vertical: 12),
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            const Icon(Icons.edit_location, color: Colors.blue),
                            const SizedBox(width: 12),
                            const Text(
                              'Edit Route Stops',
                              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.blue.shade50,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                '${tempStops.length} stops',
                                style: TextStyle(
                                  color: Colors.blue.shade700,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            if (availableStops.isNotEmpty)
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: () => showAddStopDialog(
                                    context,
                                    availableStops,
                                    tempStops,
                                    setModalState,
                                  ),
                                  icon: const Icon(Icons.add, size: 18),
                                  label: const Text('Add Stop'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.green,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                  ),
                                ),
                              ),
                            if (availableStops.isNotEmpty) const SizedBox(width: 8),
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () => showAddCustomStopDialog(
                                  context,
                                  tempStops,
                                  setModalState,
                                ),
                                icon: const Icon(Icons.edit_location, size: 18),
                                label: Text(availableStops.isEmpty ? 'Add Stop' : 'Custom'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.blue,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ReorderableListView.builder(
                          scrollController: scrollController,
                          itemCount: tempStops.length,
                          onReorder: (oldIndex, newIndex) {
                            setModalState(() {
                              if (newIndex > oldIndex) newIndex--;
                              final item = tempStops.removeAt(oldIndex);
                              tempStops.insert(newIndex, item);

                              tempStops = List.generate(tempStops.length, (i) {
                                final stop = tempStops[i];
                                return RouteStop(
                                  stopId: stop.stopId,
                                  stopName: stop.stopName,
                                  sequence: i + 1,
                                  latitude: stop.latitude,
                                  longitude: stop.longitude,
                                );
                              });
                            });
                          },
                          itemBuilder: (context, index) {
                            final stop = tempStops[index];
                            final isCustom = stop.stopId <= 0;

                            return Card(
                              key: ValueKey('${stop.stopId}_$index'),
                              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: isCustom
                                      ? Colors.blue.shade100
                                      : Colors.grey.shade100,
                                  child: Text(
                                    '${index + 1}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: isCustom
                                          ? Colors.blue.shade700
                                          : Colors.grey.shade700,
                                    ),
                                  ),
                                ),
                                title: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        stop.stopName,
                                        style: const TextStyle(fontWeight: FontWeight.w500),
                                      ),
                                    ),
                                    if (isCustom)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.blue.shade50,
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        child: Text(
                                          'Custom',
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: Colors.blue.shade700,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.edit, size: 20, color: Colors.blue),
                                      onPressed: () => showEditStopNameDialog(
                                        context,
                                        stop,
                                        tempStops,
                                        index,
                                        setModalState,
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete, size: 20, color: Colors.red),
                                      onPressed: () {
                                        setModalState(() {
                                          tempStops.removeAt(index);
                                          tempStops = List.generate(tempStops.length, (i) {
                                            final stop = tempStops[i];
                                            return RouteStop(
                                              stopId: stop.stopId,
                                              stopName: stop.stopName,
                                              sequence: i + 1,
                                              latitude: stop.latitude,
                                              longitude: stop.longitude,
                                            );
                                          });
                                        });
                                      },
                                    ),
                                    const Icon(Icons.drag_handle, color: Colors.grey),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.05),
                              blurRadius: 10,
                              offset: const Offset(0, -2),
                            ),
                          ],
                        ),
                        child: SafeArea(
                          child: ElevatedButton(
                            onPressed: () async {
                              showDialog(
                                context: context,
                                barrierDismissible: false,
                                builder: (context) =>
                                const Center(child: CircularProgressIndicator()),
                              );

                              await saveCustomStopsToDatabase(tempStops);

                              if (mounted) Navigator.pop(context);

                              final normalized = _normalizeStops(tempStops);

                              setState(() {
                                if (_selectedDirection == 'forward') {
                                  _originalRouteStops = normalized;
                                } else {
                                  _originalRouteStops =
                                      _normalizeStops(normalized.reversed.toList());
                                }
                                _applySelectedDirection();
                              });

                              if (mounted) {
                                Navigator.pop(context);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Saved ${routeStops.length} stops'),
                                    backgroundColor: Colors.green,
                                  ),
                                );
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.blue,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text(
                              'Save Changes',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  void showAddStopDialog(
      BuildContext context,
      List<RouteStop> availableStops,
      List<RouteStop> tempStops,
      StateSetter setModalState,
      ) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Add Stop'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: availableStops.length,
              itemBuilder: (context, index) {
                final stop = availableStops[index];
                final isAdded = tempStops.any((s) => s.stopId == stop.stopId);

                return ListTile(
                  leading: Icon(
                    isAdded ? Icons.check_circle : Icons.add_circle_outline,
                    color: isAdded ? Colors.grey : Colors.green,
                  ),
                  title: Text(stop.stopName),
                  enabled: !isAdded,
                  onTap: isAdded
                      ? null
                      : () {
                    setModalState(() {
                      tempStops.add(
                        RouteStop(
                          stopId: stop.stopId,
                          stopName: stop.stopName,
                          sequence: tempStops.length + 1,
                          latitude: stop.latitude,
                          longitude: stop.longitude,
                        ),
                      );
                    });
                    Navigator.pop(dialogContext);
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
          ],
        );
      },
    );
  }

  void showAddCustomStopDialog(
      BuildContext context,
      List<RouteStop> tempStops,
      StateSetter setModalState,
      ) {
    final nameController = TextEditingController();

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Add Custom Stop'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'Stop Name',
                  hintText: 'Enter stop name',
                  prefixIcon: Icon(Icons.location_on),
                  border: OutlineInputBorder(),
                ),
                textCapitalization: TextCapitalization.words,
                autofocus: true,
              ),
              const SizedBox(height: 12),
              Text(
                'Custom stops will be saved when you click "Save Changes"',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                if (nameController.text.trim().isNotEmpty) {
                  setModalState(() {
                    tempStops.add(
                      RouteStop(
                        stopId: -DateTime.now().millisecondsSinceEpoch,
                        stopName: nameController.text.trim(),
                        sequence: tempStops.length + 1,
                        latitude: 0.0,
                        longitude: 0.0,
                      ),
                    );
                  });

                  Navigator.pop(dialogContext);

                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Added "${nameController.text.trim()}" - save changes to keep it',
                      ),
                      backgroundColor: Colors.green,
                      duration: const Duration(seconds: 3),
                    ),
                  );
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Please enter a stop name'),
                      backgroundColor: Colors.red,
                      duration: Duration(seconds: 2),
                    ),
                  );
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: Colors.blue),
              child: const Text('Add'),
            ),
          ],
        );
      },
    );
  }

  void showEditStopNameDialog(
      BuildContext context,
      RouteStop stop,
      List<RouteStop> tempStops,
      int index,
      StateSetter setModalState,
      ) {
    final nameController = TextEditingController(text: stop.stopName);

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Edit Stop Name'),
          content: TextField(
            controller: nameController,
            decoration: const InputDecoration(
              labelText: 'Stop Name',
              border: OutlineInputBorder(),
            ),
            textCapitalization: TextCapitalization.words,
            autofocus: true,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                if (nameController.text.trim().isNotEmpty) {
                  setModalState(() {
                    tempStops[index] = RouteStop(
                      stopId: stop.stopId,
                      stopName: nameController.text.trim(),
                      sequence: stop.sequence,
                      latitude: stop.latitude,
                      longitude: stop.longitude,
                    );
                  });
                  Navigator.pop(dialogContext);
                }
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
  }

  void showEditSeatsDialog() {
    final seatsController = TextEditingController(
      text: busAvailability?.totalSeats.toString() ?? '40',
    );

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Edit Bus Capacity'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: seatsController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Total Seats',
                  hintText: 'Enter total seats',
                  prefixIcon: Icon(Icons.event_seat),
                  border: OutlineInputBorder(),
                ),
                autofocus: true,
              ),
              const SizedBox(height: 12),
              Text(
                'This will update the bus capacity',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                final newSeats = int.tryParse(seatsController.text);
                if (newSeats != null && newSeats > 0) {
                  setState(() {
                    busAvailability = BusAvailability(
                      busId: busAvailability!.busId,
                      totalSeats: newSeats,
                      availableSeats:
                      newSeats -
                          (busAvailability!.totalSeats - busAvailability!.availableSeats),
                      bookedSeats:
                      busAvailability!.totalSeats - busAvailability!.availableSeats,
                    );
                  });

                  Navigator.pop(context);

                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Bus capacity updated to $newSeats seats'),
                      backgroundColor: Colors.green,
                    ),
                  );
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Please enter a valid number'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
  }

  Future<void> startTrip() async {
    if (selectedRoute == null) {
      showError('Please select a route');
      return;
    }

    if (routeStops.isEmpty) {
      showError('Please add at least one stop');
      return;
    }

    setState(() => isStartingTrip = true);

    try {
      final url = Uri.parse('${ApiConfig.baseUrl}trips/start');
      print('Sending request to $url');

      final body = json.encode({
        'driver_id': widget.driverId,
        'bus_id': widget.busId,
        'route_id': selectedRoute!.routeId,
        'route_number': selectedRoute!.routeNumber,
        'start_time': DateTime.now().toIso8601String(),
        'total_seats': busAvailability?.totalSeats ?? 45,
        'direction': _selectedDirection, // optional, backend can ignore safely
        'stops': routeStops
            .map((stop) => {
          'stop_id': stop.stopId,
          'stop_name': stop.stopName,
          'sequence': stop.sequence,
          'latitude': stop.latitude,
          'longitude': stop.longitude,
        })
            .toList(),
      });

      print('Request body: $body');

      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: body,
      );

      print('Response status: ${response.statusCode}');
      print('Response body: ${response.body}');

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = json.decode(response.body);

        if (data['success'] == true) {
          if (mounted) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (context) {
                  final trip = Trip.fromJson(data['data']);

                  return TrackingScreen(
                    tripId: trip.tripId!,
                    routeId: trip.routeId,
                    driverId: widget.driverId,
                    routeNumber: trip.routeNumber,
                    onRefresh: () async {},
                    onUpdate: ({
                      required int totalPassengers,
                      required int waitingCount,
                      required double totalRevenue,
                    }) {},
                  );
                },
              ),
            );
          }
        }
      } else {
        final error = json.decode(response.body);
        throw Exception(error['error'] ?? 'Failed to start trip');
      }
    } catch (e) {
      print('Start trip error: $e');
      showError('Failed to start trip: $e');
    } finally {
      if (mounted) {
        setState(() => isStartingTrip = false);
      }
    }
  }

  Widget buildDirectionSelection() {
    if (_originalRouteStops.length < 2) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Select Direction',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            RadioListTile<String>(
              value: 'forward',
              groupValue: _selectedDirection,
              contentPadding: EdgeInsets.zero,
              title: Text(_forwardDirectionLabel),
              onChanged: (value) {
                if (value == null) return;
                setState(() {
                  _selectedDirection = value;
                });
                _applySelectedDirection();
              },
            ),
            RadioListTile<String>(
              value: 'reverse',
              groupValue: _selectedDirection,
              contentPadding: EdgeInsets.zero,
              title: Text(_reverseDirectionLabel),
              onChanged: (value) {
                if (value == null) return;
                setState(() {
                  _selectedDirection = value;
                });
                _applySelectedDirection();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget buildRouteSelection() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Select Route',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<BusRoute>(
              value: selectedRoute,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.route),
              ),
              hint: const Text('Choose a route'),
              items: routes.map((route) {
                return DropdownMenuItem(
                  value: route,
                  child: Text(
                    '${route.routeNumber} - ${route.routeName}',
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                );
              }).toList(),
              onChanged: (route) {
                setState(() {
                  selectedRoute = route;
                  _selectedDirection = 'forward';
                  routeStops = [];
                  _originalRouteStops = [];
                });

                if (route != null) {
                  loadRouteStops(route.routeId);
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget buildSeatAvailability() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                buildSeatInfo('Available', busAvailability!.availableSeats, Colors.green),
                buildSeatInfo('Occupied', busAvailability!.bookedSeats, Colors.orange),
                buildSeatInfo('Total', busAvailability!.totalSeats, Colors.blue),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget buildSeatInfo(String label, int count, Color color) {
    return Column(
      children: [
        Text(
          '$count',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        Text(
          label,
          style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
        ),
      ],
    );
  }

  Widget buildRouteStops() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Route Stops',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${routeStops.length} stops',
                        style: TextStyle(
                          color: Colors.blue.shade700,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(Icons.edit),
                      onPressed: showEditStopsSheet,
                      color: Colors.blue,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (routeStops.isEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'No stops added yet. Tap edit to add stops.',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
              )
            else
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: routeStops.length,
                itemBuilder: (context, index) {
                  final stop = routeStops[index];
                  final isCustom = stop.stopId <= 0;

                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor:
                      isCustom ? Colors.blue.shade100 : Colors.grey.shade100,
                      child: Text('${index + 1}'),
                    ),
                    title: Row(
                      children: [
                        Expanded(child: Text(stop.stopName)),
                        if (isCustom)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.blue.shade50,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              'Custom',
                              style: TextStyle(
                                fontSize: 10,
                                color: Colors.blue.shade700,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                    trailing: const Icon(Icons.location_on, color: Colors.blue),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Setup Trip'),
        backgroundColor: Colors.blue,
        elevation: 0,
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : errorMessage != null
          ? Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text(errorMessage!, style: const TextStyle(color: Colors.red)),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                setState(() {
                  isLoading = true;
                  errorMessage = null;
                });
                loadInitialData();
              },
              child: const Text('Retry'),
            ),
          ],
        ),
      )
          : SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            buildRouteSelection(),
            const SizedBox(height: 16),
            if (selectedRoute != null && _originalRouteStops.length >= 2) ...[
              buildDirectionSelection(),
              const SizedBox(height: 16),
            ],
            if (busAvailability != null) ...[
              buildSeatAvailability(),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: showEditSeatsDialog,
                icon: const Icon(Icons.edit, size: 18),
                label: const Text('Change Bus Capacity'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.blue,
                  side: BorderSide(color: Colors.blue.shade300),
                  padding: const EdgeInsets.symmetric(
                    vertical: 12,
                    horizontal: 16,
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            if (selectedRoute != null) buildRouteStops(),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: isStartingTrip ? null : startTrip,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: isStartingTrip
                  ? const SizedBox(
                height: 22,
                width: 22,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                ),
              )
                  : const Text(
                'Start Trip',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}