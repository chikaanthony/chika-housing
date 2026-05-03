import 'dart:async';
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
import 'package:url_launcher/url_launcher.dart';
import 'full_screen_map_page.dart';
import 'utils/geocoding_helper.dart';
import 'utils/location_helper.dart';
import 'chat_page.dart';
import 'admin/migration_page.dart';
import 'login_view.dart';
import 'widgets/chika_loading.dart';
import 'services/offline_service.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'widgets/connectivity_banner.dart';

class TenantDashboard extends StatefulWidget {
  final String? initialSearchQuery;

  const TenantDashboard({super.key, this.initialSearchQuery});

  @override
  State<TenantDashboard> createState() => _TenantDashboardState();
}

class _TenantDashboardState extends State<TenantDashboard> with TickerProviderStateMixin {
  static _TenantDashboardState? instance;

  // State Variables
  bool _isNearbyMode = false;
  String? _userName;
  bool _showTabs = false;
  String _activeTab = 'All';
  int _selectedIndex = 0;
  late AnimationController _glowController;
  late AnimationController _shakeController;

  // Controllers & Data
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final List<String> _tabs = ['All', 'Houses', 'Location', 'Landlords'];
  Position? _currentPosition;
  bool _isLoadingLocation = false;
  double? _minPrice;
  double? _maxPrice;
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _usersCache = [];
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _landlordCache = [];
  StreamSubscription<QuerySnapshot>? _usersSubscription;
  bool _isOffline = false;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  List<Map<String, dynamic>> _cachedProperties = [];

  @override
  void initState() {
    super.initState();
    instance = this;
    _searchController.addListener(() {
      setState(() {
        _showTabs = _searchController.text.trim().isNotEmpty;
      });
    });
    // Set initial search query if provided
    if (widget.initialSearchQuery != null && widget.initialSearchQuery!.isNotEmpty) {
      _searchController.text = widget.initialSearchQuery!;
    }
    _listenToUsers();
    _loadCurrentUser();

    _glowController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );

    _initConnectivity();
    _loadCache();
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

  Future<void> _initConnectivity() async {
    final connectivity = Connectivity();
    final result = await connectivity.checkConnectivity();
    _updateConnectionStatus(result);
    _connectivitySubscription = connectivity.onConnectivityChanged.listen(_updateConnectionStatus);
  }

  void _updateConnectionStatus(List<ConnectivityResult> results) {
    setState(() {
      _isOffline = results.contains(ConnectivityResult.none);
    });
    if (!_isOffline) {
      debugPrint('Back Online: Refreshing data...');
    }
  }

  void _loadCache() {
    setState(() {
      _cachedProperties = OfflineService.getCachedProperties();
    });
  }

  Future<void> _handleRefresh() async {
    // Reload user data
    await _loadCurrentUser();
    
    // Check connectivity again
    final connectivity = Connectivity();
    final result = await connectivity.checkConnectivity();
    _updateConnectionStatus(result);

    // Reload nearby locations if active
    if (_isNearbyMode) {
      await _enableNearbyMode();
    }

    // Add a slight delay for better UX
    await Future.delayed(const Duration(milliseconds: 800));
  }


  void _listenToUsers() {
    _usersSubscription = FirebaseFirestore.instance.collection('users').snapshots().listen(
      (snapshot) {
        setState(() {
          _usersCache = snapshot.docs;
          _landlordCache = snapshot.docs.where((u) {
            final role = u.data()['role'] as String?;
            return role?.toLowerCase() == 'landlord';
          }).toList();
        });
      },
      onError: (e) {
        print('Error listening to users: $e');
      },
    );
  }

  @override
  void dispose() {
    if (instance == this) instance = null;
    _usersSubscription?.cancel();
    _searchController.dispose();
    _searchFocusNode.dispose();
    _glowController.dispose();
    _shakeController.dispose();
    _connectivitySubscription?.cancel();
    super.dispose();
  }

