import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:intl/intl.dart';
import '../models/driver.dart';
import '../config/api_config.dart';

class TripHistoryScreen extends StatefulWidget {
  final Driver driver;

  const TripHistoryScreen({Key? key, required this.driver}) : super(key: key);

  @override
  State<TripHistoryScreen> createState() => _TripHistoryScreenState();
}

class _TripHistoryScreenState extends State<TripHistoryScreen> {
  List<Map<String, dynamic>> _trips = [];
  bool _isLoading = true;
  String? _errorMessage;
  String _selectedFilter = 'All'; // All, Today, This Week, This Month

  @override
  void initState() {
    super.initState();
    _loadTripHistory();
  }

  Future<void> _loadTripHistory() async {
    if (widget.driver.busId == null) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'No bus assigned to this driver';
      });
      return;
    }

    try {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });

      // Fetch bookings for this bus
      final url = Uri.parse('${ApiConfig.baseUrl}bookings/bus/${widget.driver.busId}/history');

      print('📡 Fetching trip history: $url');

      final response = await http.get(url).timeout(
        const Duration(seconds: 10),
      );

      print('📊 Response status: ${response.statusCode}');
      print('📦 Response body: ${response.body}');

      if (response.statusCode == 200) {
        final data = json.decode(response.body);

        if (data['success'] == true) {
          List<dynamic> bookings = data['data'];

          // Group bookings by trip_id
          Map<int, List<Map<String, dynamic>>> tripGroups = {};

          for (var booking in bookings) {
            // ✅ SAFE PARSING: Handle null trip_id
            var tripIdValue = booking['trip_id'];
            if (tripIdValue == null) {
              print('⚠️ Skipping booking with null trip_id: ${booking['booking_id']}');
              continue; // Skip bookings without trip_id
            }

            int tripId = tripIdValue is int ? tripIdValue : int.parse(tripIdValue.toString());

            if (!tripGroups.containsKey(tripId)) {
              tripGroups[tripId] = [];
            }

            tripGroups[tripId]!.add(Map<String, dynamic>.from(booking));
          }

          // Create trip summary list
          List<Map<String, dynamic>> trips = [];

          tripGroups.forEach((tripId, bookings) {
            // Calculate trip summary
            int totalPassengers = 0;
            double totalRevenue = 0;
            String? routeNumber;
            String? tripDate;

            for (var booking in bookings) {
              // ✅ SAFE PARSING: Handle null or invalid values
              var passengersValue = booking['number_of_passengers'];
              if (passengersValue != null) {
                totalPassengers += passengersValue is int
                    ? passengersValue
                    : int.tryParse(passengersValue.toString()) ?? 1;
              } else {
                totalPassengers += 1;
              }

              var fareAmount = booking['fare_amount'];
              if (fareAmount != null) {
                if (fareAmount is String) {
                  totalRevenue += double.tryParse(fareAmount) ?? 0;
                } else if (fareAmount is num) {
                  totalRevenue += fareAmount.toDouble();
                }
              }

              // Get route info from first booking
              if (routeNumber == null) {
                var routeId = booking['route_id'];
                if (routeId != null) {
                  routeNumber = 'Route $routeId';
                }
              }

              // Get trip date
              if (tripDate == null && booking['created_at'] != null) {
                tripDate = booking['created_at'];
              }
            }

            trips.add({
              'trip_id': tripId,
              'route_number': routeNumber ?? 'Unknown Route',
              'passengers': totalPassengers,
              'revenue': totalRevenue,
              'date': tripDate ?? DateTime.now().toIso8601String(),
              'booking_count': bookings.length,
            });
          });

          // Sort by date (newest first)
          trips.sort((a, b) {
            try {
              DateTime dateA = DateTime.parse(a['date']);
              DateTime dateB = DateTime.parse(b['date']);
              return dateB.compareTo(dateA);
            } catch (e) {
              return 0;
            }
          });

          setState(() {
            _trips = trips;
            _isLoading = false;
          });

          print('✅ Loaded ${trips.length} trips from ${bookings.length} bookings');
        } else {
          throw Exception(data['message'] ?? 'Failed to load bookings');
        }
      } else if (response.statusCode == 404) {
        setState(() {
          _trips = [];
          _isLoading = false;
        });
      } else {
        throw Exception('Server error: ${response.statusCode}');
      }
    } catch (e) {
      print('❌ Error loading trip history: $e');
      setState(() {
        _isLoading = false;
        _errorMessage = 'Failed to load trip history: ${e.toString()}';
      });
    }
  }

  List<Map<String, dynamic>> _getFilteredTrips() {
    if (_selectedFilter == 'All') return _trips;

    DateTime now = DateTime.now();
    DateTime startDate;

    switch (_selectedFilter) {
      case 'Today':
        startDate = DateTime(now.year, now.month, now.day);
        break;
      case 'This Week':
        startDate = now.subtract(Duration(days: now.weekday - 1));
        startDate = DateTime(startDate.year, startDate.month, startDate.day);
        break;
      case 'This Month':
        startDate = DateTime(now.year, now.month, 1);
        break;
      default:
        return _trips;
    }

    return _trips.where((trip) {
      try {
        DateTime tripDate = DateTime.parse(trip['date']);
        return tripDate.isAfter(startDate);
      } catch (e) {
        return false;
      }
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final filteredTrips = _getFilteredTrips();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Trip History'),
        backgroundColor: Colors.blue.shade700,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadTripHistory,
          ),
        ],
      ),
      body: Column(
        children: [
          // Date Filter
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.grey.shade100,
            child: Row(
              children: [
                const Icon(Icons.filter_list, color: Colors.grey),
                const SizedBox(width: 12),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: ['All', 'Today', 'This Week', 'This Month']
                          .map((filter) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(filter),
                          selected: _selectedFilter == filter,
                          onSelected: (selected) {
                            if (selected) {
                              setState(() {
                                _selectedFilter = filter;
                              });
                            }
                          },
                          selectedColor: Colors.blue.shade700,
                          labelStyle: TextStyle(
                            color: _selectedFilter == filter
                                ? Colors.white
                                : Colors.black,
                          ),
                        ),
                      ))
                          .toList(),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Trip List
          Expanded(
            child: _isLoading
                ? const Center(
              child: CircularProgressIndicator(),
            )
                : _errorMessage != null
                ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.error_outline,
                      size: 64, color: Colors.red.shade300),
                  const SizedBox(height: 16),
                  Text(
                    _errorMessage!,
                    style: const TextStyle(color: Colors.red),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: _loadTripHistory,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            )
                : filteredTrips.isEmpty
                ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.history,
                    size: 80,
                    color: Colors.grey.shade400,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'No trips found',
                    style: TextStyle(
                      fontSize: 18,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _selectedFilter == 'All'
                        ? 'Your completed trips will appear here'
                        : 'No trips in selected period',
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey.shade500,
                    ),
                  ),
                ],
              ),
            )
                : RefreshIndicator(
              onRefresh: _loadTripHistory,
              child: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: filteredTrips.length,
                itemBuilder: (context, index) {
                  final trip = filteredTrips[index];
                  return _TripCard(trip: trip);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TripCard extends StatelessWidget {
  final Map<String, dynamic> trip;

  const _TripCard({required this.trip});

  @override
  Widget build(BuildContext context) {
    DateTime? tripDate;
    try {
      tripDate = DateTime.parse(trip['date']);
    } catch (e) {
      tripDate = DateTime.now();
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: InkWell(
        onTap: () {
          // Future: Navigate to trip details
        },
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade100,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.route,
                      color: Colors.blue.shade700,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          trip['route_number'] ?? 'Unknown Route',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          DateFormat('MMM d, y • h:mm a').format(tripDate),
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.green.shade100,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'Trip #${trip['trip_id']}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.green.shade800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(height: 1),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _InfoChip(
                    icon: Icons.people,
                    label: 'Passengers',
                    value: '${trip['passengers']}',
                    color: Colors.blue,
                  ),
                  _InfoChip(
                    icon: Icons.confirmation_number,
                    label: 'Bookings',
                    value: '${trip['booking_count']}',
                    color: Colors.orange,
                  ),
                  _InfoChip(
                    icon: Icons.attach_money,
                    label: 'Revenue',
                    value: 'Rs. ${trip['revenue'].toStringAsFixed(0)}',
                    color: Colors.green,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _InfoChip({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: Colors.grey.shade600,
          ),
        ),
      ],
    );
  }
}
