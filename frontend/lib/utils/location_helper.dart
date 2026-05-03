class LocationHelper {
  /// Formats a full address string for card displays (Short Version).
  /// Example: "No 82 Uyo Village Road, Uyo, Akwa Ibom, Nigeria" -> "No 82 Uyo Village Road, Uyo"
  static String getCleanAddress(String? fullAddress) {
    if (fullAddress == null || fullAddress.isEmpty) return 'Unknown Location';
    
    final parts = fullAddress.split(',').map((e) => e.trim()).toList();
    
    if (parts.length >= 2) {
      // Return "Street, City"
      return '${parts[0]}, ${parts[1]}';
    }
    
    return fullAddress;
  }
}