  void _triggerGuestRestriction() {
    _shakeController.forward(from: 0.0);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Please Sign In to CHIKA to access this feature'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ),
    );
  }

  void _onItemTapped(int index) {
    if (FirebaseAuth.instance.currentUser == null && (index == 2 || index == 3 || index == 4)) {
      _triggerGuestRestriction();
      return;
    }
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

  void _showPriceFilterBottomSheet() {
    final TextEditingController minController = TextEditingController(text: _minPrice?.toInt().toString() ?? '');
    final TextEditingController maxController = TextEditingController(text: _maxPrice?.toInt().toString() ?? '');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
            left: 24,
            right: 24,
            top: 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Filter by Price',
                    style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: minController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Min Price',
                        prefixText: '₦ ',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Color(0xFF0052CC), width: 2),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: TextField(
                      controller: maxController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Max Price',
                        prefixText: '₦ ',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Color(0xFF0052CC), width: 2),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        setState(() {
                          _minPrice = null;
                          _maxPrice = null;
                        });
                        Navigator.pop(context);
                      },
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        side: BorderSide(color: Colors.grey[300]!),
                      ),
                      child: Text(
                        'Clear',
                        style: GoogleFonts.inter(
                          fontWeight: FontWeight.w600,
                          color: Colors.black87,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        setState(() {
                          _minPrice = double.tryParse(minController.text);
                          _maxPrice = double.tryParse(maxController.text);
                        });
                        Navigator.pop(context);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0052CC),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Text(
                        'Apply',
                        style: GoogleFonts.inter(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
            ],
          ),
        );
      },
    );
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
            child: Padding(
              padding: const EdgeInsets.only(top: 80),
              child: ChikaLoading(message: 'Fetching top properties...'),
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
        
        // Update cache when new data arrives
        if (properties.isNotEmpty) {
          OfflineService.cacheProperties(properties);
        }

        List<Map<String, dynamic>> displayData = [];
        if (snapshot.connectionState == ConnectionState.waiting && _cachedProperties.isNotEmpty) {
           displayData = _cachedProperties;
        } else if (properties.isNotEmpty) {
           displayData = properties.map((doc) {
             final data = doc.data();
             data['id'] = doc.id;
             return data;
           }).toList();
        } else if (_isOffline && _cachedProperties.isNotEmpty) {
           displayData = _cachedProperties;
        }

        // Apply nearby filter
        if (_isNearbyMode && _currentPosition != null) {
          displayData = displayData.where((data) {
            final lat = data['latitude'] as double?;
            final lng = data['longitude'] as double?;
            if (lat == null || lng == null) return false;
            final distance = Geolocator.distanceBetween(
              _currentPosition!.latitude,
              _currentPosition!.longitude,
              lat,
              lng,
            );
            return distance <= 20000;
          }).toList();
        }

        // Apply search & tab filter
        final query = _searchController.text.trim().toLowerCase();
        if (query.isNotEmpty) {
          displayData = displayData.where((data) {
            final name = (data['name'] as String?)?.toLowerCase() ?? '';
            final location = (data['location'] as String?)?.toLowerCase() ?? '';
            return name.contains(query) || location.contains(query);
          }).toList();
        }

        if (displayData.isEmpty) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 80),
                child: ChikaLoading(message: 'Fetching top properties...'),
              ),
            );
          }
          
          String emptyTitle = 'No properties found';
          String emptySubtitle = 'Try adjusting your search or filters';
          if (_isNearbyMode) {
            emptyTitle = 'No properties nearby';
            emptySubtitle = 'Try searching in other areas';
          }

          return SliverToBoxAdapter(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 100),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.05),
                            blurRadius: 20,
                          ),
                        ],
                      ),
                      child: Icon(Icons.search_off_rounded, size: 64, color: Colors.grey[300]),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      emptyTitle,
                      style: GoogleFonts.poppins(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: Colors.black87,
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
              childAspectRatio: 0.78,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final data = displayData[index];
                final title = data['name'] as String? ?? 'Untitled Property';
                final location = data['location'] as String? ?? 'Unknown Location';
                final price = data['price'] as String? ?? 'Price not available';
                final description = data['description'] as String?;
                final mediaUrls = (data['mediaUrls'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [];
                final amenitiesData = data['amenities'] as List<dynamic>? ?? [];
                final amenities = amenitiesData.map((e) => e.toString()).toList();

                return PropertyCard(
                  title: title,
                  location: location,
                  price: price,
                  description: description,
                  mediaUrls: mediaUrls,
                  amenities: amenities,
                  propertyId: data['id'] ?? '',
                  ownerUid: data['ownerUid'] ?? '',
                  latitude: data['latitude'] as double?,
                  longitude: data['longitude'] as double?,
                  userLatitude: _currentPosition?.latitude,
                  userLongitude: _currentPosition?.longitude,
                );
              },
              childCount: displayData.length,
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      body: Column(
        children: [
          ConnectivityBanner(isOffline: _isOffline),
          Expanded(
            child: IndexedStack(
              index: _selectedIndex,
              children: [
                _buildHomeView(),
                SearchPage(
                  initialQuery: _searchController.text,
                  userLatitude: _currentPosition?.latitude,
                  userLongitude: _currentPosition?.longitude,
                ),
                const TenantInboxPage(),
                const BookingsSavedPage(),
                const TenantProfilePage(),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: ShakeWidget(
        controller: _shakeController,
        child: SafeArea(
          child: BottomNavigationBar(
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
        ),
      ),
    );
  }

  Widget _buildHomeView() {
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _handleRefresh,
        color: const Color(0xFF0052CC),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
          SliverAppBar(
            pinned: true,
            backgroundColor: Colors.white,
            elevation: 0,
            automaticallyImplyLeading: false,
            title: Text(
              'CHIKA',
              style: GoogleFonts.inter(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.black,
              ),
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.settings_suggest_outlined, color: Colors.grey),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const MigrationPage()),
                  );
                },
              ),
            ],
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
                        : 'Discover Your Perfect Home ✨',
                    style: GoogleFonts.inter(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  if (_userName == null) ...[
                    const SizedBox(height: 8),
                    _GlowButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => LoginView()),
                        );
                      },
                      label: 'Sign In to CHIKA',
                      controller: _glowController,
                    ),
                  ],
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
                        suffixIcon: IconButton(
                          icon: Icon(
                            Icons.tune,
                            color: (_minPrice != null || _maxPrice != null) ? const Color(0xFF0052CC) : Colors.grey,
                          ),
                          onPressed: _showPriceFilterBottomSheet,
                        ),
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
  final String ownerUid;
  final double? latitude;
  final double? longitude;
  final double? userLatitude;
  final double? userLongitude;

  const PropertyCard({
    Key? key,
    required this.title,
    required this.location,
    required this.price,
    this.description,
    required this.mediaUrls,
    this.amenities,
    required this.propertyId,
    required this.ownerUid,
    this.latitude,
    this.longitude,
    this.userLatitude,
    this.userLongitude,
  }) : super(key: key);

  @override
  State<PropertyCard> createState() => _PropertyCardState();
}

