import 'package:hive_flutter/hive_flutter.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class OfflineService {
  static const String propertyBoxName = 'cached_properties';
  static const String userBoxName = 'cached_user_data';

  static Future<void> init() async {
    await Hive.initFlutter();
    await Hive.openBox(propertyBoxName);
    await Hive.openBox(userBoxName);
  }

  // Cache a list of properties
  static Future<void> cacheProperties(List<QueryDocumentSnapshot<Map<String, dynamic>>> snapshots) async {
    final box = Hive.box(propertyBoxName);
    final data = snapshots.map((doc) {
      final map = doc.data();
      map['id'] = doc.id; // Store ID as well
      
      // Sanitize Firestore specific types (like Timestamp) for Hive
      map.forEach((key, value) {
        if (value is Timestamp) {
          map[key] = value.toDate().toIso8601String();
        } else if (value is GeoPoint) {
           map[key] = {'lat': value.latitude, 'lng': value.longitude};
        }
      });
      return map;
    }).toList();
    
    await box.put('all_properties', data);
  }

  // Get cached properties
  static List<Map<String, dynamic>> getCachedProperties() {
    final box = Hive.box(propertyBoxName);
    final List<dynamic>? data = box.get('all_properties');
    if (data == null) return [];
    return data.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  // Clear cache
  static Future<void> clearCache() async {
    await Hive.box(propertyBoxName).clear();
    await Hive.box(userBoxName).clear();
  }
}
