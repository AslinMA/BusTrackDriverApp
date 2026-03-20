import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/driver.dart';
import '../services/api_service.dart';
import '../services/offline_storage.dart';
import 'login_screen.dart';
import 'trip_history_screen.dart';
import 'trip_setup_screen.dart';

class DashboardScreen extends StatefulWidget {
  final Driver driver;

  const DashboardScreen({Key? key, required this.driver}) : super(key: key);

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final ApiService _apiService = ApiService();

  String _currentDate = '';
  bool _loadingSummary = true;

  Map<String, dynamic> _todaySummary = {
    'trips': 0,
    'passengers': 0,
    'revenue': '0.00',
    'bookings': 0,
    'pending_payments': 0,
    'walk_in_bookings': 0,
    'walk_in_passengers': 0,
    'walk_in_revenue': '0.00',
    'app_bookings': 0,
    'app_passengers': 0,
    'app_revenue': '0.00',
  };

  @override
  void initState() {
    super.initState();
    _currentDate = DateFormat('EEEE, MMMM d, y').format(DateTime.now());
    _loadTodaySummary();
  }

  Future<void> _loadTodaySummary() async {
    try {
      setState(() => _loadingSummary = true);

      final summary =
      await _apiService.getDriverTodaySummary(widget.driver.driverId);

      if (!mounted) return;

      setState(() {
        _todaySummary = summary;
        _loadingSummary = false;
      });

      print('✅ Today summary loaded: $_todaySummary');
    } catch (e) {
      print('❌ Error loading today summary: $e');
      if (mounted) {
        setState(() => _loadingSummary = false);
      }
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
      final activeTrip = await _apiService.getActiveTrip(widget.driver.driverId);

      if (activeTrip != null) {
        if (!mounted) return;

        final confirm = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Active Trip Found'),
            content: const Text(
              'You already have an active trip. Do you want to end it and start a new one?',
            ),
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
          final tripId = activeTrip['trip_id'];
          final success = await _apiService.endTrip(tripId);

          if (success) {
            if (!mounted) return;

            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Previous trip ended successfully'),
                backgroundColor: Colors.green,
              ),
            );

            _navigateToTripSetup();
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Failed to end current trip'),
                backgroundColor: Colors.red,
              ),
            );
          }
        }
      } else {
        _navigateToTripSetup();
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
      _loadTodaySummary();
    });
  }

  void _startNewTrip() async {
    if (widget.driver.busId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No bus assigned to this driver'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    await _checkAndEndActiveTrip();
  }

  int _intValue(String key) => int.tryParse('${_todaySummary[key] ?? 0}') ?? 0;

  String _moneyValue(String key) {
    final value = _todaySummary[key];
    if (value == null) return '0.00';
    return value.toString();
  }

  @override
  Widget build(BuildContext context) {
    final trips = _intValue('trips');
    final passengers = _intValue('passengers');
    final bookings = _intValue('bookings');
    final pendingPayments = _intValue('pending_payments');

    final walkInPassengers = _intValue('walk_in_passengers');
    final walkInBookings = _intValue('walk_in_bookings');
    final appPassengers = _intValue('app_passengers');
    final appBookings = _intValue('app_bookings');

    final revenue = _moneyValue('revenue');
    final walkInRevenue = _moneyValue('walk_in_revenue');
    final appRevenue = _moneyValue('app_revenue');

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
                              errorBuilder: (context, error, stackTrace) {
                                return Icon(
                                  Icons.person,
                                  size: 40,
                                  color: Colors.blue.shade700,
                                );
                              },
                            ),
                          )
                              : Icon(
                            Icons.person,
                            size: 40,
                            color: Colors.blue.shade700,
                          ),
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
                                  "Today's Earnings Dashboard",
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                if (_loadingSummary)
                                  const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 16),

                            Row(
                              children: [
                                Expanded(
                                  child: _MetricCard(
                                    title: 'Trips',
                                    value: '$trips',
                                    icon: Icons.route,
                                    color: Colors.blue,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _MetricCard(
                                    title: 'Passengers',
                                    value: '$passengers',
                                    icon: Icons.people,
                                    color: Colors.green,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),

                            Row(
                              children: [
                                Expanded(
                                  child: _MetricCard(
                                    title: 'Revenue',
                                    value: 'Rs. $revenue',
                                    icon: Icons.attach_money,
                                    color: Colors.orange,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _MetricCard(
                                    title: 'Pending',
                                    value: '$pendingPayments',
                                    icon: Icons.pending_actions,
                                    color: Colors.red,
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 16),
                            const Divider(),
                            const SizedBox(height: 12),

                            const Text(
                              'Booking Source Split',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 12),

                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.purple.shade50,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.purple.shade100),
                              ),
                              child: Column(
                                children: [
                                  _summaryRow(
                                    'Walk-in Bookings',
                                    '$walkInBookings',
                                  ),
                                  const SizedBox(height: 8),
                                  _summaryRow(
                                    'Walk-in Passengers',
                                    '$walkInPassengers',
                                  ),
                                  const SizedBox(height: 8),
                                  _summaryRow(
                                    'Walk-in Revenue',
                                    'Rs. $walkInRevenue',
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 12),

                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.teal.shade50,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.teal.shade100),
                              ),
                              child: Column(
                                children: [
                                  _summaryRow(
                                    'App Bookings',
                                    '$appBookings',
                                  ),
                                  const SizedBox(height: 8),
                                  _summaryRow(
                                    'App Passengers',
                                    '$appPassengers',
                                  ),
                                  const SizedBox(height: 8),
                                  _summaryRow(
                                    'App Revenue',
                                    'Rs. $appRevenue',
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 12),

                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: _summaryRow(
                                'Total Bookings Today',
                                '$bookings',
                                valueStyle: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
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

  Widget _summaryRow(String label, String value, {TextStyle? valueStyle}) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: Colors.grey.shade700,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Text(
          value,
          style: valueStyle ??
              const TextStyle(
                fontWeight: FontWeight.bold,
              ),
        ),
      ],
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

class _MetricCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _MetricCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.18)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(height: 10),
          Text(
            value,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey.shade700,
            ),
          ),
        ],
      ),
    );
  }
}