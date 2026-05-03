import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart';
import 'property_details_page.dart';

class LandlordProfilePage extends StatefulWidget {
  final String landlordId;

  const LandlordProfilePage({super.key, required this.landlordId});

  @override
  State<LandlordProfilePage> createState() => _LandlordProfilePageState();
}

class _LandlordProfilePageState extends State<LandlordProfilePage> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final ImagePicker _imagePicker = ImagePicker();

  bool _isEditing = false;
  bool _isSaving = false;

  late TextEditingController _bioController;
  late TextEditingController _locationController;
  late TextEditingController _photoUrlController;

  String? _tempPhotoUrl;

  @override
  void initState() {
    super.initState();
    _bioController = TextEditingController();
    _locationController = TextEditingController();
    _photoUrlController = TextEditingController();
    _loadUserData();
  }

  @override
  void dispose() {
    _bioController.dispose();
    _locationController.dispose();
    _photoUrlController.dispose();
    super.dispose();
  }

  Future<void> _loadUserData() async {
    final currentUser = _auth.currentUser;
    if (currentUser == null || currentUser.uid != widget.landlordId) return;

    try {
      final userDoc = await _firestore.collection('users').doc(currentUser.uid).get();
      if (userDoc.exists) {
        final data = userDoc.data()!;
        if (mounted) {
          setState(() {
            _bioController.text = data['bio'] ?? '';
            _locationController.text = data['location'] ?? '';
            _photoUrlController.text = data['photoUrl'] ?? '';
          });
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading profile: $e')),
        );
      }
    }
  }

  Future<void> _pickImage() async {
    showModalBottomSheet(
      context: context,
      builder: (context) => Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Update Profile Picture',
              style: GoogleFonts.inter(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 20),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Pick from Gallery'),
              onTap: () async {
                Navigator.pop(context);
                try {
                  final XFile? image = await _imagePicker.pickImage(source: ImageSource.gallery);
                  if (image != null && mounted) {
                    setState(() {
                      _tempPhotoUrl = image.path;
                    });
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Photo selected. In production, this would upload to Cloud Storage.'),
                        ),
                      );
                    }
                  }
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Error picking image: $e')),
                    );
                  }
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.link),
              title: const Text('Enter Image URL'),
              onTap: () {
                Navigator.pop(context);
                _showImageUrlDialog();
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showImageUrlDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Enter Image URL', style: GoogleFonts.inter(fontWeight: FontWeight.bold)),
        content: TextField(
          controller: _photoUrlController,
          decoration: InputDecoration(
            hintText: 'https://example.com/photo.jpg',
            hintStyle: GoogleFonts.inter(color: Colors.grey[500]),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          style: GoogleFonts.inter(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Cancel', style: GoogleFonts.inter(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () {
              setState(() {
                _tempPhotoUrl = _photoUrlController.text;
              });
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0052CC),
            ),
            child: Text('Save', style: GoogleFonts.inter(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _saveProfile() async {
    final currentUser = _auth.currentUser;
    if (currentUser == null || currentUser.uid != widget.landlordId) return;

    setState(() {
      _isSaving = true;
    });

    try {
      await _firestore.collection('users').doc(currentUser.uid).update({
        'bio': _bioController.text,
        'location': _locationController.text,
        'photoUrl': _photoUrlController.text.isNotEmpty ? _photoUrlController.text : _tempPhotoUrl,
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profile updated successfully'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error updating profile: $e')),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _firestore.collection('users').doc(widget.landlordId).snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(child: Text('Error loading profile: ${snapshot.error}'));
          }

          if (!snapshot.hasData || !snapshot.data!.exists) {
            return const Center(child: Text('Landlord profile not found'));
          }

          final userData = snapshot.data!.data()!;
          final name = userData['name'] as String? ?? 'Unknown Landlord';
          final photoUrl = _tempPhotoUrl ?? userData['photoUrl'] as String? ?? '';
          final bio = _isEditing ? _bioController.text : (userData['bio'] as String? ?? 'Dedicated to providing luxury living experiences with tenant security in mind.');
          final location = _isEditing ? _locationController.text : (userData['location'] as String? ?? 'Uyo, Akwa Ibom');
          final rating = (userData['rating'] != null) ? (userData['rating'] as double) : 4.8;
          final propertiesCount = userData['propertiesCount'] as int? ?? 12;
          final responseRate = userData['responseRate'] as String? ?? '98%';
          final responseTime = userData['responseTime'] as String? ?? 'Usually responds within 1 hour';
          final isVerified = userData['isVerified'] == true;
          final idVerified = userData['idVerified'] == true;
          final phoneVerified = userData['phoneVerified'] == true;
          final deedVerified = userData['deedVerified'] == true;
          final accountCreated = userData['accountCreated'] as Timestamp? ?? userData['createdAt'] as Timestamp?;
          final memberSince = accountCreated != null ? accountCreated.toDate() : DateTime.now();

          final currentUser = _auth.currentUser;
          final isOwner = currentUser?.uid == widget.landlordId;
          final phone = userData['phone'] ?? userData['mobile_number'] ?? '';

          return LayoutBuilder(
            builder: (context, constraints) {
              final isMobile = constraints.maxWidth < 600;
              final horizontalPadding = isMobile ? 16.0 : 20.0;

              return CustomScrollView(
                slivers: [
              SliverAppBar(
                pinned: true,
                expandedHeight: 320,
                backgroundColor: Colors.white,
                elevation: 0,
                foregroundColor: Colors.black,
                actions: [
                  if (isOwner)
                    Padding(
                      padding: const EdgeInsets.only(right: 16),
                      child: Center(
                        child: GestureDetector(
                          onTap: () {
                            setState(() {
                              _isEditing = !_isEditing;
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: _isEditing ? const Color(0xFF0052CC) : Colors.grey[200],
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _isEditing ? Icons.visibility : Icons.edit,
                                  color: _isEditing ? Colors.white : Colors.grey[700],
                                  size: 16,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _isEditing ? 'View as Tenant' : 'Edit Profile',
                                  style: GoogleFonts.inter(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: _isEditing ? Colors.white : Colors.grey[700],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  titlePadding: EdgeInsets.symmetric(horizontal: horizontalPadding, vertical: 12),
                  title: Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            color: Colors.black,
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (isVerified)
                        Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFF0052CC),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          child: Row(
                            children: [
                              const Icon(Icons.verified, color: Colors.white, size: 14),
                              const SizedBox(width: 4),
                              Text(
                                'Verified',
                                style: GoogleFonts.inter(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  background: Stack(
                    fit: StackFit.expand,
                    children: [
                      Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFFEEF3FF), Color(0xFFFFFFFF)],
                          ),
                        ),
                      ),
                      Positioned(
                        left: horizontalPadding,
                        bottom: 40,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Stack(
                              children: [
                                Container(
                                  width: 110,
                                  height: 110,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white, width: 4),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withAlpha(20),
                                        blurRadius: 18,
                                        offset: const Offset(0, 10),
                                      ),
                                    ],
                                    image: photoUrl.isNotEmpty
                                        ? DecorationImage(
                                            image: NetworkImage(photoUrl),
                                            fit: BoxFit.cover,
                                          )
                                        : null,
                                    color: photoUrl.isEmpty ? const Color(0xFF0052CC) : null,
                                  ),
                                  child: photoUrl.isEmpty
                                      ? const Center(
                                          child: Icon(Icons.person, color: Colors.white, size: 48),
                                        )
                                      : null,
                                ),
                                if (_isEditing && isOwner)
                                  Positioned(
                                    bottom: 0,
                                    right: 0,
                                    child: Container(
                                      width: 36,
                                      height: 36,
                                      decoration: const BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Color(0xFF0052CC),
                                      ),
                                      child: IconButton(
                                        icon: const Icon(Icons.camera_alt, color: Colors.white, size: 18),
                                        onPressed: _pickImage,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                const Icon(Icons.location_on, color: Color(0xFF0052CC), size: 18),
                                const SizedBox(width: 6),
                                if (_isEditing && isOwner)
                                  Expanded(
                                    child: TextField(
                                      controller: _locationController,
                                      style: GoogleFonts.inter(
                                        fontSize: 14,
                                        color: Colors.grey[700],
                                        fontWeight: FontWeight.w500,
                                      ),
                                      decoration: const InputDecoration(
                                        hintText: 'Enter location',
                                        border: InputBorder.none,
                                        contentPadding: EdgeInsets.zero,
                                      ),
                                    ),
                                  )
                                else
                                  Text(
                                    location,
                                    style: GoogleFonts.inter(
                                      fontSize: 14,
                                      color: Colors.grey[700],
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: horizontalPadding, vertical: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _buildStatCard('Rating', '$rating ⭐', 'Based on tenant reviews'),
                          _buildStatCard('Properties', '$propertiesCount', 'Active listings'),
                          _buildStatCard('Response', responseRate, 'Usually replies fast'),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'About the Landlord',
                        style: GoogleFonts.inter(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey[900],
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (_isEditing && isOwner)
                        TextField(
                          controller: _bioController,
                          maxLines: 4,
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            height: 1.6,
                            color: Colors.grey[800],
                          ),
                          decoration: InputDecoration(
                            hintText: 'Tell tenants about your property management philosophy...',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            filled: true,
                            fillColor: Colors.white,
                          ),
                        )
                      else
                        Text(
                          bio,
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            height: 1.6,
                            color: Colors.grey[800],
                          ),
                        ),
                      const SizedBox(height: 24),
                      Text(
                        'Security Checkpoints',
                        style: GoogleFonts.inter(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey[900],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          _buildBadge('ID Verified', idVerified),
                          _buildBadge('Phone Verified', phoneVerified),
                          _buildBadge('Legal Owner', deedVerified),
                          _buildBadge('Fast Responder', responseRate.contains('%')),
                        ],
                      ),
                      if (_isEditing && isOwner) ...[
                        const SizedBox(height: 24),
                        Text(
                          'Security & Verification',
                          style: GoogleFonts.inter(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey[900],
                          ),
                        ),
                        const SizedBox(height: 12),
                        _buildVerificationUpload('Government ID', idVerified),
                        const SizedBox(height: 12),
                        _buildVerificationUpload('Property Deed', deedVerified),
                      ],
                      const SizedBox(height: 28),
                      Text(
                        'Credibility Snapshot',
                        style: GoogleFonts.inter(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey[900],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withAlpha(13),
                              blurRadius: 20,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            _buildCredibilityRow('Member Since', '${(memberSince as DateTime).year}'),
                            const SizedBox(height: 14),
                            FutureBuilder<AggregateQuerySnapshot>(
                              future: _firestore.collection('reviews').where('landlordId', isEqualTo: widget.landlordId).count().get(),
                              builder: (context, reviewSnapshot) {
                                final count = reviewSnapshot.data?.count ?? 0;
                                return _buildCredibilityRow('Total Reviews', '$count');
                              },
                            ),
                            const SizedBox(height: 14),
                            _buildCredibilityRow('Response Time', responseTime),
                            if (phone.isNotEmpty) ...[
                              const SizedBox(height: 14),
                              _buildCredibilityRow(
                                'Mobile Number',
                                phone,
                                isClickable: true,
                                onTap: () async {
                                  final url = 'tel:${phone.replaceAll(RegExp(r'[^\d+]'), '')}';
                                  if (await canLaunchUrl(Uri.parse(url))) {
                                    await launchUrl(Uri.parse(url));
                                  }
                                },
                              ),
                              const SizedBox(height: 14),
                              _buildCredibilityRow(
                                'WhatsApp',
                                'Message Landlord',
                                isClickable: true,
                                onTap: () async {
                                  final cleanPhone = phone.replaceAll(RegExp(r'[^\d+]'), '');
                                  final url = 'https://wa.me/$cleanPhone?text=I am interested in your property';
                                  if (await canLaunchUrl(Uri.parse(url))) {
                                    await launchUrl(Uri.parse(url));
                                  }
                                },
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (_isEditing && isOwner) ...[
                        const SizedBox(height: 28),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: _isSaving ? null : _saveProfile,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _isSaving ? Colors.grey[400] : const Color(0xFF0052CC),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: Text(
                              _isSaving ? 'Saving...' : 'Save Changes',
                              style: GoogleFonts.inter(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ] else if (isOwner) ...[
                        const SizedBox(height: 28),
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton(
                                onPressed: () {
                                  setState(() {
                                    _isEditing = true;
                                  });
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF0052CC),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 16),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                child: Text(
                                  'Edit Profile',
                                  style: GoogleFonts.inter(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () async {
                                  await _auth.signOut();
                                  if (context.mounted) {
                                    Navigator.of(context).popUntil((route) => route.isFirst);
                                  }
                                },
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFF0052CC),
                                  padding: const EdgeInsets.symmetric(vertical: 16),
                                  side: const BorderSide(color: Color(0xFF0052CC)),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                child: Text(
                                  'Log Out',
                                  style: GoogleFonts.inter(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                       const SizedBox(height: 30),
                       Text(
                         'Property Portfolio',
                         style: GoogleFonts.inter(
                           fontSize: 18,
                           fontWeight: FontWeight.bold,
                           color: Colors.grey[900],
                         ),
                       ),
                        const SizedBox(height: 12),
                        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                          stream: _firestore
                              .collection('properties')
                              .where('ownerUid', isEqualTo: widget.landlordId) // Ensure this field exists in your 'properties' docs
                              .orderBy('createdAt', descending: true)
                              .snapshots(),
                          builder: (context, snapshot) {
                            // Diagnostics
                            if (snapshot.hasError) {
                              debugPrint('PROPERTIES_QUERY_ERROR: ${snapshot.error}');
                              debugPrint('QUERY_PARAMS: collection="properties", where="ownerUid" == "${widget.landlordId}", orderBy="createdAt" DESC');
                            }
                            if (snapshot.connectionState == ConnectionState.waiting) {
                              return const Center(
                                child: Padding(
                                  padding: EdgeInsets.all(40),
                                  child: CircularProgressIndicator(
                                    valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF0052CC)),
                                  ),
                                ),
                              );
                            }

                            if (snapshot.hasError) {
                              final errorStr = snapshot.error.toString();
                              // Specifically catch missing index errors and print the URL
                              if (errorStr.contains('https://console.firebase.google.com')) {
                                print('CRITICAL: Missing Firestore Index! Create it here:');
                                final urlIndex = errorStr.indexOf('https://console.firebase.google.com');
                                print(errorStr.substring(urlIndex));
                              } else {
                                print('DEBUG: Portfolio Firestore Error: $errorStr');
                              }

                              return Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(40),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.error_outline, size: 48, color: Color(0xFF0052CC)),
                                      const SizedBox(height: 16),
                                      Text(
                                        'Unable to load portfolio',
                                        style: GoogleFonts.inter(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.black87,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        'This usually happens if a database index is still being created.',
                                        style: GoogleFonts.inter(color: Colors.grey[600], fontSize: 13),
                                        textAlign: TextAlign.center,
                                      ),
                                      const SizedBox(height: 24),
                                      ElevatedButton(
                                        onPressed: () => setState(() {}),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: const Color(0xFF0052CC),
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                          elevation: 0,
                                        ),
                                        child: Text('Retry Loading', style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }

                            final properties = snapshot.data?.docs ?? [];
                            print('DEBUG: Portfolio found ${properties.length} properties');

                            if (properties.isEmpty) {
                              return Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(40),
                                decoration: BoxDecoration(
                                  color: Colors.grey[100],
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.home_work_outlined, size: 48, color: Colors.grey[400]),
                                    const SizedBox(height: 12),
                                    Text(
                                      'No properties listed yet',
                                      style: GoogleFonts.inter(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.grey[600],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }

                           return Column(
                             crossAxisAlignment: CrossAxisAlignment.start,
                             children: [
                               Row(
                                 mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                 children: [
                                   Text(
                                     '${properties.length} Properties',
                                     style: GoogleFonts.inter(
                                       fontSize: 13,
                                       color: Colors.grey[600],
                                       fontWeight: FontWeight.w500,
                                     ),
                                   ),
                                   if (properties.any((p) => ((p.data()?['status'] as String?) == 'rented') ||
                                       (p.data()?['available'] as bool?) == false))
                                     Text(
                                       'including ${properties.where((p) => ((p.data()?['status'] as String?) == 'rented') || (p.data()?['available'] as bool?) == false).length} Rented',
                                       style: GoogleFonts.inter(
                                         fontSize: 12,
                                         color: Colors.green[700],
                                         fontWeight: FontWeight.w600,
                                       ),
                                     ),
                                 ],
                               ),
                               const SizedBox(height: 16),
                               if (isMobile)
                                 Column(
                                   children: properties.map((propDoc) => _buildPropertyCardItem(propDoc)).toList(),
                                 )
                               else
                                 GridView.builder(
                                   shrinkWrap: true,
                                   physics: const NeverScrollableScrollPhysics(),
                                   gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                     crossAxisCount: constraints.maxWidth > 1200 ? 3 : 2,
                                     childAspectRatio: constraints.maxWidth > 1200 ? 2.8 : 2.2,
                                     crossAxisSpacing: 20,
                                     mainAxisSpacing: 20,
                                   ),
                                   itemCount: properties.length,
                                   itemBuilder: (context, index) => _buildPropertyCardItem(properties[index]),
                                 ),
                             ],
                           );
                         },
                       ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      );
    },
  ),
);
}

  Widget _buildPropertyCardItem(QueryDocumentSnapshot<Map<String, dynamic>> propDoc) {
    final data = propDoc.data();
    final name = data['name'] as String? ?? 'Untitled Property';
    final location = data['location'] as String? ?? 'Unknown';
    final priceStr = data['price'] as String? ?? '0';
    final mediaUrls = (data['mediaUrls'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [];
    final isRented = (data['status'] as String?) == 'rented' || (data['available'] as bool?) == false;
    final imageUrl = mediaUrls.isNotEmpty ? mediaUrls.first.toString() : '';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isRented ? Colors.grey[300]! : const Color(0xFF0052CC).withAlpha(40),
          width: isRented ? 1 : 2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(6),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => PropertyDetailsPage(
                  propertyId: propDoc.id,
                  title: name,
                  price: priceStr,
                  location: location,
                  mediaUrls: mediaUrls,
                ),
              ),
            );
          },
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: imageUrl.isNotEmpty
                      ? Image.network(
                          imageUrl,
                          width: 60,
                          height: 60,
                          fit: BoxFit.cover,
                          cacheWidth: 300,
                          errorBuilder: (context, error, stackTrace) => Container(
                            width: 60,
                            height: 60,
                            color: Colors.grey[200],
                            child: const Icon(Icons.home, size: 24, color: Colors.grey),
                          ),
                        )
                      : Container(
                          width: 60,
                          height: 60,
                          color: Colors.grey[200],
                          child: const Icon(Icons.home, size: 24, color: Colors.grey),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        name,
                        style: GoogleFonts.inter(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: isRented ? Colors.grey[600] : Colors.black,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.location_on_outlined, size: 12, color: Colors.grey[500]),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              location,
                              style: GoogleFonts.inter(fontSize: 12, color: Colors.grey[500]),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Text(
                            '\u20A6${NumberFormat('#,###').format(int.tryParse(priceStr.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)}/yr',
                            style: GoogleFonts.inter(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              color: const Color(0xFF0052CC),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: isRented ? Colors.grey[200] : Colors.green[50],
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isRented ? Colors.grey[400]! : Colors.green[200]!,
                                width: 1,
                              ),
                            ),
                            child: Text(
                              isRented ? 'Rented' : 'Active',
                              style: GoogleFonts.inter(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: isRented ? Colors.grey[600] : Colors.green[700],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
  Widget _buildVerificationUpload(String title, bool isVerified) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isVerified ? Colors.green.withAlpha(30) : Colors.orange.withAlpha(30),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(8),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(
            isVerified ? Icons.verified : Icons.upload,
            color: isVerified ? Colors.green : Colors.orange,
            size: 32,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey[900],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isVerified ? 'Verified' : 'Upload document to verify',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: isVerified ? Colors.green : Colors.orange,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          if (!isVerified)
            ElevatedButton.icon(
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Upload $title feature coming soon')),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0052CC),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.upload, size: 16),
              label: Text(
                'Upload',
                style: GoogleFonts.inter(fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStatCard(String label, String value, String subtitle) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(10),
              blurRadius: 18,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 12,
                color: Colors.grey[600],
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              value,
              style: GoogleFonts.inter(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.black,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              style: GoogleFonts.inter(
                fontSize: 12,
                color: Colors.grey[500],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBadge(String title, bool active) {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: active ? const Color(0xFF0052CC) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: active ? Colors.transparent : Colors.grey.shade300,
        ),
        boxShadow: [
          BoxShadow(
            color: active ? const Color.fromRGBO(0, 82, 204, 0.14) : Colors.black.withAlpha(8),
            blurRadius: active ? 20 : 12,
            offset: active ? const Offset(0, 10) : const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            active ? Icons.check_circle : Icons.help_outline,
            color: active ? Colors.white : const Color(0xFF0052CC),
            size: 18,
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: GoogleFonts.inter(
              color: active ? Colors.white : const Color(0xFF0052CC),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCredibilityRow(String label, String value, {bool isClickable = false, VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 14,
                color: Colors.grey[600],
              ),
            ),
            Text(
              value,
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isClickable ? const Color(0xFF0052CC) : Colors.black,
                decoration: isClickable ? TextDecoration.underline : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}