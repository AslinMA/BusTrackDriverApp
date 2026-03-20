import 'package:flutter/material.dart';
import '../services/api_service.dart';

class AddWalkInPassengerScreen extends StatefulWidget {
  final int tripId;
  final List<dynamic> tripStops;

  const AddWalkInPassengerScreen({
    super.key,
    required this.tripId,
    required this.tripStops,
  });

  @override
  State<AddWalkInPassengerScreen> createState() => _AddWalkInPassengerScreenState();
}

class _AddWalkInPassengerScreenState extends State<AddWalkInPassengerScreen> {
  final ApiService _apiService = ApiService();

  final TextEditingController passengerCountController =
  TextEditingController(text: '1');
  final TextEditingController passengerNameController = TextEditingController();
  final TextEditingController phoneController = TextEditingController();

  int? pickupStopId;
  int? dropoffStopId;

  bool loading = false;
  bool fareLoading = false;

  double? totalFare;
  double? farePerPassenger;

  @override
  void dispose() {
    passengerCountController.dispose();
    passengerNameController.dispose();
    phoneController.dispose();
    super.dispose();
  }

  Future<void> _loadFarePreview() async {
    if (pickupStopId == null || dropoffStopId == null) {
      setState(() {
        totalFare = null;
        farePerPassenger = null;
      });
      return;
    }

    final count = int.tryParse(passengerCountController.text.trim());
    if (count == null || count <= 0) {
      setState(() {
        totalFare = null;
        farePerPassenger = null;
      });
      return;
    }

    setState(() {
      fareLoading = true;
    });

    final result = await _apiService.getDriverManualFarePreview(
      tripId: widget.tripId,
      pickupStopId: pickupStopId!,
      dropoffStopId: dropoffStopId!,
      passengerCount: count,
    );

    if (!mounted) return;

    setState(() {
      fareLoading = false;
      if (result != null) {
        totalFare = (result['total_fare'] as num).toDouble();
        farePerPassenger = (result['fare_per_passenger'] as num).toDouble();
      } else {
        totalFare = null;
        farePerPassenger = null;
      }
    });
  }

  Future<void> submitBooking() async {
    final count = int.tryParse(passengerCountController.text.trim());

    if (count == null || count <= 0) {
      _showMessage('Enter a valid passenger count', isError: true);
      return;
    }

    if (pickupStopId == null) {
      _showMessage('Please select pickup stop', isError: true);
      return;
    }

    if (dropoffStopId == null) {
      _showMessage('Please select dropoff stop', isError: true);
      return;
    }

    if (pickupStopId == dropoffStopId) {
      _showMessage('Pickup and dropoff cannot be the same', isError: true);
      return;
    }

    setState(() => loading = true);

    final success = await _apiService.createDriverManualBooking(
      tripId: widget.tripId,
      pickupStopId: pickupStopId!,
      dropoffStopId: dropoffStopId!,
      passengerCount: count,
      passengerName: passengerNameController.text.trim(),
      phone: phoneController.text.trim(),
    );

    if (!mounted) return;

    setState(() => loading = false);

    if (success) {
      _showMessage('Walk-in passenger added successfully');
      Navigator.pop(context, true);
    } else {
      _showMessage('Failed to add passenger', isError: true);
    }
  }

  void _showMessage(String text, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: isError ? Colors.red : Colors.green,
      ),
    );
  }

  String _getStopName(int? stopId) {
    if (stopId == null) return 'Select stop';

    final stop = widget.tripStops.firstWhere(
          (s) => s['stop_id'] == stopId,
      orElse: () => null,
    );

    if (stop == null) return 'Unknown stop';
    return stop['stop_name'] ?? 'Unknown stop';
  }

  @override
  Widget build(BuildContext context) {
    final count = int.tryParse(passengerCountController.text.trim()) ?? 0;
    final canSubmit = !loading &&
        pickupStopId != null &&
        dropoffStopId != null &&
        pickupStopId != dropoffStopId &&
        count > 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Add Walk-in Passenger'),
        backgroundColor: Colors.purple,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Card(
              elevation: 3,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    TextField(
                      controller: passengerCountController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Number of passengers',
                        prefixIcon: Icon(Icons.people),
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => _loadFarePreview(),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: passengerNameController,
                      decoration: const InputDecoration(
                        labelText: 'Passenger name (optional)',
                        prefixIcon: Icon(Icons.person),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: phoneController,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Phone (optional)',
                        prefixIcon: Icon(Icons.phone),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<int>(
                      value: pickupStopId,
                      decoration: const InputDecoration(
                        labelText: 'Pickup Stop',
                        prefixIcon: Icon(Icons.location_on),
                        border: OutlineInputBorder(),
                      ),
                      items: widget.tripStops.map<DropdownMenuItem<int>>((stop) {
                        return DropdownMenuItem<int>(
                          value: stop['stop_id'] as int,
                          child: Text(stop['stop_name'] ?? ''),
                        );
                      }).toList(),
                      onChanged: (value) {
                        setState(() {
                          pickupStopId = value;
                        });
                        _loadFarePreview();
                      },
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<int>(
                      value: dropoffStopId,
                      decoration: const InputDecoration(
                        labelText: 'Dropoff Stop',
                        prefixIcon: Icon(Icons.flag),
                        border: OutlineInputBorder(),
                      ),
                      items: widget.tripStops.map<DropdownMenuItem<int>>((stop) {
                        return DropdownMenuItem<int>(
                          value: stop['stop_id'] as int,
                          child: Text(stop['stop_name'] ?? ''),
                        );
                      }).toList(),
                      onChanged: (value) {
                        setState(() {
                          dropoffStopId = value;
                        });
                        _loadFarePreview();
                      },
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            Card(
              color: Colors.purple.shade50,
              elevation: 1,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    _infoRow('Pickup Stop', _getStopName(pickupStopId)),
                    const SizedBox(height: 10),
                    _infoRow('Dropoff Stop', _getStopName(dropoffStopId)),
                    const SizedBox(height: 10),
                    _infoRow('Passenger Count', count > 0 ? '$count' : '-'),
                    const Divider(height: 24),
                    fareLoading
                        ? const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        SizedBox(width: 10),
                        Text('Calculating fare...'),
                      ],
                    )
                        : Column(
                      children: [
                        _infoRow(
                          'Fare / Passenger',
                          farePerPassenger != null
                              ? 'LKR ${farePerPassenger!.toStringAsFixed(2)}'
                              : '-',
                        ),
                        const SizedBox(height: 10),
                        _infoRow(
                          'Total Fare',
                          totalFare != null
                              ? 'LKR ${totalFare!.toStringAsFixed(2)}'
                              : '-',
                          valueStyle: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                            color: Colors.purple,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 20),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: canSubmit ? submitBooking : null,
                icon: loading
                    ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
                    : const Icon(Icons.payments),
                label: Text(loading ? 'Saving...' : 'Add & Mark Paid'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.purple,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  textStyle: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value, {TextStyle? valueStyle}) {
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
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: valueStyle ??
                const TextStyle(
                  fontWeight: FontWeight.w600,
                ),
          ),
        ),
      ],
    );
  }
}