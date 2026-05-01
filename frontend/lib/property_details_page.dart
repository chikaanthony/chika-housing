import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:vector_math/vector_math_64.dart' show Matrix4;
import 'landlord_profile_page.dart';
import 'chat_page.dart';
import 'booking_request_pending_page.dart';

class PropertyDetailsPage extends StatefulWidget {
  final String title;
  final String price;
  final String location;
  final List<String> mediaUrls;
  final String? description;
  final List<String>? amenities;
  final String propertyId;

  const PropertyDetailsPage({
    super.key,
    required this.title,
    required this.price,
    required this.location,
    required this.mediaUrls,
    this.description,
    this.amenities,
    required this.propertyId,
  });

  @override
  State<PropertyDetailsPage> createState() => _PropertyDetailsPageState();
}


class _PropertyDetailsPageState extends State<PropertyDetailsPage> {
  int _currentMediaIndex = 0;
  VideoPlayerController? _videoController;
  bool _isDescriptionExpanded = false;
  bool _videoLoadFailed = false;
  bool _videoLoadTimeout = false;
  Timer? _loadTimer;
  
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  
  Map<String, dynamic>? _landlordData;
  String? _landlordId;
  bool _isLoadingLandlord = true;
  bool _hasBooked = false;
  String? _bookingStatus;
  String? _bookingId;
  double? _propertyLat;
  double? _propertyLng;

  @override
  void initState() {
    super.initState();
    _loadCurrentMedia();
    _fetchLandlordInfo();
    // _checkExistingBooking();
    _loadPropertyCoordinates();
    // Increment view count every time property details are opened
    FirebaseFirestore.instance
        .collection('properties')
        .doc(widget.propertyId)
        .update({'views': FieldValue.increment(1)});
  }

  void _loadCurrentMedia() {
    // Reset state
    _videoLoadFailed = false;
    _videoLoadTimeout = false;
    _loadTimer?.cancel();

    if (widget.mediaUrls.isEmpty) return;

    final currentUrl = widget.mediaUrls[_currentMediaIndex];

    // Only play .mp4 or .webm on web (most compatible)
    if (_isVideoUrl(currentUrl)) {
      _videoController?.dispose();
      _videoController = VideoPlayerController.networkUrl(
        Uri.parse(currentUrl),
        videoPlayerOptions: VideoPlayerOptions(
          mixWithOthers: true,
        ),
      );

      // Set a timeout for loading (5 seconds)
      _loadTimer = Timer(const Duration(seconds: 5), () {
        if (mounted &&
            (_videoController == null ||
                !_videoController!.value.isInitialized)) {
          setState(() {
            _videoLoadTimeout = true;
          });
        }
      });

      _videoController!.initialize().then((_) {
        if (mounted) {
          _loadTimer?.cancel();
          setState(() {});
          // Mute first - required for autoplay on web
          _videoController?.setVolume(0.0);
          _videoController?.setLooping(true);
          _videoController?.play();
        }
      }).catchError((error) {
        if (mounted) {
          _loadTimer?.cancel();
          setState(() {
            _videoLoadFailed = true;
          });
        }
      });
    } else {
      _videoController?.dispose();
      _videoController = null;
    }
  }

  bool _isVideoUrl(String url) {
    final lower = url.toLowerCase();
    // Only return true for .mp4 and .webm (most web-compatible)
    return lower.endsWith('.mp4') || lower.endsWith('.webm');
  }

