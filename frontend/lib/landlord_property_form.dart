import 'dart:typed_data';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:http/http.dart' as http;
import 'config/maps_config.dart';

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

  Future<void> _verifyLocation() async {
     final address = _locationController.text.trim();
     if (address.isEmpty) {
       ScaffoldMessenger.of(context).showSnackBar(
         const SnackBar(content: Text('Please enter a location first')),
       );
       return;
     }

     setState(() {
       _isVerifying = true;
     });

      try {
        final encodedAddress = Uri.encodeComponent(address);
        final url = Uri.parse(
          '${MapsConfig.geocodingBaseUrl}?address=$encodedAddress&key=${MapsConfig.googleMapsKey}',
        );

        final response = await http.get(url);

        // Chrome web CORS fix: status 0 means request blocked
        if (response.statusCode == 0) {
          throw Exception('HTTP status 0 - Possible CORS restriction. Try: chrome.exe --disable-web-security --user-data-dir="C:\\temp"');
        }

        if (response.statusCode == 200) {
         final data = jsonDecode(response.body);
         if (data['status'] == 'OK' && data['results'] != null && data['results'].isNotEmpty) {
           final result = data['results'][0];
           final location = result['geometry']['location'];
           setState(() {
             _selectedLat = location['lat'] as double?;
             _selectedLng = location['lng'] as double?;
             _locationSelected = true;
           });
           ScaffoldMessenger.of(context).showSnackBar(
             const SnackBar(content: Text('Location verified successfully!'), backgroundColor: Colors.green),
           );
         } else {
           setState(() {
             _locationSelected = false;
             _selectedLat = null;
             _selectedLng = null;
           });
           ScaffoldMessenger.of(context).showSnackBar(
             const SnackBar(content: Text('Location not found. Please check the address.')),
           );
         }
       } else {
         throw Exception('Geocoding API error: ${response.statusCode}');
       }
     } catch (e) {
       setState(() {
         _locationSelected = false;
         _selectedLat = null;
         _selectedLng = null;
       });
       ScaffoldMessenger.of(context).showSnackBar(
         SnackBar(content: Text('Error verifying location: $e')),
       );
      } finally {
        setState(() {
          _isVerifying = false;
        });
      }
    }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _locationController.dispose();
    _descriptionController.dispose();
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
        'location': _locationController.text.trim(),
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
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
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
        padding: const EdgeInsets.all(20),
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
               Column(
                 crossAxisAlignment: CrossAxisAlignment.start,
                 children: [
                    TextFormField(
                      controller: _locationController,
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Please enter a location';
                        }
                        return null;
                      },
                      decoration: InputDecoration(
                        labelText: 'Location',
                        hintText: 'Enter address (e.g., 123 Oron Road, Uyo)',
                       prefixIcon: const Icon(Icons.location_on_outlined, color: Color(0xFF0052CC)),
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
                   const SizedBox(height: 8),
                   Row(
                     children: [
                        ElevatedButton.icon(
                          onPressed: _isVerifying ? null : _verifyLocation,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0052CC),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                           icon: _isVerifying
                                 ? const SizedBox(
                                     width: 14,
                                     height: 14,
                                     child: CircularProgressIndicator(
                                       strokeWidth: 2,
                                       valueColor: AlwaysStoppedAnimation<Color?>(Colors.white),
                                     ),
                                   )
                                : const Icon(Icons.check_circle, size: 16),
                         label: Text(
                           _isVerifying ? 'Verifying...' : 'Verify Location',
                           style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600),
                         ),
                       ),
                       const SizedBox(width: 12),
                       if (_locationSelected)
                         const Icon(Icons.check_circle, color: Colors.green, size: 20)
                       else
                         Text(
                           'Coordinates required before posting',
                           style: GoogleFonts.poppins(fontSize: 11, color: Colors.grey[600]),
                         ),
                     ],
                   ),
                 ],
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
    );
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