import 'package:flutter/material.dart';
import '../services/api_service.dart';

class PickupRequestsScreen extends StatefulWidget {
  final int tripId;
  final int routeId;
  final int driverId;

  const PickupRequestsScreen({
    super.key,
    required this.tripId,
    required this.routeId,
    required this.driverId,
  });

  @override
  State<PickupRequestsScreen> createState() => _PickupRequestsScreenState();
}

class _PickupRequestsScreenState extends State<PickupRequestsScreen> {
  final ApiService _apiService = ApiService();

  bool isLoading = true;
  List<dynamic> requests = [];

  @override
  void initState() {
    super.initState();
    loadRequests();
  }

  Future<void> loadRequests() async {
    setState(() => isLoading = true);

    final result = await _apiService.getPickupRequestsByRoute(widget.routeId);

    if (!mounted) return;

    setState(() {
      requests = result;
      isLoading = false;
    });
  }

  Future<void> acceptRequest(int requestId) async {
    final success = await _apiService.acceptPickupRequest(
      requestId: requestId,
      tripId: widget.tripId,
      driverId: widget.driverId,
    );

    if (!mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pickup request accepted'),
          backgroundColor: Colors.green,
        ),
      );
      await loadRequests();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to accept pickup request'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  String _value(dynamic value) {
    if (value == null) return '-';
    return value.toString();
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pickup Requests'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            onPressed: loadRequests,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : requests.isEmpty
          ? const Center(
        child: Text(
          'No pending pickup requests',
          style: TextStyle(fontSize: 16),
        ),
      )
          : RefreshIndicator(
        onRefresh: loadRequests,
        child: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: requests.length,
          itemBuilder: (context, index) {
            final request = requests[index];

            return Card(
              margin: const EdgeInsets.only(bottom: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              elevation: 2,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _value(request['passenger_name']),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text('Phone: ${_value(request['passenger_phone'])}'),
                    Text('Pickup: ${_value(request['pickup_location_text'])}'),
                    Text('Destination: ${_value(request['destination_text'])}'),
                    Text('Passengers: ${_value(request['passenger_count'])}'),
                    Text('Route: ${_value(request['route_number'])}'),
                    Text('Status: ${_value(request['status'])}'),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () => acceptRequest(
                          int.parse(request['request_id'].toString()),
                        ),
                        icon: const Icon(Icons.check_circle),
                        label: const Text('Accept Request'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.teal,
                          foregroundColor: Colors.white,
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
            );
          },
        ),
      ),
    );
  }

}