  @override
  void didUpdateWidget(PropertyDetailsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mediaUrls[_currentMediaIndex] !=
        widget.mediaUrls[_currentMediaIndex]) {
      _loadCurrentMedia();
    }
  }

  @override
  void dispose() {
    _videoController?.dispose();
    _loadTimer?.cancel();
    super.dispose();
  }

  Future<void> _fetchLandlordInfo() async {
    try {
      final propertyDoc = await _firestore
          .collection('properties')
          .doc(widget.propertyId)
          .get();

      if (propertyDoc.exists) {
        final propertyData = propertyDoc.data() as Map<String, dynamic>;
        final landlordId = propertyData['ownerUid'] as String?
            ?? propertyData['landlordId'] as String?;

        if (landlordId != null && landlordId.isNotEmpty) {
          final landlordDoc = await _firestore
              .collection('users')
              .doc(landlordId)
              .get();

          if (landlordDoc.exists) {
            setState(() {
              _landlordData = landlordDoc.data() as Map<String, dynamic>;
              _landlordId = landlordDoc.id;
              _isLoadingLandlord = false;
            });
            return;
          }
        }
      }
      
      setState(() {
        _isLoadingLandlord = false;
      });
    } catch (e) {
      setState(() {
        _isLoadingLandlord = false;
      });
    }
  }

  Future<void> _checkExistingBooking() async {
    final user = _auth.currentUser;
    if (user == null) return;

    try {
      final bookingQuery = await _firestore
          .collection('bookings')
          .where('tenantId', isEqualTo: user.uid)
          .where('propertyId', isEqualTo: widget.propertyId)
          .limit(1)
          .get();

      if (bookingQuery.docs.isNotEmpty) {
        final booking = bookingQuery.docs.first;
        setState(() {
          _bookingId = booking.id;
          _bookingStatus = booking['status'] as String?;
          _hasBooked = true;
        });
      }
    } catch (e) {
      // Silent fail
    }
   }

   Future<void> _loadPropertyCoordinates() async {
     try {
       final doc = await _firestore.collection('properties').doc(widget.propertyId).get();
       if (doc.exists) {
         final data = doc.data();
         if (data != null) {
           setState(() {
             _propertyLat = data['latitude'] as double?;
             _propertyLng = data['longitude'] as double?;
           });
         }
       }
     } catch (e) {
       // Silently fail; will fallback to address search
     }
   }

    Future<void> _createBooking() async {
      final user = _auth.currentUser;
      if (user == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please log in to book a property')),
        );
        return;
      }

      if (_hasBooked) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('You have already booked this property')),
        );
        return;
      }

      try {
        // Use data from widget to avoid extra fetch inconsistency
        final propertyTitle = widget.title;
        final propertyImage = widget.mediaUrls.isNotEmpty ? widget.mediaUrls.first : null;

        // Fetch property document to get landlordId
        final propertyDoc = await _firestore
            .collection('properties')
            .doc(widget.propertyId)
            .get();

        if (!propertyDoc.exists) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Property not found')),
          );
          return;
        }

        final propertyData = propertyDoc.data() as Map<String, dynamic>;
        final landlordId = propertyData['ownerUid'] as String?;
        if (landlordId == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Cannot book: Landlord information missing')),
          );
          return;
        }

        final userDoc = await _firestore.collection('users').doc(user.uid).get();
        final userData = userDoc.data() ?? {};
        final tenantName = userData['name'] ?? 'Anonymous';
        final tenantPhoto = userData['photoUrl'] ?? '';

        final bookingDoc = await _firestore.collection('bookings').add({
          'tenantId': user.uid,
          'tenantName': tenantName,
          'tenantPhoto': tenantPhoto,
          'landlordId': landlordId,
          'propertyId': widget.propertyId,
          'propertyTitle': propertyTitle,
          'propertyImage': propertyImage ?? '',
          'status': 'pending',
          'createdAt': FieldValue.serverTimestamp(),
        });

        setState(() {
          _hasBooked = true;
          _bookingId = bookingDoc.id;
          _bookingStatus = 'pending';
        });

        // Navigate to booking pending page
        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => BookingRequestPendingPage(
              bookingId: bookingDoc.id,
              propertyId: widget.propertyId,
              propertyTitle: propertyTitle,
              propertyImage: propertyImage,
              landlordId: landlordId,
              landlordName: _landlordData != null ? _landlordData!['name'] ?? 'Landlord' : 'Landlord',
              landlordPhoto: _landlordData?['photoUrl'] ?? '',
              landlordPhone: _landlordData?['phone'] ?? '',
            ),
          ),
        );
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to create booking: $e')),
        );
      }
    }


  Future<void> _openChat() async {
    final user = _auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please log in to message')),
      );
      return;
    }

    if (_landlordId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Landlord information not available')),
      );
      return;
    }

    final chatId = _generateChatId(user.uid, _landlordId!);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ChatPage(
          chatId: chatId,
          otherUserId: _landlordId!,
          otherUserName: _landlordData!['name'] ?? 'Landlord',
          otherUserPhoto: _landlordData!['photoUrl'] ?? '',
          propertyTitle: widget.title,
        ),
      ),
    );
  }

  String _generateChatId(String uid1, String uid2) {
    return uid1.hashCode <= uid2.hashCode ? '${uid1}_$uid2' : '${uid2}_$uid1';
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;
    final isDesktop = screenWidth > 900;
    final formattedPrice = '₦${NumberFormat('#,###').format(int.tryParse(widget.price.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)}/yr';
    if (isDesktop) {
      return Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          title: Text(widget.title, style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
          backgroundColor: Colors.white,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.black),
            onPressed: () => Navigator.pop(context),
          ),
          actions: [
            IconButton(icon: const Icon(Icons.share, color: Colors.black), onPressed: () {}),
          ],
        ),
        body: Row(
          children: [
            // Left: Media
            Expanded(
              flex: 5,
              child: Container(
                padding: const EdgeInsets.all(40),
                color: const Color(0xFFF8FAFC),
                child: Column(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: widget.mediaUrls.isEmpty
                            ? Container(color: Colors.grey[300])
                            : _buildMediaDisplay(),
                      ),
                    ),
                    if (widget.mediaUrls.length > 1) ...[
                      const SizedBox(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _iconCircleButton(
                            icon: Icons.fullscreen,
                            onTap: () => _showMediaGallery(context),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            '/ Media Items',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            // Right: Details
            Expanded(
              flex: 4,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(60),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildTopHeader(formattedPrice),
                    const SizedBox(height: 32),
                    _buildLocationSection(),
                    const SizedBox(height: 40),
                    const Text('About this Property', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    _buildExpandableDescription(),
                    const SizedBox(height: 40),
                    _buildAmenitiesSection(),
                    const SizedBox(height: 40),
                    _buildLandlordProfileSection(),
                    const SizedBox(height: 40),
                    _buildActionButtons(),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Mobile Layout
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      body: Stack(
        children: [
          // Media Display Area
          SizedBox(
            height: screenHeight * 0.4,
            width: double.infinity,
            child: widget.mediaUrls.isEmpty
                ? Container(color: Colors.grey[300])
                : _buildMediaDisplay(),
          ),
          Container(
            height: screenHeight * 0.4,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withAlpha(0),
                  Colors.black.withAlpha((0.2 * 255).toInt()),
                ],
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _iconCircleButton(
                    icon: Icons.arrow_back,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  Row(
                    children: [
                      _iconCircleButton(
                        icon: Icons.share,
                        onTap: () {},
                      ),
                      if (widget.mediaUrls.length > 1) ...[
                        const SizedBox(width: 8),
                        _iconCircleButton(
                          icon: Icons.fullscreen,
                          onTap: () => _showMediaGallery(context),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (widget.mediaUrls.length > 1)
            Positioned(
              bottom: 16,
              right: 20,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '/',
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
            ),
          DraggableScrollableSheet(
            initialChildSize: 0.62,
            minChildSize: 0.62,
            maxChildSize: 0.94,
            builder: (context, scrollController) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
                ),
                child: SingleChildScrollView(
                  controller: scrollController,
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 50,
                          height: 5,
                          decoration: BoxDecoration(
                            color: Colors.grey[300],
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      _buildTopHeader(formattedPrice),
                      const SizedBox(height: 8),
                      _buildLocationSection(),
                      const SizedBox(height: 22),
                      const Text(
                        'About this Property',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      _buildExpandableDescription(),
                      const SizedBox(height: 22),
                      _buildLandlordSection(),
                      const SizedBox(height: 24),
                      _buildLandlordProfileSection(),
                      const SizedBox(height: 24),
                      _buildAmenitiesSection(),
                      const SizedBox(height: 120),
                    ],
                  ),
                ),
              );
            },
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: _buildActionButtons(),
          ),
        ],
      ),
    );
  }

  Widget _buildMediaDisplay() {
    if (widget.mediaUrls.isEmpty) {
      return Container(color: Colors.grey[300]);
    }

    final currentUrl = widget.mediaUrls[_currentMediaIndex];

    if (_isVideoUrl(currentUrl)) {
      return FutureBuilder(
        future: _videoController?.initialize(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          } else if (snapshot.hasError || _videoLoadFailed || _videoLoadTimeout) {
            return Container(
              color: Colors.black,
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.error_outline, color: Colors.white, size: 48),
                    const SizedBox(height: 16),
                    const Text('Video Preview Unavailable', style: TextStyle(color: Colors.white, fontSize: 16)),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () async {
                        final url = Uri.parse(currentUrl);
                        if (await canLaunchUrl(url)) {
                          await launchUrl(url, mode: LaunchMode.externalApplication);
                        }
                      },
                      child: const Text('Open in Browser', style: TextStyle(color: Colors.blue, fontSize: 14)),
                    ),
                  ],
                ),
              ),
            );
          } else if (_videoController != null && _videoController!.value.isInitialized) {
            if (_videoController!.value.hasError) {
              return Container(
                color: Colors.black,
                child: const Center(child: Icon(Icons.error, color: Colors.white, size: 48)),
              );
            }
            return AspectRatio(
              aspectRatio: _videoController!.value.aspectRatio,
              child: VideoPlayer(_videoController!),
            );
          } else {
            return Container(color: Colors.grey[300]);
          }
        },
      );
    } else {
      if (currentUrl.startsWith('http')) {
        return Image.network(
          currentUrl,
          fit: BoxFit.cover,
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) return child;
            return const Center(child: CircularProgressIndicator());
          },
          errorBuilder: (context, error, stackTrace) {
            return Container(
              color: Colors.grey[300],
              child: const Center(child: Icon(Icons.broken_image, size: 48, color: Colors.grey)),
            );
          },
        );
      } else {
        return Image.network(currentUrl, fit: BoxFit.cover);
      }
    }
   }

  Future<void> _callLandlord() async {
    if (_landlordData == null || _landlordData!['phone'] == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Phone number not available')),
      );
      return;
    }

    final phone = _landlordData!['phone'].toString();
    final Uri phoneUri = Uri(scheme: 'tel', path: phone);
    
    if (await canLaunchUrl(phoneUri)) {
      await launchUrl(phoneUri);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cannot make phone call')),
        );
      }
    }
  }

  Future<void> _openWhatsApp() async {
    if (_landlordData == null || _landlordData!['phone'] == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Phone number not available')),
      );
      return;
    }

    final phone = _landlordData!['phone'].toString();
    final cleanPhone = phone.replaceAll(RegExp(r'[^\d+]'), '');
    final Uri whatsappUri = Uri.parse('https://wa.me/$cleanPhone');
    
    if (await canLaunchUrl(whatsappUri)) {
      await launchUrl(whatsappUri, mode: LaunchMode.externalApplication);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cannot open WhatsApp')),
        );
      }
    }
   }

  Widget _buildExpandableDescription() {
    final description = widget.description ?? 'No description provided.';
    final textSpan = TextSpan(
      text: description,
      style: const TextStyle(color: Color(0xFF616161), height: 1.6),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final textPainter = TextPainter(
              text: textSpan,
              maxLines: _isDescriptionExpanded ? null : 3,
              textDirection: ui.TextDirection.ltr,
            );
            textPainter.layout(maxWidth: constraints.maxWidth);

            final isOverflowing = textPainter.didExceedMaxLines;

            return Stack(
              children: [
                Text.rich(
                  textSpan,
                  maxLines: _isDescriptionExpanded ? null : 3,
                  overflow: TextOverflow.ellipsis,
                ),
                if (!_isDescriptionExpanded && isOverflowing)
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: Container(
                      width: 60,
                      height: 20,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [
                            Colors.transparent,
                            Colors.white,
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        if (widget.description != null && widget.description!.length > 100)
          TextButton(
            onPressed: () {
              setState(() {
                _isDescriptionExpanded = !_isDescriptionExpanded;
              });
            },
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            child: Text(
              _isDescriptionExpanded ? 'View Less' : 'View More',
              style: const TextStyle(
                color: Color(0xFF0052CC),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
      ],
    );
  }

  void _showMediaGallery(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) {
        int currentIndex = _currentMediaIndex;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Dialog(
              backgroundColor: Colors.black,
              child: Stack(
                children: [
                  SizedBox(
                    height: MediaQuery.of(context).size.height * 0.8,
                    width: double.infinity,
                    child: PageView.builder(
                      itemCount: widget.mediaUrls.length,
                      onPageChanged: (index) {
                        setDialogState(() {
                          currentIndex = index;
                        });
                      },
                      itemBuilder: (context, index) {
                        final url = widget.mediaUrls[index];
                        if (_isVideoUrl(url)) {
                          return const Center(
                            child: Icon(Icons.videocam, color: Colors.white, size: 64),
                          );
                        }
                        return Transform(
                          transform: Matrix4.identity(),
                          transformHitTests: true,
                          child: InteractiveViewer(
                            child: url.startsWith('http')
                                ? Image.network(url, fit: BoxFit.contain)
                                : Image.network(url, fit: BoxFit.contain),
                          ),
                        );
                      },
                    ),
                  ),
                  Positioned(
                    bottom: 20,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Text(
                        '${currentIndex + 1}/${widget.mediaUrls.length}',
                        style: const TextStyle(color: Colors.white, fontSize: 16),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 10,
                    right: 10,
                    child: IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _iconCircleButton({required IconData icon, required VoidCallback onTap}) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      elevation: 4,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(icon, color: Colors.black87, size: 22),
        ),
      ),
    );
  }

  Widget _buildLandlordCard() {
    final landlordName = _landlordData!['name'] ?? 'Landlord';
    final landlordPhoto = _landlordData!['photoUrl'] ?? '';
    final isVerified = _landlordData!['isVerified'] == true;
    final rating = _landlordData!['rating']?.toString() ?? '4.9';
    final responseTime = _landlordData!['responseTime'] ?? 'fast response';

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFF5FAFF),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundImage: landlordPhoto.isNotEmpty
                    ? NetworkImage(landlordPhoto)
                    : null,
                backgroundColor: const Color(0xFFE0E0E0),
                child: landlordPhoto.isEmpty
                    ? const Icon(Icons.person, size: 26, color: Colors.grey)
                    : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                     Text(
                       landlordName,
                       style: const TextStyle(
                         fontSize: 16,
                         fontWeight: FontWeight.w700,
                       ),
                       maxLines: 1,
                       overflow: TextOverflow.ellipsis,
                     ),
                        if (isVerified) ...[
                          const SizedBox(width: 6),
                          const Icon(Icons.verified, color: Color(0xFF0052CC), size: 16),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(Icons.star, size: 14, color: Colors.orange[600]),
                        const SizedBox(width: 4),
                        Text(
                          rating,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '• $responseTime',
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF6B7280),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => LandlordProfilePage(
                    landlordId: _landlordId ?? '',
                  ),
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFF0052CC),
              side: const BorderSide(color: Color(0xFF0052CC)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            icon: const Icon(Icons.person_outline, size: 18),
            label: const Text('View Landlord Profile'),
          ),
        ],
      ),
     );
   }

  IconData _getAmenityIcon(String amenity) {
    switch (amenity.toLowerCase()) {
      case '24/7 light':
        return Icons.flash_on;
      case 'water':
        return Icons.local_drink;
      case 'fenced':
        return Icons.fence;
      case 'gate':
        return Icons.door_front_door;
      case 'newly built':
        return Icons.new_releases;
      case 'renovated':
        return Icons.home_repair_service;
      case 'tiled':
        return Icons.grid_on;
      case 'fully furnished':
        return Icons.meeting_room;
      case 'completed':
        return Icons.check_circle;
      case 'uncompleted':
        return Icons.construction;
      case 'prepaid meter':
        return Icons.electric_meter;
      case 'security house':
        return Icons.security;
      case 'borehole':
        return Icons.water_drop;
      default:
        return Icons.check;
    }
  }
  Widget _buildTopHeader(String formattedPrice) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.title,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
              ),
              const SizedBox(height: 12),
              Text(
                formattedPrice,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF0052CC)),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        _buildVerifiedBadge(),
      ],
    );
  }

  Widget _buildVerifiedBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(16)),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.verified, color: Color(0xFF0052CC), size: 18),
          SizedBox(width: 6),
          Text('Verified', style: TextStyle(color: Color(0xFF0052CC), fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _buildLocationSection() {
    return InkWell(
      onTap: () async {
        Uri uri;
        if (_propertyLat != null && _propertyLng != null) {
          uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$_propertyLat,$_propertyLng');
        } else {
          final address = Uri.encodeComponent(widget.location);
          uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$address');
        }
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      },
      child: Row(
        children: [
          const Icon(Icons.location_on, color: Colors.grey, size: 18),
          const SizedBox(width: 6),
          Expanded(child: Text(widget.location, style: const TextStyle(color: Color(0xFF616161), fontSize: 15), maxLines: 1, overflow: TextOverflow.ellipsis)),
          const Text('View on Map', style: TextStyle(color: Color(0xFF0052CC), fontWeight: FontWeight.bold, fontSize: 13)),
          const Icon(Icons.arrow_forward_ios, size: 12, color: Color(0xFF0052CC)),
        ],
      ),
    );
  }

  Widget _buildLandlordSection() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: const Color(0xFFF5FAFF), borderRadius: BorderRadius.circular(22)),
      child: const Row(
        children: [
          CircleAvatar(radius: 26, backgroundColor: Color(0xFFE0E0E0), child: Icon(Icons.person, size: 26, color: Colors.grey)),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Verified Landlord', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                SizedBox(height: 6),
                Text('Trusted owner with 4.9 rating and fast response.', style: TextStyle(fontSize: 14, color: Color(0xFF6B7280))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLandlordProfileSection() {
    if (_isLoadingLandlord) {
      return const Center(child: Padding(padding: EdgeInsets.all(18), child: CircularProgressIndicator()));
    } else if (_landlordData != null) {
      return _buildLandlordCard();
    }
    return const SizedBox.shrink();
  }

  Widget _buildAmenitiesSection() {
    if ((widget.amenities ?? []).isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Amenities', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: (widget.amenities ?? []).map((amenity) {
            return _AmenityChip(icon: _getAmenityIcon(amenity), label: amenity);
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildActionButtons() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
      color: Colors.white.withAlpha(0),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(color: Colors.black.withAlpha(15), blurRadius: 18, offset: const Offset(0, 6)),
          ],
        ),
        child: Row(
          children: [
            _iconCircleButton(icon: Icons.message_outlined, onTap: _openChat),
            const SizedBox(width: 14),
            if (_hasBooked && (_bookingStatus == 'confirmed' || _bookingStatus == 'pending')) ...[
              _iconCircleButton(icon: Icons.phone, onTap: _callLandlord),
              const SizedBox(width: 12),
              _iconCircleButton(icon: Icons.chat, onTap: _openWhatsApp),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: _hasBooked
                  ? Center(
                      child: Text(
                        _bookingStatus == 'pending' ? 'Request Pending' : 'Booking Confirmed',
                        style: TextStyle(color: _bookingStatus == 'pending' ? Colors.orange : Colors.green, fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                    )
                  : SizedBox(
                      height: 56,
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => BookingRequestPendingPage(
                                bookingId: 'temp_booking_' + DateTime.now().millisecondsSinceEpoch.toString(),
                                propertyId: widget.propertyId,
                                propertyTitle: widget.title,
                                propertyImage: widget.mediaUrls.isNotEmpty ? widget.mediaUrls.first.toString() : null,
                                landlordId: _landlordId ?? '',
                                landlordName: _landlordData != null ? _landlordData!['name'] ?? 'Landlord' : 'Landlord',
                                landlordPhoto: _landlordData?['photoUrl'] ?? '',
                                landlordPhone: _landlordData?['phone'] ?? '',
                              ),
                            ),
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0052CC),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        child: const Text('Book Now', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AmenityChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _AmenityChip({
    required this.icon,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF5FAFF),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            color: const Color(0xFF0052CC).withAlpha((0.2 * 255).toInt())),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: const Color(0xFF0052CC), size: 16),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Color(0xFF0F172A),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}