class _PropertyCardState extends State<PropertyCard> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  bool _isSaved = false;

  Future<void> _openChat() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _TenantDashboardState.instance?._triggerGuestRestriction();
      return;
    }
    
    // Fetch landlord data
    final landlordDoc = await FirebaseFirestore.instance.collection('users').doc(widget.ownerUid).get();
    if (!landlordDoc.exists) return;
    
    final landlordData = landlordDoc.data();
    if (landlordData == null) return;
    final name = landlordData['name'] ?? 'Landlord';
    final photo = landlordData['photoUrl'] ?? '';
    
    final chatId = user.uid.hashCode <= widget.ownerUid.hashCode 
      ? '${user.uid}_${widget.ownerUid}' 
      : '${widget.ownerUid}_${user.uid}';

    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ChatPage(
          chatId: chatId,
          otherUserId: widget.ownerUid,
          otherUserName: name,
          otherUserPhoto: photo,
          propertyTitle: widget.title,
          propertyImage: widget.mediaUrls.isNotEmpty ? widget.mediaUrls.first : '',
        ),
      ),
    );
  }

  void _callLandlord() async {
    if (FirebaseAuth.instance.currentUser == null) {
      _TenantDashboardState.instance?._triggerGuestRestriction();
      return;
    }
    final landlordDoc = await _firestore.collection('users').doc(widget.ownerUid).get();
    if (!landlordDoc.exists) return;
    
    final phone = landlordDoc.data()?['phone']?.toString();
    if (phone == null || phone.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Landlord phone not available')),
        );
      }
      return;
    }

    final Uri phoneUri = Uri(scheme: 'tel', path: phone.replaceAll(RegExp(r'[^\d+]'), ''));
    if (await canLaunchUrl(phoneUri)) {
      await launchUrl(phoneUri);
    }
  }

  void _openWhatsApp() async {
    if (FirebaseAuth.instance.currentUser == null) {
      _TenantDashboardState.instance?._triggerGuestRestriction();
      return;
    }
    final landlordDoc = await _firestore.collection('users').doc(widget.ownerUid).get();
    if (!landlordDoc.exists) return;
    
    final phone = landlordDoc.data()?['phone']?.toString();
    if (phone == null || phone.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Landlord WhatsApp not available')),
        );
      }
      return;
    }

    final cleanPhone = phone.replaceAll(RegExp(r'[^\d+]'), '');
    final Uri whatsappUri = Uri.parse('https://wa.me/$cleanPhone');
    if (await canLaunchUrl(whatsappUri)) {
      await launchUrl(whatsappUri, mode: LaunchMode.externalApplication);
    }
  }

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
      return CachedNetworkImage(
        imageUrl: url,
        fit: BoxFit.cover,
        maxWidthDiskCache: 600,
        placeholder: (context, url) => Container(color: Colors.grey[200]),
        errorWidget: (context, url, error) => Container(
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
              userLatitude: widget.userLatitude,
              userLongitude: widget.userLongitude,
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
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
                  InkWell(
                    onTap: () async {
                      if (widget.latitude != null && widget.longitude != null) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => FullScreenMapPage(
                              latitude: widget.latitude!,
                              longitude: widget.longitude!,
                              propertyTitle: widget.title,
                              locationAddress: widget.location,
                            ),
                          ),
                        );
                      } else {
                        // Fallback: Try geocoding the address string
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Locating on map...'), duration: Duration(seconds: 1)),
                        );
                        
                        final coords = await GeocodingHelper.getCoordinatesFromAddress(
                          widget.location,
                          userLat: widget.userLatitude,
                          userLon: widget.userLongitude,
                        );
                        
                        if (!context.mounted) return;
                        
                        if (coords != null) {
                          // Self-healing: Save coordinates to Firestore for future users
                          FirebaseFirestore.instance
                              .collection('properties')
                              .doc(widget.propertyId)
                              .update({
                            'latitude': coords['latitude'],
                            'longitude': coords['longitude'],
                          }).catchError((e) => debugPrint('Error saving coords: $e'));

                          if (!context.mounted) return;
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => FullScreenMapPage(
                                latitude: coords['latitude']!,
                                longitude: coords['longitude']!,
                                propertyTitle: widget.title,
                                locationAddress: widget.location,
                              ),
                            ),
                          );
                        } else {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Could not find this location on the map')),
                          );
                        }
                      }
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          const Icon(Icons.location_on_outlined, size: 16, color: Color(0xFF0052CC)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              LocationHelper.getCleanAddress(widget.location),
                              style: GoogleFonts.poppins(
                                fontSize: 14,
                                color: const Color(0xFF0052CC),
                                fontWeight: FontWeight.w600,
                                decoration: TextDecoration.underline,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (widget.amenities != null && widget.amenities!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Wrap(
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
                    ),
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
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Divider(height: 1),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: TextButton.icon(
                          onPressed: _openChat,
                          icon: const Icon(Icons.message_outlined, size: 16),
                          label: const Text('Chat', style: TextStyle(fontSize: 12)),
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFF0052CC),
                            padding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                      Expanded(
                        child: TextButton.icon(
                          onPressed: _callLandlord,
                          icon: const Icon(Icons.phone_outlined, size: 16),
                          label: const Text('Call', style: TextStyle(fontSize: 12)),
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFF0052CC),
                            padding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                      Expanded(
                        child: TextButton.icon(
                          onPressed: _openWhatsApp,
                          icon: const Icon(Icons.chat_outlined, size: 16),
                          label: const Text('WA', style: TextStyle(fontSize: 12)),
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFF0052CC),
                            padding: EdgeInsets.zero,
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
    );
  }
}

class _GlowButton extends StatelessWidget {
  final VoidCallback onPressed;
  final String label;
  final AnimationController controller;

  const _GlowButton({
    required this.onPressed,
    required this.label,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0052CC).withOpacity(0.4 * controller.value),
                blurRadius: 15 * controller.value,
                spreadRadius: 2 * controller.value,
              ),
            ],
          ),
          child: ElevatedButton(
            onPressed: onPressed,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0052CC),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              elevation: 0,
            ),
            child: Text(label, style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
          ),
        );
      },
    );
  }
}

class ShakeWidget extends StatelessWidget {
  final Widget child;
  final AnimationController controller;

  const ShakeWidget({
    super.key,
    required this.child,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        double offset = 0.0;
        if (controller.value > 0 && controller.value < 1.0) {
          offset = 10 * (1.0 - controller.value) * (controller.value * 20 % 2 == 0 ? 1 : -1);
        }
        return Transform.translate(
          offset: Offset(offset, 0),
          child: child,
        );
      },
      child: child,
    );
  }
}
