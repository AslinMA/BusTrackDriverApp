class Driver {
  final int driverId;
  final String name;
  final String licenseNumber;
  final String phone;
  final String? photoUrl;
  final int? busId;
  final String? busNumber;

  Driver({
    required this.driverId,
    required this.name,
    required this.licenseNumber,
    required this.phone,
    this.photoUrl,
    this.busId,
    this.busNumber,
  });

  factory Driver.fromJson(Map<String, dynamic> json) {
    return Driver(
      driverId: json['driver_id'],
      name: json['name'],
      licenseNumber: json['license_number'],
      phone: json['phone'],
      photoUrl: json['photo_url'],
      busId: json['bus_id'],
      busNumber: json['bus_number'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'driver_id': driverId,
      'name': name,
      'license_number': licenseNumber,
      'phone': phone,
      'photo_url': photoUrl,
      'bus_id': busId,
      'bus_number': busNumber,
    };
  }
}
