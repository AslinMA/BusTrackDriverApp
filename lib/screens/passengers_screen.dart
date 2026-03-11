import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/passenger_booking.dart';

class PassengersScreen extends StatelessWidget {
  final List<PassengerBooking> passengers;
  final VoidCallback onRefresh;

  const PassengersScreen({
    Key? key,
    required this.passengers,
    required this.onRefresh,
  }) : super(key: key);

  Future<void> _callPassenger(String phone) async {
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  @override
  Widget build(BuildContext context) {
    final confirmedPassengers = passengers
        .where((p) => p.paymentStatus != 'CANCELLED')
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Text('Passengers (${confirmedPassengers.length})'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: onRefresh,
          ),
        ],
      ),
      body: confirmedPassengers.isEmpty
          ? Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.people_outline,
              size: 80,
              color: Colors.grey.shade400,
            ),
            const SizedBox(height: 16),
            Text(
              'No passengers yet',
              style: TextStyle(
                fontSize: 18,
                color: Colors.grey.shade600,
              ),
            ),
          ],
        ),
      )
          : RefreshIndicator(
        onRefresh: () async => onRefresh(),
        child: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: confirmedPassengers.length,
          itemBuilder: (context, index) {
            final passenger = confirmedPassengers[index];
            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                contentPadding: const EdgeInsets.all(16),
                leading: CircleAvatar(
                  backgroundColor: passenger.isPaymentCollected
                      ? Colors.green.shade100
                      : Colors.orange.shade100,
                  child: Icon(
                    Icons.person,
                    color: passenger.isPaymentCollected
                        ? Colors.green.shade700
                        : Colors.orange.shade700,
                  ),
                ),
                title: Text(
                  passenger.passengerName,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          Icons.location_on,
                          size: 16,
                          color: Colors.grey.shade600,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            passenger.pickupStopName,
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.grey.shade700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          Icons.people,
                          size: 16,
                          color: Colors.grey.shade600,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${passenger.numberOfPassengers} passenger(s)',
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey.shade700,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Icon(
                          Icons.attach_money,
                          size: 16,
                          color: Colors.grey.shade600,
                        ),
                        Text(
                          'Rs. ${passenger.fareAmount.toStringAsFixed(2)}',
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey.shade700,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: passenger.isPaymentCollected
                            ? Colors.green.shade50
                            : Colors.orange.shade50,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        passenger.isPaymentCollected
                            ? 'Payment Collected'
                            : 'Payment Pending',
                        style: TextStyle(
                          fontSize: 12,
                          color: passenger.isPaymentCollected
                              ? Colors.green.shade700
                              : Colors.orange.shade700,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.phone),
                  color: Colors.blue.shade700,
                  onPressed: () => _callPassenger(passenger.passengerPhone),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
