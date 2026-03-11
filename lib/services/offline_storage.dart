
import 'package:shared_preferences/shared_preferences.dart';

import 'dart:convert';
import '../models/driver.dart';

class OfflineStorage {
  static late SharedPreferences _prefs;

  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  // Save driver data
  static Future<void> saveDriver(Driver driver) async {
    await _prefs.setString('driver', json.encode(driver.toJson()));
  }

  // Get saved driver
  static Driver? getSavedDriver() {
    final driverStr = _prefs.getString('driver');
    if (driverStr != null) {
      return Driver.fromJson(json.decode(driverStr));
    }
    return null;
  }

  // Clear driver data
  static Future<void> clearDriver() async {
    await _prefs.remove('driver');
  }

  // Save offline trip data
  static Future<void> savePendingData(String key, dynamic data) async {
    await _prefs.setString('pending_$key', json.encode(data));
  }

  // Get pending data
  static String? getPendingData(String key) {
    return _prefs.getString('pending_$key');
  }

  // Clear pending data
  static Future<void> clearPendingData(String key) async {
    await _prefs.remove('pending_$key');
  }
}
