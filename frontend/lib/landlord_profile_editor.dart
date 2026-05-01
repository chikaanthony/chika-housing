import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'landlord_profile_page.dart';

class LandlordProfileEditor extends StatefulWidget {
  const LandlordProfileEditor({super.key});

  @override
  State<LandlordProfileEditor> createState() => _LandlordProfileEditorState();
}

class _LandlordProfileEditorState extends State<LandlordProfileEditor> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final ImagePicker _imagePicker = ImagePicker();

  bool _isPreviewMode = false;
  bool _isSaving = false;

  late TextEditingController _nameController;
  late TextEditingController _bioController;
  late TextEditingController _yearsController;
  late TextEditingController _locationController;
  late TextEditingController _photoUrlController;

  String? _tempPhotoUrl;
  bool _idVerified = false;
  bool _deedVerified = false;
  String _idVerificationStatus = 'pending';
  String _deedVerificationStatus = 'pending';

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _bioController = TextEditingController();
    _yearsController = TextEditingController();
    _locationController = TextEditingController();
    _photoUrlController = TextEditingController();
    _loadUserData();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    _yearsController.dispose();
    _locationController.dispose();
    _photoUrlController.dispose();
    super.dispose();
  }

  Future<void> _loadUserData() async {
    final currentUser = _auth.currentUser;
    if (currentUser == null) return;

    try {
      final userDoc =
          await _firestore.collection('users').doc(currentUser.uid).get();
      if (userDoc.exists) {
        final data = userDoc.data()!;
        if (!mounted) return;
        setState(() {
          _nameController.text = data['name'] ?? '';
          _bioController.text = data['bio'] ?? '';
          _yearsController.text = (data['yearsOfExperience'] ?? '').toString();
          _locationController.text = data['location'] ?? '';
          _tempPhotoUrl = data['photoUrl'] ?? '';
          _photoUrlController.text = _tempPhotoUrl ?? '';
          _idVerified = data['idVerified'] ?? false;
          _deedVerified = data['deedVerified'] ?? false;
          _idVerificationStatus = data['idVerificationStatus'] ?? 'pending';
          _deedVerificationStatus = data['deedVerificationStatus'] ?? 'pending';
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error loading profile: $e')),
      );
    }
  }

  Future<void> _uploadPhotoFromDevice() async {
    try {
      final XFile? image =
          await _imagePicker.pickImage(source: ImageSource.gallery);
      if (image != null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Photo selected. In production, this would upload to Cloud Storage.',
            ),
          ),
        );
        setState(() {
          _tempPhotoUrl = image.path;
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error picking image: $e')),
      );
    }
  }

  Future<void> _pickDocumentFromDevice() async {
    try {
      final XFile? file =
          await _imagePicker.pickImage(source: ImageSource.gallery);
      if (file != null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Document selected. In production, this would upload to secure Cloud Storage.',
            ),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error picking document: $e')),
      );
    }
  }

  Future<void> _saveProfile() async {
    final currentUser = _auth.currentUser;
    if (currentUser == null) return;

    if (_nameController.text.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Name is required')),
      );
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      await _firestore.collection('users').doc(currentUser.uid).update({
        'name': _nameController.text,
        'bio': _bioController.text,
        'yearsOfExperience': int.tryParse(_yearsController.text) ?? 0,
        'location': _locationController.text,
        'photoUrl': _photoUrlController.text.isNotEmpty
            ? _photoUrlController.text
            : _tempPhotoUrl,
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile saved successfully'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error saving profile: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  void _showPhotoLinkDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Paste Image Link',
          style: GoogleFonts.inter(fontWeight: FontWeight.bold),
        ),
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
            child: Text(
              'Cancel',
              style: GoogleFonts.inter(color: Colors.grey),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              setState(() {});
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0052CC),
            ),
            child: Text(
              'Save',
              style: GoogleFonts.inter(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  void _showDocumentUploadDialog(String docType) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Upload $docType',
          style: GoogleFonts.inter(fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Choose how you want to upload your $docType:',
              style: GoogleFonts.inter(color: Colors.grey[700]),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  _pickDocumentFromDevice();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0052CC),
                ),
                icon: const Icon(Icons.photo_library),
                label: Text(
                  'From Device',
                  style: GoogleFonts.inter(),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Document upload link feature coming soon',
                      ),
                    ),
                  );
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF0052CC),
                ),
                icon: const Icon(Icons.link),
                label: Text(
                  'From Link',
                  style: GoogleFonts.inter(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Landlord Profile',
          style: GoogleFonts.inter(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: const Color(0xFF0052CC),
        elevation: 0,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: GestureDetector(
                onTap: () {
                  setState(() {
                    _isPreviewMode = !_isPreviewMode;
                  });
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: _isPreviewMode ? Colors.white : Colors.grey[200],
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _isPreviewMode ? Icons.visibility : Icons.edit,
                        color: _isPreviewMode ? const Color(0xFF0052CC) : Colors.grey[700],
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _isPreviewMode ? 'View as Tenant' : 'Edit Profile',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _isPreviewMode ? const Color(0xFF0052CC) : Colors.grey[700],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: _isPreviewMode ? _buildPreviewMode() : _buildEditorMode(),
      floatingActionButton: !_isPreviewMode
          ? FloatingActionButton.extended(
              onPressed: _isSaving ? null : _saveProfile,
              backgroundColor: _isSaving ? Colors.grey[400] : const Color(0xFF0052CC),
              icon: _isSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : const Icon(Icons.save),
              label: Text(
                _isSaving ? 'Saving...' : 'Save Profile',
                style: GoogleFonts.inter(fontWeight: FontWeight.w600),
              ),
            )
          : null,
    );
  }

  Widget _buildEditorMode() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildPhotoUploadSection(),
          const SizedBox(height: 32),
          _buildFormSection(),
          const SizedBox(height: 32),
          _buildVerificationCenter(),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _buildPhotoUploadSection() {
    final photoUrl = _photoUrlController.text.isNotEmpty
        ? _photoUrlController.text
        : _tempPhotoUrl;

    return Container(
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
          Center(
            child: Stack(
              children: [
                Container(
                  width: 140,
                  height: 140,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFF0052CC),
                      width: 3,
                    ),
                    color: Colors.grey[200],
                    image: photoUrl != null && photoUrl.isNotEmpty
                        ? DecorationImage(
                            image: NetworkImage(photoUrl),
                            fit: BoxFit.cover,
                          )
                        : null,
                  ),
                  child: photoUrl == null || photoUrl.isEmpty
                      ? const Center(
                          child: Icon(
                            Icons.person,
                            size: 60,
                            color: Colors.grey,
                          ),
                        )
                      : null,
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xFF0052CC),
                    ),
                    child: PopupMenuButton<String>(
                      onSelected: (value) {
                        if (value == 'device') {
                          _uploadPhotoFromDevice();
                        } else if (value == 'link') {
                          _showPhotoLinkDialog();
                        }
                      },
                      itemBuilder: (BuildContext context) => [
                        const PopupMenuItem(
                          value: 'device',
                          child: Row(
                            children: [
                              Icon(Icons.photo, size: 18),
                              SizedBox(width: 10),
                              Text('From Device'),
                            ],
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'link',
                          child: Row(
                            children: [
                              Icon(Icons.link, size: 18),
                              SizedBox(width: 10),
                              Text('From Link'),
                            ],
                          ),
                        ),
                      ],
                      child: const Icon(
                        Icons.add,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Profile Photo',
            style: GoogleFonts.inter(
              fontSize: 14,
              color: Colors.grey[600],
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Upload from device or paste an image link',
            style: GoogleFonts.inter(
              fontSize: 13,
              color: Colors.grey[500],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Professional Information',
          style: GoogleFonts.inter(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.grey[900],
          ),
        ),
        const SizedBox(height: 16),
        _buildTextField(
          label: 'Full Name',
          controller: _nameController,
          icon: Icons.person,
        ),
        const SizedBox(height: 16),
        _buildTextField(
          label: 'Professional Bio',
          controller: _bioController,
          icon: Icons.description,
          maxLines: 4,
          hintText:
              'Tell tenants about your property management philosophy and experience...',
        ),
        const SizedBox(height: 16),
        _buildTextField(
          label: 'Years of Experience',
          controller: _yearsController,
          icon: Icons.trending_up,
          hintText: 'e.g., 5',
          keyboardType: TextInputType.number,
        ),
        const SizedBox(height: 16),
        _buildTextField(
          label: 'Primary Location',
          controller: _locationController,
          icon: Icons.location_on,
          hintText: 'City, State (e.g., Uyo, Akwa Ibom)',
        ),
      ],
    );
  }

  Widget _buildTextField({
    required String label,
    required TextEditingController controller,
    required IconData icon,
    String? hintText,
    int maxLines = 1,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(8),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        maxLines: maxLines,
        decoration: InputDecoration(
          label: Row(
            children: [
              Icon(icon, color: const Color(0xFF0052CC), size: 18),
              const SizedBox(width: 10),
              Text(label),
            ],
          ),
          hintText: hintText,
          hintStyle: GoogleFonts.inter(color: Colors.grey[400]),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.all(16),
        ),
        style: GoogleFonts.inter(),
      ),
    );
  }

  Widget _buildVerificationCenter() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Verification Center',
          style: GoogleFonts.inter(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.grey[900],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Build trust with tenants by verifying your identity and property ownership',
          style: GoogleFonts.inter(
            fontSize: 13,
            color: Colors.grey[600],
          ),
        ),
        const SizedBox(height: 16),
        _buildVerificationCard(
          title: 'Government ID Verification',
          status: _idVerificationStatus,
          isVerified: _idVerified,
          onUpload: () => _showDocumentUploadDialog('ID'),
        ),
        const SizedBox(height: 12),
        _buildVerificationCard(
          title: 'Property Deed / Ownership Proof',
          status: _deedVerificationStatus,
          isVerified: _deedVerified,
          onUpload: () => _showDocumentUploadDialog('Deed'),
        ),
      ],
    );
  }

  Widget _buildVerificationCard({
    required String title,
    required String status,
    required bool isVerified,
    required VoidCallback onUpload,
  }) {
    final statusColor = status == 'approved'
        ? Colors.green
        : status == 'pending'
            ? Colors.orange
            : Colors.red;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: statusColor.withAlpha(30),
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
            isVerified ? Icons.verified : Icons.pending_outlined,
            color: statusColor,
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
                  'Status: ${status[0].toUpperCase()}${status.substring(1)}',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: statusColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          ElevatedButton.icon(
            onPressed: onUpload,
            style: ElevatedButton.styleFrom(
              backgroundColor: status == 'approved'
                  ? Colors.green
                  : const Color(0xFF0052CC),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: Icon(
              status == 'approved' ? Icons.check : Icons.upload,
              size: 16,
            ),
            label: Text(
              status == 'approved' ? 'Verified' : 'Upload',
              style: GoogleFonts.inter(fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewMode() {
    return LandlordProfilePage(
      landlordId: _auth.currentUser?.uid ?? '',
    );
  }
}
