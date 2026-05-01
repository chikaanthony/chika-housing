import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'bookings_saved_page.dart';
import 'tenant_profile_page.dart';
import 'tenant_inbox_page.dart';
import 'property_details_page.dart';
import 'landlord_profile_page.dart';
import 'search_page.dart';

class TenantDashboard extends StatefulWidget {
  final String? initialSearchQuery;

  const TenantDashboard({super.key, this.initialSearchQuery});

  @override
  State<TenantDashboard> createState() => _TenantDashboardState();
}

class _TenantDashboardState extends State<TenantDashboard> {
  // State Variables
  bool _isNearbyMode = false;
  String? _userName;
  bool _showTabs = false;
  String _activeTab = 'All';
  int _selectedIndex = 0;

  // Controllers & Data
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final List<String> _tabs = ['All', 'Houses', 'Location', 'Landlords'];
  Position? _currentPosition;
  bool _isLoadingLocation = false;
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _usersCache = [];
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _landlordCache = [];

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() {
        _showTabs = _searchController.text.trim().isNotEmpty;
      });
    });
    // Set initial search query if provided
    if (widget.initialSearchQuery != null && widget.initialSearchQuery!.isNotEmpty) {
      _searchController.text = widget.initialSearchQuery!;
    }
    _loadUsers();
    _loadCurrentUser();
  }

  Future<void> _loadCurrentUser() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
        if (doc.exists) {
          setState(() {
            _userName = doc.data()?['name'] as String?;
          });
        }
      } catch (e) {
        print('Error loading user data: $e');
      }
    }
  }

  Future<void> _loadUsers() async {
    try {
      final users = await FirebaseFirestore.instance.collection('users').get();
      setState(() {
        _usersCache = users.docs;
        _landlordCache = users.docs.where((u) => (u.data()['role'] as String?) == 'landlord').toList();
      });
    } catch (e) {
      print('Error loading users: $e');
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
    // Dismiss home search focus when switching tabs
    _searchFocusNode.unfocus();
  }

  String _getTimeBasedGreeting() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 12) {
      return 'Good morning';
    } else if (hour >= 12 && hour < 17) {
      return 'Good afternoon';
    } else if (hour >= 17 && hour < 21) {
      return 'Good evening';
    } else {
      return 'Hello';
    }
  }

  String _getGreetingEmoji() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 12) {
      return ' ☀️';
    } else if (hour >= 12 && hour < 17) {
      return ' 🌤️';
    } else if (hour >= 17 && hour < 21) {
      return ' 🌙';
    } else {
      return ' ✨';
    }
  }

  Future<void> _enableNearbyMode() async {
    setState(() {
      _isLoadingLocation = true;
    });

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Location services are disabled. Please enable them.')),
          );
        }
        setState(() {
          _isLoadingLocation = false;
          _isNearbyMode = false;
        });
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Location permission denied')),
            );
          }
          setState(() {
            _isLoadingLocation = false;
            _isNearbyMode = false;
          });
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Location permissions are permanently denied. Please enable them in settings.')),
          );
        }
        setState(() {
          _isLoadingLocation = false;
          _isNearbyMode = false;
        });
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      setState(() {
        _currentPosition = position;
        _isNearbyMode = true;
        _isLoadingLocation = false;
      });
    } catch (e) {
      setState(() {
        _isLoadingLocation = false;
        _isNearbyMode = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error getting location: $e')),
        );
      }
    }
  }

  Widget _buildLandlordGrid() {
    final query = _searchController.text.trim().toLowerCase();
    final matchingLandlords = _landlordCache.where((doc) {
      final name = (doc.data()['name'] as String?)?.toLowerCase() ?? '';
      return name.contains(query);
    }).toList();

    if (matchingLandlords.isEmpty) {
      return SliverToBoxAdapter(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 60),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.person_search, size: 60, color: Colors.grey[300]),
                const SizedBox(height: 16),
                Text(
                  'No landlords found',
                  style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.grey[700]),
                ),
                const SizedBox(height: 8),
                Text(
                  'Try a different name',
                  style: GoogleFonts.poppins(color: Colors.grey[600]),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 15,
          mainAxisSpacing: 15,
          childAspectRatio: 0.75,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final doc = matchingLandlords[index];
            final data = doc.data();
            final name = data['name'] ?? 'Unknown';
            final photoUrl = data['photoUrl'] as String?;
            final isVerified = data['verified'] as bool? ?? false;

            return GestureDetector(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => LandlordProfilePage(landlordId: doc.id),
                  ),
                );
              },
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withAlpha(8),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircleAvatar(
                      radius: 40,
                      backgroundColor: const Color(0xFF0052CC).withAlpha(20),
                      backgroundImage: photoUrl != null && photoUrl.isNotEmpty
                          ? NetworkImage(photoUrl) as ImageProvider
                          : null,
                      child: photoUrl == null || photoUrl.isEmpty
                          ? const Icon(Icons.person, size: 40, color: Color(0xFF0052CC))
                          : null,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      name,
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.black87,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (isVerified)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.verified, size: 14, color: Colors.green),
                          const SizedBox(width: 4),
                          Text(
                            'Verified',
                            style: GoogleFonts.inter(fontSize: 11, color: Colors.green),
                          ),
                        ],
                      ),
                    const SizedBox(height: 8),
                    Text(
                      'Active in Uyo',
                      style: GoogleFonts.poppins(fontSize: 10, color: Colors.grey[600]),
                    ),
                  ],
                ),
              ),
            );
          },
          childCount: matchingLandlords.length,
        ),
      ),
    );
  }

  Widget _buildPropertyList() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('properties')
          .orderBy('createdAt', descending: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return SliverToBoxAdapter(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 60),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF0052CC)),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Loading properties...',
                      style: GoogleFonts.poppins(color: Colors.grey[600]),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        if (snapshot.hasError) {
          return SliverToBoxAdapter(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 60),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.error_outline, size: 60, color: Colors.grey[300]),
                    const SizedBox(height: 16),
                    Text(
                      'Error loading properties',
                      style: GoogleFonts.poppins(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey[700],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '${snapshot.error}',
                      style: GoogleFonts.poppins(color: Colors.grey),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final properties = snapshot.data?.docs ?? [];

        // Apply nearby filter if enabled
        List<QueryDocumentSnapshot<Map<String, dynamic>>> filteredProperties = properties;
        if (_isNearbyMode && _currentPosition != null) {
          filteredProperties = properties.where((doc) {
            final data = doc.data();
            final lat = data['latitude'] as double?;
            final lng = data['longitude'] as double?;
            if (lat == null || lng == null) return false;
            final distance = Geolocator.distanceBetween(
              _currentPosition!.latitude,
              _currentPosition!.longitude,
              lat,
              lng,
            );
            return distance <= 20000; // 20km radius
          }).toList();
        }

        // Apply search & tab filter
        final query = _searchController.text.trim().toLowerCase();
        if (query.isNotEmpty) {
          if (_activeTab == 'Houses') {
            filteredProperties = filteredProperties.where((doc) {
              final name = (doc.data()['name'] as String?)?.toLowerCase() ?? '';
              return name.contains(query);
            }).toList();
          } else if (_activeTab == 'Location') {
            filteredProperties = filteredProperties.where((doc) {
              final location = (doc.data()['location'] as String?)?.toLowerCase() ?? '';
              return location.contains(query);
            }).toList();
          } else if (_activeTab == 'Landlords') {
            final matchingIds = _usersCache
                .where((u) => (u.data()['name'] as String?)?.toLowerCase()?.contains(query) ?? false)
                .map((u) => u.id)
                .toSet();
            filteredProperties = filteredProperties.where((doc) {
              final ownerId = doc.data()['ownerUid'] as String?;
              return ownerId != null && matchingIds.contains(ownerId);
            }).toList();
          } else { // All
            filteredProperties = filteredProperties.where((doc) {
              final data = doc.data();
              final name = (data['name'] as String?)?.toLowerCase() ?? '';
              final location = (data['location'] as String?)?.toLowerCase() ?? '';
              return name.contains(query) || location.contains(query);
            }).toList();
          }
        }

        if (filteredProperties.isEmpty) {
          String emptyTitle = 'No properties found';
          String emptySubtitle = 'Try a different search or tab';
          if (_searchController.text.trim().isNotEmpty) {
            if (_activeTab == 'Houses') {
              emptyTitle = 'No houses found';
              emptySubtitle = 'Try a different property name';
            } else if (_activeTab == 'Location') {
              emptyTitle = 'No properties in this location';
              emptySubtitle = 'Check the address spelling';
            } else if (_activeTab == 'Landlords') {
              emptyTitle = 'No landlords found';
              emptySubtitle = 'Landlord name may be misspelled';
            } else {
              emptyTitle = 'No matching properties';
              emptySubtitle = 'Try a different keyword';
            }
          } else {
            emptySubtitle = 'No listings available yet';
          }

          return SliverToBoxAdapter(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 60),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.search_off, size: 60, color: Colors.grey[300]),
                    const SizedBox(height: 16),
                    Text(
                      emptyTitle,
                      style: GoogleFonts.poppins(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey[700],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      emptySubtitle,
                      style: GoogleFonts.poppins(color: Colors.grey[600]),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final width = MediaQuery.of(context).size.width;
        int crossAxisCount = 1;
        if (width > 1000) {
          crossAxisCount = 4;
        } else if (width > 600) {
          crossAxisCount = 2;
        }

        return SliverPadding(
          padding: const EdgeInsets.all(20),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              crossAxisSpacing: 20,
              mainAxisSpacing: 20,
              childAspectRatio: 0.95, // Shorter card to reduce extra space
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final propertyDoc = filteredProperties[index];
                final propertyData = propertyDoc.data();
                final title = propertyData['name'] as String? ?? 'Untitled Property';
                final location = propertyData['location'] as String? ?? 'Unknown Location';
                final price = propertyData['price'] as String? ?? 'Price not available';
                final description = propertyData['description'] as String?;
                final mediaUrls = (propertyData['mediaUrls'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [];
                final amenitiesData = propertyData['amenities'] as List<dynamic>? ?? [];
                final amenities = amenitiesData.map((e) => e.toString()).toList();

                return PropertyCard(
                  title: title,
                  location: location,
                  price: price,
                  description: description,
                  mediaUrls: mediaUrls,
                  amenities: amenities,
                  propertyId: propertyDoc.id,
                );
              },
              childCount: filteredProperties.length,
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      return const Scaffold(body: Center(child: Text('Not logged in')));
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          _buildHomeView(),
          SearchPage(initialQuery: _searchController.text),
          const TenantInboxPage(),
          const BookingsSavedPage(),
          const TenantProfilePage(),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: _onItemTapped,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: const Color(0xFF0052CC),
        unselectedItemColor: Colors.grey,
        backgroundColor: Colors.white,
        elevation: 8,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_filled),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.search),
            label: 'Search',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.message_outlined),
            label: 'Messages',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.calendar_today),
            label: 'Bookings',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_outline),
            label: 'Profile',
          ),
        ],
      ),
    );
  }

  Widget _buildHomeView() {
    return SafeArea(
      child: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            backgroundColor: Colors.white,
            elevation: 0,
            automaticallyImplyLeading: false,
            title: Text(
              'Celebrity Housing',
              style: GoogleFonts.inter(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.black,
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 16),
                  Text(
                    _userName != null && _userName!.isNotEmpty
                        ? '${_getTimeBasedGreeting()}, $_userName${_getGreetingEmoji()}'
                        : _getTimeBasedGreeting() + _getGreetingEmoji(),
                    style: GoogleFonts.inter(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 16),
                  // Search Bar
                  Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5F7FB),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: TextField(
                      controller: _searchController,
                      focusNode: _searchFocusNode,
                      decoration: InputDecoration(
                        hintText: 'Search houses in Uyo...',
                        hintStyle: GoogleFonts.poppins(color: Colors.grey[500]),
                        prefixIcon: const Icon(Icons.search, color: Colors.grey),
                        suffixIcon: const Icon(Icons.tune, color: Colors.grey),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(vertical: 18),
                      ),
                    ),
                  ),
                  // Conditional Tabs
                  if (_showTabs) ...[
                    const SizedBox(height: 14),
                    SizedBox(
                      height: 44,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _tabs.length,
                        separatorBuilder: (context, index) => const SizedBox(width: 10),
                        padding: EdgeInsets.zero,
                        itemBuilder: (context, index) {
                          final label = _tabs[index];
                          final selected = label == _activeTab;
                          return GestureDetector(
                            onTap: () {
                              setState(() {
                                _activeTab = label;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                              decoration: BoxDecoration(
                                color: selected ? const Color(0xFF0052CC) : Colors.white,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: selected ? const Color(0xFF0052CC) : Colors.grey.shade300,
                                  width: 1.5,
                                ),
                                boxShadow: selected
                                    ? [
                                        BoxShadow(
                                          color: const Color(0xFF0052CC).withAlpha(50),
                                          blurRadius: 8,
                                          offset: const Offset(0, 4),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Text(
                                label,
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                                  color: selected ? Colors.white : Colors.grey[700],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  // Nearby button
                  SizedBox(
                    width: double.infinity,
                    child: _isLoadingLocation
                        ? const Center(
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : ElevatedButton.icon(
                            onPressed: _isNearbyMode ? null : _enableNearbyMode,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0052CC),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            icon: Icon(_isNearbyMode ? Icons.location_on : Icons.my_location, size: 18),
                            label: Text(
                              _isNearbyMode ? 'Showing Nearby Properties' : 'Find Houses Near Me',
                              style: GoogleFonts.inter(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ),
                    ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
          // Conditional Content: Landlord Grid or Property List
          if (_showTabs && _activeTab == 'Landlords')
            _buildLandlordGrid()
          else
            _buildPropertyList(),
        ],
      ),
    );
  }
}

// PropertyCard widget (re-usable)
class PropertyCard extends StatefulWidget {
  final String title;
  final String location;
  final String price;
  final String? description;
  final List<String> mediaUrls;
  final List<String>? amenities;
  final String propertyId;

  const PropertyCard({
    Key? key,
    required this.title,
    required this.location,
    required this.price,
    this.description,
    required this.mediaUrls,
    this.amenities,
    required this.propertyId,
  }) : super(key: key);

  @override
  State<PropertyCard> createState() => _PropertyCardState();
}

class _PropertyCardState extends State<PropertyCard> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  bool _isSaved = false;

  @override
  void initState() {
    super.initState();
    _checkIfSaved();
  }

  Future<void> _checkIfSaved() async {
    final user = _auth.currentUser;
    if (user == null) return;

    final doc = await _firestore
        .collection('users')
        .doc(user.uid)
        .collection('savedProperties')
        .doc(widget.propertyId)
        .get();

    if (mounted) {
      setState(() {
        _isSaved = doc.exists;
      });
    }
  }

  Future<void> _toggleSave() async {
    final user = _auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please log in to save properties')),
      );
      return;
    }

    final docRef = _firestore
        .collection('users')
        .doc(user.uid)
        .collection('savedProperties')
        .doc(widget.propertyId);

    try {
      if (_isSaved) {
        await docRef.delete();
        setState(() {
          _isSaved = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Property removed from saved')),
        );
      } else {
        await docRef.set({'savedAt': FieldValue.serverTimestamp()});
        setState(() {
          _isSaved = true;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Property saved')),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Error saving property')),
      );
    }
  }

  bool _isVideoUrl(String url) {
    final lower = url.toLowerCase();
    return lower.endsWith('.mp4') || lower.endsWith('.webm');
  }

  Widget _buildMediaItem(String url, {double? iconSize}) {
    if (_isVideoUrl(url)) {
      return Container(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.grey[800]),
            const Center(
              child: Icon(
                Icons.play_circle_fill,
                color: Colors.white,
                size: 48,
              ),
            ),
          ],
        ),
      );
    } else {
      return Image.network(
        url,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => Container(
          color: Colors.grey[300],
          child: Center(
            child: Icon(
              Icons.image_not_supported,
              size: iconSize ?? 40,
              color: Colors.white54,
            ),
          ),
        ),
      );
    }
  }

  Widget _buildMediaGrid() {
    final count = widget.mediaUrls.length;

    if (count == 0) {
      return const AspectRatio(
        aspectRatio: 16 / 9,
        child: Center(child: Icon(Icons.image_not_supported, size: 40, color: Colors.white54)),
      );
    }

    if (count == 1) {
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: _buildMediaItem(widget.mediaUrls[0]),
      );
    }

    if (count == 2) {
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: Row(
          children: [
            Expanded(
              child: _buildMediaItem(widget.mediaUrls[0], iconSize: 20),
            ),
            const SizedBox(width: 2),
            Expanded(
              child: _buildMediaItem(widget.mediaUrls[1], iconSize: 20),
            ),
          ],
        ),
      );
    }

    if (count == 3) {
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: _buildMediaItem(widget.mediaUrls[0], iconSize: 20),
            ),
            const SizedBox(width: 2),
            Expanded(
              flex: 1,
              child: Column(
                children: [
                  Expanded(
                    child: _buildMediaItem(widget.mediaUrls[1], iconSize: 20),
                  ),
                  const SizedBox(height: 2),
                  Expanded(
                    child: _buildMediaItem(widget.mediaUrls[2], iconSize: 20),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return AspectRatio(
      aspectRatio: 16 / 9,
      child: GridView.count(
        crossAxisCount: 2,
        mainAxisSpacing: 2,
        crossAxisSpacing: 2,
        children: List.generate(4, (index) {
          final isLastCell = index == 3;
          final showOverlay = isLastCell && count > 4;
          final imageUrl = widget.mediaUrls[index < count ? index : 3];

          return Stack(
            fit: StackFit.expand,
            children: [
              _buildMediaItem(imageUrl, iconSize: 20),
              if (showOverlay)
                Container(
                  color: Colors.black54,
                  child: Center(
                    child: Text(
                      '+${count - 3}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          );
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => PropertyDetailsPage(
              title: widget.title,
              price: widget.price,
              location: widget.location,
              mediaUrls: widget.mediaUrls,
              description: widget.description,
              amenities: widget.amenities,
              propertyId: widget.propertyId,
            ),
          ),
        );
      },
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha((0.05 * 255).toInt()),
              blurRadius: 16,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
                  child: _buildMediaGrid(),
                ),
                Positioned(
                  top: 16,
                  right: 16,
                  child: Material(
                    color: Colors.white,
                    elevation: 4,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _toggleSave,
                      child: Padding(
                        padding: const EdgeInsets.all(10.0),
                        child: Icon(
                          _isSaved ? Icons.favorite : Icons.favorite_border,
                          color: const Color(0xFF0052CC),
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    style: GoogleFonts.inter(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Colors.black87,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(Icons.location_on_outlined, size: 16, color: Colors.grey),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          widget.location,
                          style: GoogleFonts.poppins(
                            fontSize: 14,
                            color: Colors.grey[600],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '₦${NumberFormat('#,###').format(int.tryParse(widget.price.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)}/yr',
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF0052CC),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (widget.amenities != null && widget.amenities!.isNotEmpty)
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: widget.amenities!
                              .take(3)
                              .map((amenity) => Chip(
                                    label: Text(
                                      amenity,
                                      style: GoogleFonts.poppins(fontSize: 10, color: Colors.grey[700]),
                                    ),
                                    backgroundColor: Colors.grey[100],
                                    padding: EdgeInsets.zero,
                                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                    visualDensity: VisualDensity.compact,
                                  ))
                              .toList(),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
