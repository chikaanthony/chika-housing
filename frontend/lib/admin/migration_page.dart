import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';
import '../utils/geocoding_helper.dart';

class MigrationPage extends StatefulWidget {
  const MigrationPage({super.key});

  @override
  State<MigrationPage> createState() => _MigrationPageState();
}

class _MigrationPageState extends State<MigrationPage> {
  bool _isMigrating = false;
  int _total = 0;
  int _processed = 0;
  int _updated = 0;
  int _failed = 0;
  String _currentStatus = 'Ready to begin migration';
  List<String> _logs = [];

  void _log(String message) {
    setState(() {
      _logs.insert(0, '[${DateTime.now().toString().split(' ').last.split('.').first}] $message');
    });
  }

  Future<void> _runMigration() async {
    setState(() {
      _isMigrating = true;
      _processed = 0;
      _updated = 0;
      _failed = 0;
      _logs = [];
    });

    _log('Fetching properties...');
    final snapshot = await FirebaseFirestore.instance.collection('properties').get();
    
    setState(() {
      _total = snapshot.docs.length;
    });

    _log('Found $_total properties. Starting geocoding...');

    for (var doc in snapshot.docs) {
      if (!_isMigrating) break;

      final data = doc.data();
      final propertyId = doc.id;
      final name = data['name'] ?? 'Untitled';
      final location = data['location'] as String?;

      setState(() {
        _processed++;
        _currentStatus = 'Processing: $name';
      });

      if (data.containsKey('latitude') && data['latitude'] != null && 
          data.containsKey('longitude') && data['longitude'] != null) {
        _log('Skipping $name: Already has coordinates');
        continue;
      }

      if (location == null || location.isEmpty) {
        _log('Failed $name: No address provided');
        _failed++;
        continue;
      }

      try {
        _log('Geocoding $name ($location)...');
        final coords = await GeocodingHelper.getCoordinatesFromAddress(location);
        
        if (coords != null) {
          await FirebaseFirestore.instance.collection('properties').doc(propertyId).update({
            'latitude': coords['latitude'],
            'longitude': coords['longitude'],
          });
          _log('Success: Updated $name with coordinates');
          _updated++;
        } else {
          _log('Failed: Could not resolve address for $name');
          _failed++;
        }
      } catch (e) {
        _log('Error processing $name: $e');
        _failed++;
      }

      // Small delay to be polite to the Nominatim API (1 request per second is their rule)
      await Future.delayed(const Duration(milliseconds: 1100));
    }

    setState(() {
      _isMigrating = false;
      _currentStatus = 'Migration Complete!';
    });
    _log('Migration finished. Updated: $_updated, Failed: $_failed');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Database Migration Tool', style: GoogleFonts.inter(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFFF0F7FF),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF0052CC).withAlpha(30)),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Migration Status', style: GoogleFonts.inter(fontSize: 14, color: Colors.grey[600])),
                          const SizedBox(height: 4),
                          Text(_currentStatus, style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.bold, color: const Color(0xFF0052CC))),
                        ],
                      ),
                      if (_isMigrating)
                        const CircularProgressIndicator()
                      else
                        ElevatedButton(
                          onPressed: _runMigration,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0052CC),
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: const Text('Start Migration', style: TextStyle(color: Colors.white)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  LinearProgressIndicator(
                    value: _total > 0 ? _processed / _total : 0,
                    backgroundColor: Colors.grey[300],
                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF0052CC)),
                    borderRadius: BorderRadius.circular(10),
                    minHeight: 8,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _statItem('Total', '$_total'),
                      _statItem('Processed', '$_processed'),
                      _statItem('Updated', '$_updated'),
                      _statItem('Failed', '$_failed'),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
            Text('Activity Log', style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            Expanded(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: ListView.builder(
                  itemCount: _logs.length,
                  itemBuilder: (context, index) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        _logs[index],
                        style: GoogleFonts.firaCode(fontSize: 12, color: Colors.greenAccent),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statItem(String label, String value) {
    return Column(
      children: [
        Text(value, style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.bold)),
        Text(label, style: GoogleFonts.inter(fontSize: 12, color: Colors.grey[600])),
      ],
    );
  }
}
