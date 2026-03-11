import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../config/api_config.dart';
import '../models/driver.dart';
import '../services/offline_storage.dart';
import 'trip_setup_screen.dart';
import 'trip_history_screen.dart';
import 'login_screen.dart';

class DashboardScreen extends StatefulWidget {
  final Driver driver;

  const DashboardScreen({Key? key, required this.driver}) : super(key: key);

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  String _currentDate = '';
  Map<String, dynamic> _todaySummary = {
    'trips': 0,
    'passengers': 0,
    'revenue': '0',
  };
  bool _loadingSummary = true;

  @override
  void initState() {
    super.initState();
    _currentDate = DateFormat('EEEE, MMMM d, y').format(DateTime.now());
    _loadTodaySummary();
  }

  Future<void> _loadTodaySummary() async {
    try {
      setState(() => _loadingSummary = true);

      final url = Uri.parse(
          '${ApiConfig.baseUrl}bookings/driver/${widget.driver.driverId}/today-summary');

      print('📊 Fetching today summary: $url');

      final response = await http.get(url).timeout(
        const Duration(seconds: 10),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          setState(() {
            _todaySummary = data['data'];
            _loadingSummary = false;
          });
          print('✅ Today summary loaded: $_todaySummary');
        }
      }
    } catch (e) {
      print('❌ Error loading today summary: $e');
      setState(() => _loadingSummary = false);
    }
  }

  Future<void> _logout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Logout', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await OfflineStorage.clearDriver();
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const LoginScreen()),
        );
      }
    }
  }

  Future<void> _checkAndEndActiveTrip() async {
    try {
      final url = Uri.parse(
          '${ApiConfig.baseUrl}trips/driver/${widget.driver.driverId}/active');

      print('🔍 Checking for active trips: $url');

      final response = await http.get(url).timeout(
        const Duration(seconds: 10),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          if (!mounted) return;

          final confirm = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Active Trip Found'),
              content: const Text(
                  'You have an active trip running. Do you want to end it and start a new trip?'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context, true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                  ),
                  child: const Text('End & Start New'),
                ),
              ],
            ),
          );

          if (confirm == true) {
            final tripId = data['data']['trip_id'];
            final endUrl = Uri.parse('${ApiConfig.baseUrl}trips/$tripId/end');
            print('🛑 Ending active trip: $tripId');

            final endResponse = await http.put(endUrl);

            if (endResponse.statusCode == 200) {
              print('✅ Successfully ended trip: $tripId');
              if (!mounted) return;

              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Previous trip ended successfully'),
                  backgroundColor: Colors.green,
                  duration: Duration(seconds: 2),
                ),
              );

              _navigateToTripSetup();
            } else {
              throw Exception('Failed to end trip');
            }
          }
        } else {
          _navigateToTripSetup();
        }
      } else if (response.statusCode == 404) {
        print('✅ No active trip found, proceeding...');
        _navigateToTripSetup();
      } else {
        throw Exception('Failed to check active trips');
      }
    } catch (e) {
      print('❌ Error checking active trip: $e');
      _navigateToTripSetup();
    }
  }

  void _navigateToTripSetup() {
    if (!mounted) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => TripSetupScreen(
          driverId: widget.driver.driverId,
          busId: widget.driver.busId!,
        ),
      ),
    ).then((_) {
      // Refresh summary when returning from trip
      _loadTodaySummary();
    });
  }

  void _startNewTrip() async {
    if (widget.driver.busId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No bus assigned to this driver'),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 3),
        ),
      );
      return;
    }

    await _checkAndEndActiveTrip();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard'),
        backgroundColor: Colors.blue.shade700,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadTodaySummary,
            tooltip: 'Refresh',
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: _logout,
            tooltip: 'Logout',
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadTodaySummary,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.blue.shade700,
                  borderRadius: const BorderRadius.only(
                    bottomLeft: Radius.circular(24),
                    bottomRight: Radius.circular(24),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 35,
                          backgroundColor: Colors.white,
                          child: widget.driver.photoUrl != null
                              ? ClipOval(
                            child: Image.network(
                              widget.driver.photoUrl!,
                              width: 70,
                              height: 70,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) =>
                                  Icon(Icons.person,
                                      size: 40,
                                      color: Colors.blue.shade700),
                            ),
                          )
                              : Icon(Icons.person,
                              size: 40, color: Colors.blue.shade700),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.driver.name,
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'License: ${widget.driver.licenseNumber}',
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: Colors.white70,
                                ),
                              ),
                              if (widget.driver.busNumber != null)
                                Text(
                                  'Bus: ${widget.driver.busNumber}',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    color: Colors.white70,
                                  ),
                                )
                              else
                                Container(
                                  margin: const EdgeInsets.only(top: 4),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.orange.shade300,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text(
                                    'No Bus Assigned',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.calendar_today,
                              color: Colors.white, size: 18),
                          const SizedBox(width: 8),
                          Text(
                            _currentDate,
                            style: const TextStyle(color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    _ActionCard(
                      title: widget.driver.busId == null
                          ? 'No Bus Assigned'
                          : 'Start New Trip',
                      subtitle: widget.driver.busId == null
                          ? 'Contact admin to assign a bus'
                          : 'Begin your journey',
                      icon: Icons.play_circle_fill,
                      color: widget.driver.busId == null
                          ? Colors.grey
                          : Colors.green,
                      onTap: _startNewTrip,
                      enabled: widget.driver.busId != null,
                    ),
                    const SizedBox(height: 16),
                    _ActionCard(
                      title: 'Trip History',
                      subtitle: 'View past trips',
                      icon: Icons.history,
                      color: Colors.blue,
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                TripHistoryScreen(driver: widget.driver),
                          ),
                        );
                      },
                      enabled: true,
                    ),
                    const SizedBox(height: 16),
                    Card(
                      elevation: 2,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  "Today's Summary",
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                if (_loadingSummary)
                                  const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: [
                                _SummaryItem(
                                  label: 'Trips',
                                  value: '${_todaySummary['trips'] ?? 0}',
                                  icon: Icons.route,
                                  color: Colors.blue,
                                ),
                                _SummaryItem(
                                  label: 'Passengers',
                                  value: '${_todaySummary['passengers'] ?? 0}',
                                  icon: Icons.people,
                                  color: Colors.green,
                                ),
                                _SummaryItem(
                                  label: 'Revenue',
                                  value: 'Rs. ${_todaySummary['revenue'] ?? '0'}',
                                  icon: Icons.attach_money,
                                  color: Colors.orange,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final bool enabled;

  const _ActionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(12),
        child: Opacity(
          opacity: enabled ? 1.0 : 0.6,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: color, size: 32),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.arrow_forward_ios,
                  color: enabled ? Colors.grey.shade400 : Colors.grey.shade300,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SummaryItem extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _SummaryItem({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color, size: 28),
        ),
        const SizedBox(height: 8),
        Text(
          value,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: Colors.grey.shade600,
          ),
        ),
      ],
    );
  }
}
