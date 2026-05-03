import 'dart:convert';
import 'package:http/http.dart' as http;

class GeocodingHelper {
  static Future<Map<String, double>?> getCoordinatesFromAddress(
    String address, {
    double? userLat,
    double? userLon,
  }) async {
    // 1. Try with the full original address
    var coords = await _fetchFromOSM(address, userLat: userLat, userLon: userLon);
    if (coords != null) return coords;

    // 2. If it fails, try "cleaning" the address
    String cleaned = address.toLowerCase();
    cleaned = cleaned.replaceAll(RegExp(r'\(.*?\)'), '');
    
    if (cleaned.contains('no.')) {
      cleaned = cleaned.split('no.').last;
    } else if (cleaned.contains('no ')) {
      cleaned = cleaned.split('no ').last;
    }

    if (cleaned.trim() != address.toLowerCase().trim()) {
      coords = await _fetchFromOSM(cleaned.trim(), userLat: userLat, userLon: userLon);
      if (coords != null) return coords;
    }
    
    // 3. Last resort: Try the original address but remove the first word
    List<String> words = address.split(' ');
    if (words.length > 2) {
      coords = await _fetchFromOSM(words.sublist(1).join(' '), userLat: userLat, userLon: userLon);
      if (coords != null) return coords;
    }

    return null;
  }

  static Future<Map<String, double>?> _fetchFromOSM(
    String query, {
    double? userLat,
    double? userLon,
  }) async {
    try {
      // Build search URL with Nigeria restriction and optional proximity bias
      String urlString = 'https://nominatim.openstreetmap.org/search'
          '?q=${Uri.encodeComponent(query)}'
          '&format=json'
          '&limit=1'
          '&countrycodes=ng'; // STRICTLY NIGERIA ONLY

      if (userLat != null && userLon != null) {
        // Create a roughly 50km bounding box around user to prioritize nearby results
        double offset = 0.5; 
        urlString += '&viewbox=${userLon - offset},${userLat + offset},${userLon + offset},${userLat - offset}';
      }

      final url = Uri.parse(urlString);
      final response = await http.get(url, headers: {
        'User-Agent': 'ChikaApp/1.0',
      });
      
      if (response.statusCode == 200) {
        final List data = jsonDecode(response.body);
        if (data.isNotEmpty) {
          final first = data[0];
          final lat = double.tryParse(first['lat'].toString());
          final lon = double.tryParse(first['lon'].toString());
          if (lat != null && lon != null) {
            return {'latitude': lat, 'longitude': lon};
          }
        }
      }
    } catch (e) {
      // Log error if needed
    }
    return null;
  }
}
