import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shimmer/shimmer.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:url_launcher/url_launcher.dart';
import 'package:geolocator/geolocator.dart';
import 'full_screen_map_page.dart';
import 'utils/geocoding_helper.dart';
import 'utils/location_helper.dart';
import 'property_details_page.dart';
import 'chat_page.dart';
import 'widgets/chika_loading.dart';
import 'services/offline_service.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'widgets/connectivity_banner.dart';

class SearchPage extends StatefulWidget {
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? initialQuery;

  const SearchPage({
    super.key,
    this.controller,
    this.focusNode,
    this.initialQuery,
    this.userLatitude,
    this.userLongitude,
  });

  final double? userLatitude;
  final double? userLongitude;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final TextEditingController _localController = TextEditingController();
  final FocusNode _localFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();

  TextEditingController get _controller => widget.controller ?? _localController;
  FocusNode get _focusNode => widget.focusNode ?? _localFocusNode;

  List<String> _searchHistory = [];
  bool _showAllHistory = false;
  bool _isLoadingHistory = true;
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _allProperties = [];
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _filteredProperties = [];
  bool _isLoadingProperties = true;
  bool _isOffline = false;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  List<Map<String, dynamic>> _cachedProperties = [];

  @override
  void initState() {
    super.initState();
    if (widget.initialQuery != null && widget.initialQuery!.isNotEmpty) {
      _controller.text = widget.initialQuery!;
    }
    _controller.addListener(_onQueryChanged);
    _loadSearchHistory();
    _loadAllProperties();
    _initConnectivity();
    _loadCache();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusNode.requestFocus();
    });
  }

  void _onQueryChanged() {
    final query = _controller.text.trim().toLowerCase();
    if (query.isEmpty) {
      setState(() {
        _filteredProperties = _allProperties;
      });
    } else {
      setState(() {
        _filteredProperties = _allProperties.where((doc) {
          final data = doc.data();
          final name = (data['name'] as String?)?.toLowerCase() ?? '';
          final location = (data['location'] as String?)?.toLowerCase() ?? '';
          return name.contains(query) || location.contains(query);
        }).toList();
      });
    }
  }

  @override
  void dispose() {
    if (widget.controller == null) {
      _localController.dispose();
    }
    if (widget.focusNode == null) {
      _localFocusNode.dispose();
    }
    _scrollController.dispose();
    _connectivitySubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadSearchHistory() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      setState(() => _isLoadingHistory = false);
      return;
    }

    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('searchHistory')
          .orderBy('timestamp', descending: true)
          .limit(10)
          .get();

      setState(() {
        _searchHistory = doc.docs
            .map((d) => (d.data()['query'] as String?) ?? '')
            .where((q) => q.isNotEmpty)
            .toList();
        _isLoadingHistory = false;
      });
    } catch (e) {
      print('Error loading search history: $e');
      setState(() => _isLoadingHistory = false);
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

  void _onLocationSelected(Map<String, dynamic> selection) {
    final lat = double.tryParse(selection['lat'].toString());
    final lon = double.tryParse(selection['lon'].toString());
    final displayName = selection['display_name'] ?? '';

    _controller.text = displayName;
    
    if (lat != null && lon != null) {
      setState(() {
        _filteredProperties = _allProperties.where((doc) {
          final data = doc.data();
          final propLat = data['latitude'] as double?;
          final propLng = data['longitude'] as double?;
          if (propLat == null || propLng == null) return false;

          final distance = Geolocator.distanceBetween(lat, lon, propLat, propLng);
          return distance < 10000; // Within 10km
        }).toList();
      });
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
  }

  void _loadCache() {
    setState(() {
      _cachedProperties = OfflineService.getCachedProperties();
    });
  }

  Future<void> _handleRefresh() async {
    // Refresh properties
    await _loadAllProperties();
    
    // Check connectivity again
    final connectivity = Connectivity();
    final result = await connectivity.checkConnectivity();
    _updateConnectionStatus(result);

    // Add a slight delay for better UX
    await Future.delayed(const Duration(milliseconds: 800));
  }


  Future<void> _loadAllProperties() async {
    setState(() => _isLoadingProperties = true);
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('properties')
          .orderBy('createdAt', descending: true)
          .limit(30)
          .get();
      
      if (snapshot.docs.isNotEmpty) {
        OfflineService.cacheProperties(snapshot.docs);
      }

      setState(() {
        _allProperties = snapshot.docs;
        _filteredProperties = snapshot.docs;
        _isLoadingProperties = false;
      });
    } catch (e) {
      print('Error loading properties: $e');
      setState(() => _isLoadingProperties = false);
    }
  }

  Future<void> _clearAllHistory() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final batch = FirebaseFirestore.instance.batch();
      final historyRef = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('searchHistory');
      final snapshot = await historyRef.get();
      for (var doc in snapshot.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
      setState(() {
        _searchHistory.clear();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Search history cleared')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error clearing history: $e')),
      );
    }
  }

  Future<void> _deleteHistoryItem(String query) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final historyRef = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('searchHistory');
      final snapshot = await historyRef
          .where('query', isEqualTo: query)
          .limit(1)
          .get();
      if (snapshot.docs.isNotEmpty) {
        await historyRef.doc(snapshot.docs.first.id).delete();
        setState(() {
          _searchHistory.remove(query);
        });
      }
    } catch (e) {
      print('Error deleting history item: $e');
    }
  }

  Future<void> _saveQuery(String query) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || query.trim().isEmpty) return;

    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('searchHistory')
          .add({
        'query': query.trim(),
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      print('Error saving search query: $e');
    }
  }

  void _onHistoryTap(String query) {
    _controller.text = query;
    _controller.selection = TextSelection.fromPosition(
      TextPosition(offset: query.length),
    );
    // Trigger search by calling the listener
    _onQueryChanged();
    _focusNode.requestFocus();
  }

   void _onSearchSubmitted(String query) async {
     if (query.trim().isNotEmpty) {
       await _saveQuery(query.trim());
     }
     // Navigate to property results (use Home view with active search)
     Navigator.pushReplacementNamed(context, '/dashboard', arguments: query);
   }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      body: SafeArea(
        child: Column(
          children: [
            ConnectivityBanner(isOffline: _isOffline),
            // Search Bar
            Padding(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 800),
                  child: Autocomplete<Map<String, dynamic>>(
                    optionsBuilder: (TextEditingValue textEditingValue) {
                      return _searchLocation(textEditingValue.text);
                    },
                    displayStringForOption: (option) => option['display_name'] ?? '',
                    onSelected: _onLocationSelected,
                    fieldViewBuilder: (context, textEditingController, focusNode, onFieldSubmitted) {
                      // Sync with our controller
                      if (textEditingController.text.isEmpty && _controller.text.isNotEmpty) {
                        textEditingController.text = _controller.text;
                      }
                      textEditingController.addListener(() {
                        if (textEditingController.text != _controller.text) {
                          _controller.text = textEditingController.text;
                        }
                      });

                      return Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.05),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: TextField(
                          controller: textEditingController,
                          focusNode: focusNode,
                          decoration: InputDecoration(
                            hintText: 'Search city, street or area...',
                            hintStyle: GoogleFonts.poppins(color: Colors.grey[400]),
                            prefixIcon: const Icon(Icons.location_on_outlined, color: Color(0xFF0052CC)),
                            suffixIcon: textEditingController.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear, color: Colors.grey),
                                    onPressed: () {
                                      textEditingController.clear();
                                      _controller.clear();
                                      _loadAllProperties();
                                    },
                                  )
                                : null,
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          onSubmitted: (val) => _onSearchSubmitted(val),
                        ),
                      );
                    },
                    optionsViewBuilder: (context, onSelected, options) {
                      return Align(
                        alignment: Alignment.topLeft,
                        child: Material(
                          elevation: 4.0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          child: Container(
                            width: MediaQuery.of(context).size.width - 64,
                            constraints: const BoxConstraints(maxHeight: 250),
                            child: ListView.builder(
                              padding: EdgeInsets.zero,
                              itemCount: options.length,
                              itemBuilder: (context, index) {
                                final option = options.elementAt(index);
                                return ListTile(
                                  leading: const Icon(Icons.location_city, color: Color(0xFF0052CC), size: 18),
                                  title: Text(option['display_name'] ?? '', 
                                    style: GoogleFonts.inter(fontSize: 13, color: Colors.black87),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  onTap: () => onSelected(option),
                                );
                              },
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
            const Divider(height: 1, color: Colors.grey),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _handleRefresh,
                color: const Color(0xFF0052CC),
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  controller: _scrollController,
                  slivers: [
                  // Search History Section
                  if (_searchHistory.isNotEmpty) ...[
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Recent Searches',
                              style: GoogleFonts.inter(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: Colors.black87,
                              ),
                            ),
                            TextButton(
                              onPressed: _clearAllHistory,
                              child: Text(
                                'Clear All',
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: Colors.red[400],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final displayList = _showAllHistory
                              ? _searchHistory
                              : _searchHistory.take(5).toList();
                          if (index >= displayList.length) return null;
                          final query = displayList[index];
                           return ListTile(
                             contentPadding:
                                 const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                             leading: const Icon(Icons.history, color: Colors.grey, size: 20),
                             title: Text(
                               query,
                               style: GoogleFonts.inter(fontSize: 14, color: Colors.black87),
                               maxLines: 1,
                               overflow: TextOverflow.ellipsis,
                             ),
                             trailing: IconButton(
                              icon: const Icon(Icons.close, color: Colors.grey, size: 18),
                              onPressed: () => _deleteHistoryItem(query),
                            ),
                            onTap: () => _onHistoryTap(query),
                          );
                        },
                        childCount: _showAllHistory
                            ? _searchHistory.length
                            : (_searchHistory.length > 5 ? 5 : _searchHistory.length),
                      ),
                    ),
                    if (_searchHistory.length > 5 && !_showAllHistory)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Center(
                            child: TextButton(
                              onPressed: () {
                                setState(() {
                                  _showAllHistory = true;
                                });
                              },
                              child: Text(
                                'Show More',
                                style: GoogleFonts.inter(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF0052CC),
                                ),
                                ),
                              ),
                          ),
                         ),
                      ),
                     const SliverToBoxAdapter(
                      child: Divider(height: 24, color: Colors.grey),
                    ),
                  ],

                  // Discovery Grid Header
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      child: Text(
                        'Discover',
                        style: GoogleFonts.inter(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: Colors.black87,
                        ),
                      ),
                    ),
                  ),

                  // Discovery Grid
                  if (_isLoadingProperties)
                    const SliverFillRemaining(
                      child: ChikaLoading(message: 'Searching properties...'),
                    )
                  else if (_filteredProperties.isEmpty)
                    SliverToBoxAdapter(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(40),
                          child: Column(
                            children: [
                              Icon(Icons.search_off, size: 60, color: Colors.grey[300]),
                              const SizedBox(height: 4),
                              Text(
                                'No properties match your search',
                                style: GoogleFonts.inter(fontSize: 16, color: Colors.grey[600]),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      sliver: SliverLayoutBuilder(
                        builder: (context, constraints) {
                          final isMobile = constraints.crossAxisExtent < 600;
                          final isTablet = constraints.crossAxisExtent >= 600 && constraints.crossAxisExtent < 1000;
                          final crossAxisCount = isMobile ? 2 : (isTablet ? 3 : 4);

                          return SliverGrid(
                            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: crossAxisCount,
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 12,
                              childAspectRatio: 0.75,
                            ),
                            delegate: SliverChildBuilderDelegate(
                              (context, index) {
                                final doc = _filteredProperties[index];
                                final data = doc.data();
                                final mediaUrls = (data['mediaUrls'] as List<dynamic>?)?.cast<String>() ?? [];
                                final imageUrl = mediaUrls.isNotEmpty ? mediaUrls.first : '';
                                 return _DiscoveryCard(
                                  imageUrl: imageUrl,
                                  propertyId: doc.id,
                                  title: data['name'] ?? 'Untitled',
                                  location: data['location'] ?? 'Unknown',
                                  price: data['price'] ?? 'Price not available',
                                  ownerUid: data['ownerUid'] ?? '',
                                  latitude: data['latitude'] as double?,
                                  longitude: data['longitude'] as double?,
                                  userLatitude: widget.userLatitude,
                                  userLongitude: widget.userLongitude,
                                );
                              },
                              childCount: _filteredProperties.length,
                            ),
                          );
                        },
                      ),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 80)),
                ],
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}
class _DiscoveryCard extends StatelessWidget {
  final String imageUrl;
  final String propertyId;
  final String title;
  final String location;
  final String price;
  final String ownerUid;
  final double? latitude;
  final double? longitude;
  final double? userLatitude;
  final double? userLongitude;

