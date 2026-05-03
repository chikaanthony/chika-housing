import 'dart:typed_data';
import 'dart:convert';
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'widgets/chika_loading.dart';

class LandlordPropertyForm extends StatefulWidget {
  final DocumentSnapshot? property;

  const LandlordPropertyForm({super.key, this.property});

  @override
  State<LandlordPropertyForm> createState() => _LandlordPropertyFormState();
}

class _LandlordPropertyFormState extends State<LandlordPropertyForm> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _priceController = TextEditingController();
  final TextEditingController _locationController = TextEditingController();
  final List<TextEditingController> _urlControllers = [];
  final TextEditingController _descriptionController = TextEditingController();
  final ImagePicker _picker = ImagePicker();
  final List<XFile> _selectedMedia = [];
  List<String> _selectedAmenities = [];
  bool _isSaving = false;
  bool _isUploadingMedia = false;
  bool _locationSelected = false;
  bool _isVerifying = false;
  double? _selectedLat;
  double? _selectedLng;

  // Systematic Location Variables
  String _selectedCountry = 'Nigeria';
  String? _selectedState;
  String? _selectedCity;
  final TextEditingController _streetController = TextEditingController();

  static const List<String> _nigerianStates = [
    'Abia', 'Adamawa', 'Akwa Ibom', 'Anambra', 'Bauchi', 'Bayelsa', 'Benue', 'Borno',
    'Cross River', 'Delta', 'Ebonyi', 'Edo', 'Ekiti', 'Enugu', 'FCT - Abuja', 'Gombe',
    'Imo', 'Jigawa', 'Kaduna', 'Kano', 'Katsina', 'Kebbi', 'Kogi', 'Kwara', 'Lagos',
    'Nasarawa', 'Niger', 'Ogun', 'Ondo', 'Osun', 'Oyo', 'Plateau', 'Rivers', 'Sokoto',
    'Taraba', 'Yobe', 'Zamfara'
  ];

  static const Map<String, List<String>> _stateCities = {
    'Akwa Ibom': ['Uyo', 'Eket', 'Ikot Ekpene', 'Oron', 'Ikot Abasi', 'Mkpat Enin', 'Abak', 'Etinan'],
    'Lagos': ['Ikeja', 'Lagos Island', 'Lekki', 'Victoria Island', 'Ajah', 'Ikorodu', 'Surulere', 'Epe', 'Badagry'],
    'FCT - Abuja': ['Garki', 'Wuse', 'Maitama', 'Asokoro', 'Kuje', 'Gwagwalada', 'Bwari', 'Lugbe'],
    'Rivers': ['Port Harcourt', 'Obio-Akpor', 'Bonny', 'Eleme', 'Oyigbo'],
    'Cross River': ['Calabar', 'Akamkpa', 'Ikom', 'Ogoja'],
    'Delta': ['Asaba', 'Warri', 'Sapele', 'Agbor', 'Ughelli'],
    'Enugu': ['Enugu City', 'Nsukka', 'Oji River'],
    'Oyo': ['Ibadan', 'Ogbomosho', 'Oyo Town', 'Iseyin'],
    'Anambra': ['Awka', 'Onitsha', 'Nnewi', 'Ekwulobia'],
    'Abia': ['Umuahia', 'Aba', 'Ohafia'],
    'Edo': ['Benin City', 'Auchi', 'Ekpoma'],
    'Kano': ['Kano City', 'Wudil', 'Gwarzo'],
    'Kaduna': ['Kaduna City', 'Zaria', 'Kafanchan'],
    'Ogun': ['Abeokuta', 'Ijebu Ode', 'Sagamu', 'Ota'],
  };

  static const List<String> _amenityOptions = [
    '24/7 Light',
    'Water',
    'Fenced',
    'Gate',
    'Newly Built',
    'Renovated',
    'Tiled',
    'Fully Furnished',
    'Completed',
    'Uncompleted',
    'Prepaid Meter',
    'Security House',
    'Borehole',
  ];

  @override
  void initState() {
    super.initState();
    _addUrlController();
    if (widget.property != null) {
      _loadPropertyData();
    }
  }

  void _loadPropertyData() {
    final data = widget.property!.data() as Map<String, dynamic>;
    _nameController.text = data['name'] ?? '';
    _priceController.text = data['price'] ?? '';
    _locationController.text = data['location'] ?? '';
    _descriptionController.text = data['description'] ?? '';
    _selectedLat = data['latitude'] as double?;
    _selectedLng = data['longitude'] as double?;
    _locationSelected = true;

    // Load systematic location if available
    if (data['country'] != null) _selectedCountry = data['country'];
    if (data['state'] != null) _selectedState = data['state'];
    if (data['city'] != null) _selectedCity = data['city'];
    if (data['street'] != null) _streetController.text = data['street'];

    final mediaUrls = data['mediaUrls'] as List<dynamic>? ?? [];
    if (mediaUrls.isNotEmpty) {
      _urlControllers.clear();
      for (final url in mediaUrls) {
        _urlControllers.add(TextEditingController(text: url.toString()));
      }
    }

    final amenities = data['amenities'] as List<dynamic>? ?? [];
    _selectedAmenities = amenities.map((e) => e.toString()).toList();
  }

  void _addUrlController() {
    setState(() {
      _urlControllers.add(TextEditingController());
    });
    }

  void _removeUrlController(int index) {
    if (_urlControllers.length > 1) {
      _urlControllers[index].dispose();
      setState(() {
        _urlControllers.removeAt(index);
      });
    }
  }

  Future<List<Map<String, dynamic>>> _searchLocation(String query) async {
    if (query.length < 3) return [];
    try {
      final url = Uri.parse(
          'https://nominatim.openstreetmap.org/search?q=${Uri.encodeComponent(query)}&format=json&addressdetails=1&limit=5');
      final response = await http.get(url, headers: {
        'User-Agent': 'ChikaApp/1.0',
      });
      if (response.statusCode == 200) {
        final List data = jsonDecode(response.body);
        return data.map((e) => e as Map<String, dynamic>).toList();
      }
    } catch (e) {
      debugPrint('Error fetching location: $e');
    }
    return [];
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _locationController.dispose();
    _descriptionController.dispose();
    _streetController.dispose();
    for (final controller in _urlControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _saveProperty() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You must be signed in to post a property.')),
      );
      return;
    }

    setState(() {
      _isSaving = true;
    });
    ChikaLoadingOverlay.show(context, message: 'Saving your property to CHIKA...');

    try {
      final mediaUrls = await _uploadMediaFiles(user.uid);

      // Add external image URLs if provided
      for (final controller in _urlControllers) {
        final url = controller.text.trim();
        if (url.isNotEmpty) {
          mediaUrls.add(url);
        }
      }

      final propertyData = <String, dynamic>{
        'name': _nameController.text.trim(),
        'price': _priceController.text.trim(),
        'location': '${_streetController.text.trim()}, $_selectedCity, $_selectedState, $_selectedCountry',
        'country': _selectedCountry,
        'state': _selectedState,
        'city': _selectedCity,
        'street': _streetController.text.trim(),
        'description': _descriptionController.text.trim(),
        'amenities': _selectedAmenities,
        'mediaUrls': mediaUrls,
        'ownerUid': user.uid,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      // Set coordinates: use verified coords, or fallback to Uyo defaults
      if (_selectedLat != null && _selectedLng != null) {
        propertyData['latitude'] = _selectedLat;
        propertyData['longitude'] = _selectedLng;
      } else {
        // Default to Uyo, Nigeria coordinates
        propertyData['latitude'] = 5.0377;
        propertyData['longitude'] = 7.9128;
      }

      if (widget.property != null) {
        // Update existing property
        await FirebaseFirestore.instance
            .collection('properties')
            .doc(widget.property!.id)
            .update(propertyData);
      } else {
        // Create new property
        propertyData['createdAt'] = FieldValue.serverTimestamp();
        await FirebaseFirestore.instance.collection('properties').add(propertyData);
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.property != null ? 'Property updated successfully.' : 'Property posted successfully.',
          ),
        ),
      );
      if (mounted) ChikaLoadingOverlay.hide(context);
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ChikaLoadingOverlay.hide(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save property: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  Future<void> _pickMedia() async {
    final selection = await showModalBottomSheet<String>(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_library, color: Color(0xFF0052CC)),
                title: const Text('Add Photos'),
                onTap: () => Navigator.pop(context, 'photos'),
              ),
              ListTile(
                leading: const Icon(Icons.videocam, color: Color(0xFF0052CC)),
                title: const Text('Add Video'),
                onTap: () => Navigator.pop(context, 'video'),
              ),
              ListTile(
                leading: const Icon(Icons.close),
                title: const Text('Cancel'),
                onTap: () => Navigator.pop(context, 'cancel'),
              ),
            ],
          ),
        );
      },
    );

    if (selection == 'photos') {
      final images = await _picker.pickMultiImage(imageQuality: 80);
      if (images.isNotEmpty) {
        setState(() {
          _selectedMedia.addAll(images);
        });
      }
    }

    if (selection == 'video') {
      final video = await _picker.pickVideo(source: ImageSource.gallery);
      if (video != null) {
        setState(() {
          _selectedMedia.add(video);
        });
      }
    }
  }

  bool _isVideoFile(XFile file) {
    final lower = file.path.toLowerCase();
    return lower.endsWith('.mp4') || lower.endsWith('.mov') || lower.endsWith('.avi') || lower.endsWith('.mkv');
  }

  Future<List<String>> _uploadMediaFiles(String ownerUid) async {
    final mediaUrls = <String>[];
    setState(() {
      _isUploadingMedia = true;
    });

    try {
      for (final file in _selectedMedia) {
        final fileName = file.name;
        final destination = 'property_media/$ownerUid/${DateTime.now().millisecondsSinceEpoch}_$fileName';
        final ref = FirebaseStorage.instance.ref(destination);
        final uploadTask = ref.putData(await file.readAsBytes());
        final snapshot = await uploadTask;
        final downloadUrl = await snapshot.ref.getDownloadURL();
        mediaUrls.add(downloadUrl);
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUploadingMedia = false;
        });
      }
    }

    return mediaUrls;
  }

  Widget _buildImagePreview(XFile file) {
    return FutureBuilder<Uint8List>(
      future: file.readAsBytes(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(strokeWidth: 2));
        }

        if (snapshot.hasError || !snapshot.hasData) {
          return const Center(child: Icon(Icons.broken_image));
        }

        return Image.memory(
          snapshot.data!,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) {
            return const Center(child: Icon(Icons.broken_image));
          },
        );
      },
    );
  }

  Widget _buildMediaPreview() {
    if (_selectedMedia.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: Text(
          'No media selected yet. Tap + to add photos and videos.',
          style: GoogleFonts.poppins(color: Colors.grey[700]),
        ),
      );
    }

    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: _selectedMedia.map((file) {
        final isVideo = _isVideoFile(file);
        return Stack(
          children: [
            Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade300),
                color: Colors.grey[100],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: isVideo
                    ? Container(
                        color: Colors.grey[200],
                        child: const Center(
                          child: Icon(
                            Icons.videocam,
                            color: Color(0xFF0052CC),
                            size: 32,
                          ),
                        ),
                      )
                    : _buildImagePreview(file),
              ),
            ),
            if (isVideo)
              const Positioned(
                bottom: 6,
                right: 6,
                child: CircleAvatar(
                  radius: 12,
                  backgroundColor: Colors.black54,
                  child: Icon(Icons.play_arrow, size: 16, color: Colors.white),
                ),
              ),
          ],
        );
      }).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.property != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'Edit Property' : 'Add Property'),
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        foregroundColor: const Color(0xFF0052CC),
      ),
      backgroundColor: Colors.grey[50],
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        child: Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 800),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    isEditing ? 'Edit your listing' : 'Post a new listing',
                    style: GoogleFonts.inter(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF0052CC),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    isEditing
                        ? 'Update your property details.'
                        : 'Enter the details for your new property and save it to Firestore.',
                    style: GoogleFonts.poppins(color: Colors.grey[700]),
                  ),
                  const SizedBox(height: 24),
                  _buildField(
                    controller: _nameController,
                    label: 'Property Name',
                    hintText: 'Enter Property Name',
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Please enter a property name';
                      }
                      return null;
                    },
                    icon: Icons.home_outlined,
                  ),
                  const SizedBox(height: 16),
                  _buildField(
                    controller: _priceController,
                    label: 'Price',
                    hintText: 'Enter Price',
                    keyboardType: TextInputType.number,
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Please enter a price';
                      }
                      return null;
                    },
                    icon: Icons.attach_money,
                  ),
                   const SizedBox(height: 16),
                   const SizedBox(height: 16),
                   // SYSTEMATIC LOCATION PICKER
                   Container(
                     padding: const EdgeInsets.all(16),
                     decoration: BoxDecoration(
                       color: Colors.white,
                       borderRadius: BorderRadius.circular(14),
                       border: Border.all(color: Colors.grey.shade300),
                     ),
                     child: Column(
                       crossAxisAlignment: CrossAxisAlignment.start,
                       children: [
                         Row(
                           children: [
                             const Icon(Icons.location_on, color: Color(0xFF0052CC), size: 20),
                             const SizedBox(width: 8),
                             Text(
                               'Systematic Location',
                               style: GoogleFonts.inter(
                                 fontSize: 16,
                                 fontWeight: FontWeight.w600,
                                 color: const Color(0xFF0052CC),
                               ),
                             ),
                           ],
                         ),
                         const SizedBox(height: 16),
                         
                         // Country (Defaulted to Nigeria)
                         DropdownButtonFormField<String>(
                           value: _selectedCountry,
                           decoration: _buildDropdownDecoration('Country'),
                           items: ['Nigeria', 'Ghana', 'Kenya', 'UK', 'USA'].map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                           onChanged: (val) => setState(() => _selectedCountry = val!),
                         ),
                         const SizedBox(height: 12),

                         // State Dropdown
                         DropdownButtonFormField<String>(
                           value: _selectedState,
                           decoration: _buildDropdownDecoration('State'),
                           items: _nigerianStates.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                           onChanged: (val) {
                             setState(() {
                               _selectedState = val;
                               _selectedCity = null; // Reset city when state changes
                             });
                           },
                           validator: (val) => val == null ? 'Please select a state' : null,
                         ),
                         const SizedBox(height: 12),

                         // City Dropdown (Filtered by State)
                         DropdownButtonFormField<String>(
                           value: _selectedCity,
                           decoration: _buildDropdownDecoration('City/LGA'),
                           items: (_stateCities[_selectedState] ?? ['Uyo', 'Lagos', 'Abuja', 'Port Harcourt', 'Enugu', 'Benin City', 'Kano', 'Ibadan', 'Abeokuta', 'Calabar', 'Warri', 'Asaba', 'Jos', 'Kaduna', 'Other'])
                               .map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                           onChanged: (val) => setState(() => _selectedCity = val),
                           validator: (val) => val == null ? 'Please select a city' : null,
                         ),
                         const SizedBox(height: 12),

                         // Street Name
                         TextFormField(
                           controller: _streetController,
                           decoration: _buildDropdownDecoration('Street Name & House No.').copyWith(
                             hintText: 'e.g. No 82 Uyo Village Road',
                           ),
                           validator: (val) => (val == null || val.trim().isEmpty) ? 'Please enter street name' : null,
                           onChanged: (val) {
                             // Automatically trigger geocoding when street is typed
                             _debounceGeocoding();
                           },
                         ),

                         if (_isVerifying) ...[
                           const SizedBox(height: 12),
                           const Center(child: LinearProgressIndicator()),
                           const SizedBox(height: 4),
                           Center(child: Text('Verifying location for maps...', style: GoogleFonts.poppins(fontSize: 12, color: Colors.grey))),
                         ],

                         if (_locationSelected && _selectedLat != null && _selectedLng != null) ...[
                           const SizedBox(height: 16),
                           Text(
                             'Map Preview (Confirmed)',
                             style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.green),
                           ),
                           const SizedBox(height: 8),
                           Container(
                             height: 180,
                             decoration: BoxDecoration(
                               borderRadius: BorderRadius.circular(14),
                               border: Border.all(color: Colors.green.shade200),
                             ),
                             child: ClipRRect(
                               borderRadius: BorderRadius.circular(14),
                               child: FlutterMap(
                                 key: ValueKey('$_selectedLat-$_selectedLng'),
                                 options: MapOptions(
                                   initialCenter: LatLng(_selectedLat!, _selectedLng!),
                                   initialZoom: 15.0,
                                 ),
                                 children: [
                                   TileLayer(
                                     urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                     userAgentPackageName: 'com.chika.app',
                                   ),
                                   MarkerLayer(
                                     markers: [
                                       Marker(
                                         point: LatLng(_selectedLat!, _selectedLng!),
                                         width: 40,
                                         height: 40,
                                         child: const Icon(Icons.location_pin, color: Colors.red, size: 40),
                                       ),
                                     ],
                                   ),
                                 ],
                               ),
                             ),
                           ),
                         ],
                       ],
                     ),
                   ),
                  const SizedBox(height: 16),
                  Text(
                    'External URLs',
                    style: GoogleFonts.inter(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ..._urlControllers.asMap().entries.map((entry) {
                    final index = entry.key;
                    final controller = entry.value;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: controller,
                              decoration: InputDecoration(
                                hintText: 'Enter Image/Video URL (e.g., https://example.com/photo.jpg)',
                                fillColor: Colors.white,
                                filled: true,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide: BorderSide(color: Colors.grey.shade300),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide: BorderSide(color: Colors.grey.shade300),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide: const BorderSide(color: Color(0xFF0052CC)),
                                ),
                              ),
                              validator: (value) {
                                if (value != null && value.trim().isNotEmpty) {
                                  if (!value.trim().startsWith('http')) {
                                    return 'Please enter a valid URL';
                                  }
                                }
                                return null;
                              },
                            ),
                          ),
                          if (_urlControllers.length > 1)
                            IconButton(
                              icon: const Icon(Icons.remove_circle, color: Colors.red),
                              onPressed: () => _removeUrlController(index),
                            ),
                        ],
                      ),
                    );
                  }),
                  TextButton.icon(
                    onPressed: _addUrlController,
                    icon: const Icon(Icons.add, color: Color(0xFF0052CC)),
                    label: Text(
                      'Add URL',
                      style: GoogleFonts.inter(color: const Color(0xFF0052CC)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Description',
                    style: GoogleFonts.inter(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _descriptionController,
                    maxLines: 5,
                    maxLength: 1000,
                    decoration: InputDecoration(
                      hintText: 'Describe your property in detail...',
                      fillColor: Colors.white,
                      filled: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: Color(0xFF0052CC)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Amenities',
                    style: GoogleFonts.inter(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _amenityOptions.map((amenity) {
                      final isSelected = _selectedAmenities.contains(amenity);
                      return FilterChip(
                        label: Text(amenity),
                        selected: isSelected,
                        onSelected: (selected) {
                          setState(() {
                            if (selected) {
                              _selectedAmenities.add(amenity);
                            } else {
                              _selectedAmenities.remove(amenity);
                            }
                          });
                        },
                        backgroundColor: Colors.white,
                        selectedColor: const Color(0xFFEFF6FF),
                        checkmarkColor: const Color(0xFF0052CC),
                        labelStyle: TextStyle(
                          color: isSelected ? const Color(0xFF0052CC) : Colors.grey[700],
                          fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                        ),
                        side: BorderSide(
                          color: isSelected ? const Color(0xFF0052CC) : Colors.grey.shade300,
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Property Media',
                    style: GoogleFonts.inter(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      GestureDetector(
                        onTap: _pickMedia,
                        child: Container(
                          width: 56,
                          height: 56,
                          decoration: const BoxDecoration(
                            color: Color(0xFF0052CC),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.add, color: Colors.white, size: 28),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Tap + to select photos and videos for this listing.',
                          style: GoogleFonts.poppins(color: Colors.grey[700]),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildMediaPreview(),
                  if (_selectedMedia.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: _pickMedia,
                        child: Text(
                          'Add More',
                          style: GoogleFonts.inter(color: const Color(0xFF0052CC)),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: _isSaving || _isUploadingMedia ? null : _saveProperty,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0052CC),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    child: Text(
                      _isSaving || _isUploadingMedia
                          ? 'Saving...'
                          : (isEditing ? 'Update Property' : 'Save Property'),
                      style: GoogleFonts.inter(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _buildDropdownDecoration(String label) {
    return InputDecoration(
      labelText: label,
      fillColor: Colors.grey[50],
      filled: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFF0052CC), width: 1.5),
      ),
    );
  }

  // DEBOUNCED GEOCODING
  Timer? _debounce;
  void _debounceGeocoding() {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 1500), () {
      if (_selectedState != null && _selectedCity != null && _streetController.text.isNotEmpty) {
        _verifyLocationAutomatically();
      }
    });
  }

  Future<void> _verifyLocationAutomatically() async {
    setState(() {
      _isVerifying = true;
      _locationSelected = false;
    });

    final fullAddress = '${_streetController.text.trim()}, $_selectedCity, $_selectedState, $_selectedCountry';
    
    try {
      final url = Uri.parse(
          'https://nominatim.openstreetmap.org/search?q=${Uri.encodeComponent(fullAddress)}&format=json&limit=1');
      final response = await http.get(url, headers: {
        'User-Agent': 'ChikaApp/1.0',
      });

      if (response.statusCode == 200) {
        final List data = jsonDecode(response.body);
        if (data.isNotEmpty) {
          setState(() {
            _selectedLat = double.tryParse(data[0]['lat'].toString());
            _selectedLng = double.tryParse(data[0]['lon'].toString());
            _locationSelected = true;
          });
        }
      }
    } catch (e) {
      debugPrint('Auto-geocoding error: $e');
    } finally {
      setState(() => _isVerifying = false);
    }
  }

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    required String hintText,
    required String? Function(String?) validator,
    IconData? icon,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        hintText: hintText,
        prefixIcon: icon != null ? Icon(icon, color: const Color(0xFF0052CC)) : null,
        fillColor: Colors.white,
        filled: true,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFF0052CC)),
        ),
      ),
    );
  }
}