  const _DiscoveryCard({
    required this.imageUrl,
    required this.propertyId,
    required this.title,
    required this.location,
    required this.price,
    required this.ownerUid,
    this.latitude,
    this.longitude,
    this.userLatitude,
    this.userLongitude,
  });

  Future<void> _openChat(BuildContext context) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    
    final landlordDoc = await FirebaseFirestore.instance.collection('users').doc(ownerUid).get();
    if (!landlordDoc.exists) return;
    
    final landlordData = landlordDoc.data()!;
    final name = landlordData['name'] ?? 'Landlord';
    final photo = landlordData['photoUrl'] ?? '';
    
    final chatId = user.uid.hashCode <= ownerUid.hashCode 
      ? '${user.uid}_${ownerUid}' 
      : '${ownerUid}_${user.uid}';

    if (!context.mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ChatPage(
          chatId: chatId,
          otherUserId: ownerUid,
          otherUserName: name,
          otherUserPhoto: photo,
          propertyTitle: title,
          propertyImage: imageUrl,
        ),
      ),
    );
  }

  Future<void> _callLandlord(BuildContext context) async {
    final landlordDoc = await FirebaseFirestore.instance.collection('users').doc(ownerUid).get();
    if (!landlordDoc.exists) return;
    
    final phone = landlordDoc.data()?['phone']?.toString();
    if (phone == null || phone.isEmpty) {
      if (context.mounted) {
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

  Future<void> _openWhatsApp(BuildContext context) async {
    final landlordDoc = await FirebaseFirestore.instance.collection('users').doc(ownerUid).get();
    if (!landlordDoc.exists) return;
    
    final phone = landlordDoc.data()?['phone']?.toString();
    if (phone == null || phone.isEmpty) {
      if (context.mounted) {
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
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => PropertyDetailsPage(
              title: title,
              price: price,
              location: location,
              mediaUrls: imageUrl.isNotEmpty ? [imageUrl] : [],
              propertyId: propertyId,
              userLatitude: userLatitude,
              userLongitude: userLongitude,
            ),
          ),
        );
      },
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                child: imageUrl.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: imageUrl,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        maxWidthDiskCache: 600,
                        placeholder: (context, url) => Shimmer.fromColors(
                          baseColor: Colors.grey[200]!,
                          highlightColor: Colors.grey[100]!,
                          child: Container(color: Colors.grey[200]),
                        ),
                        errorWidget: (context, url, error) => Container(
                          color: Colors.grey[300],
                          child: const Icon(Icons.broken_image, color: Colors.grey),
                        ),
                      )
                    : Container(
                        color: Colors.grey[300],
                        child: const Icon(Icons.image, color: Colors.grey),
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  InkWell(
                    onTap: () async {
                      if (latitude != null && longitude != null) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => FullScreenMapPage(
                              latitude: latitude!,
                              longitude: longitude!,
                              propertyTitle: title,
                              locationAddress: location,
                            ),
                          ),
                        );
                      } else {
                        // Fallback: Try geocoding
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Locating on map...'), duration: Duration(seconds: 1)),
                        );
                        
                        final coords = await GeocodingHelper.getCoordinatesFromAddress(
                          location,
                          userLat: userLatitude,
                          userLon: userLongitude,
                        );
                        
                        if (!context.mounted) return;
                        
                        if (coords != null) {
                          // Self-healing: Save coordinates to Firestore
                          FirebaseFirestore.instance
                              .collection('properties')
                              .doc(propertyId)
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
                                propertyTitle: title,
                                locationAddress: location,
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
                    borderRadius: BorderRadius.circular(4),
                    child: Row(
                      children: [
                        const Icon(Icons.location_on_outlined, size: 12, color: Color(0xFF0052CC)),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            LocationHelper.getCleanAddress(location),
                            style: GoogleFonts.inter(
                              fontSize: 12, 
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
                  const SizedBox(height: 6),
                   Text(
                    price,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF0052CC),
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Divider(height: 1),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.message_outlined, size: 16),
                        onPressed: () => _openChat(context),
                        constraints: const BoxConstraints(),
                        padding: const EdgeInsets.all(4),
                        color: const Color(0xFF0052CC),
                      ),
                      IconButton(
                        icon: const Icon(Icons.phone_outlined, size: 16),
                        onPressed: () => _callLandlord(context),
                        constraints: const BoxConstraints(),
                        padding: const EdgeInsets.all(4),
                        color: const Color(0xFF0052CC),
                      ),
                      IconButton(
                        icon: const Icon(Icons.chat_outlined, size: 16),
                        onPressed: () => _openWhatsApp(context),
                        constraints: const BoxConstraints(),
                        padding: const EdgeInsets.all(4),
                        color: const Color(0xFF0052CC),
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
