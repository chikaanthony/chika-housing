import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:fl_chart/fl_chart.dart';

import 'landlord_property_form.dart';
import 'login_view.dart';
import 'services/auth_service.dart';
import 'landlord_activity_page.dart';
import 'landlord_inbox_page.dart';
import 'landlord_profile_editor.dart';
import 'services/offline_service.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'widgets/connectivity_banner.dart';

class LandlordHomeScreen extends StatefulWidget {
  const LandlordHomeScreen({super.key});

  @override
  State<LandlordHomeScreen> createState() => _LandlordHomeScreenState();
}

class _LandlordHomeScreenState extends State<LandlordHomeScreen> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  String? _selectedPropertyId;
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _userStream;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _propertiesStream;
  late Future<List<Map<String, dynamic>>> _statsFuture;
  bool _isOffline = false;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  @override
  void initState() {
    super.initState();
    final currentUser = _auth.currentUser;
    if (currentUser != null) {
      _userStream = _firestore.collection('users').doc(currentUser.uid).snapshots();
      _propertiesStream = _firestore
          .collection('properties')
          .where('ownerUid', isEqualTo: currentUser.uid)
          .snapshots();
      _statsFuture = _getAllStats(currentUser.uid);
      _initConnectivity();
    } else {
      _userStream = const Stream.empty();
      _propertiesStream = const Stream.empty();
      _statsFuture = Future.value([]);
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

  Future<void> _handleRefresh() async {
    final currentUser = _auth.currentUser;
    if (currentUser != null) {
      setState(() {
        _statsFuture = _getAllStats(currentUser.uid);
      });
    }
    
    final connectivity = Connectivity();
    final result = await connectivity.checkConnectivity();
    _updateConnectionStatus(result);

    await Future.delayed(const Duration(milliseconds: 800));
  }

  @override
  void dispose() {
    _connectivitySubscription?.cancel();
    super.dispose();
  }

  void _handlePropertySelect(String propertyId) {
    setState(() {
      if (_selectedPropertyId == propertyId) {
        _selectedPropertyId = null; // Deselect if already selected
      } else {
        _selectedPropertyId = propertyId;
      }
      final currentUser = _auth.currentUser;
      if (currentUser != null) {
        _statsFuture = _getAllStats(currentUser.uid);
      }
    });
  }

  void _handleLogout(BuildContext context) async {
    try {
      await AuthService().signOut();
      if (!context.mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const LoginView()),
        (route) => false,
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Logout failed: $e')),
      );
    }
  }

  Future<void> _deleteProperty(BuildContext context, String docId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Delete Property'),
          content: const Text(
            'Are you sure you want to delete this property? This action cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      try {
        final user = FirebaseAuth.instance.currentUser;
        if (user == null) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('You must be signed in.')),
            );
          }
          return;
        }

        final doc = await FirebaseFirestore.instance
            .collection('properties')
            .doc(docId)
            .get();

        if (!doc.exists) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Property not found.')),
            );
          }
          return;
        }

        final data = doc.data();
        if (data == null) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Property data not found.')),
            );
          }
          return;
        }
        if (data['ownerUid'] != user.uid) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                  content: Text('You can only delete your own properties.')),
            );
          }
          return;
        }

        await FirebaseFirestore.instance
            .collection('properties')
            .doc(docId)
            .delete();

        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Property deleted successfully.')),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to delete property: $e')),
          );
        }
      }
    }
  }

  Future<int> _getTotalListings(String uid, {String? propertyId}) async {
    try {
      Query query = FirebaseFirestore.instance.collection('properties').where('ownerUid', isEqualTo: uid);
      if (propertyId != null) {
        query = query.where(FieldPath.documentId, isEqualTo: propertyId);
      }
      final snapshot = await query.count().get();
      return snapshot.count ?? 0;
    } catch (e) {
      return 0;
    }
  }

  Future<int> _getTotalViews(String? propertyId) async {
    try {
      Query query = FirebaseFirestore.instance.collection('properties');
      if (propertyId != null) {
        query = query.where(FieldPath.documentId, isEqualTo: propertyId);
      } else {
        final user = FirebaseAuth.instance.currentUser;
        if (user != null) {
          query = query.where('ownerUid', isEqualTo: user.uid);
        }
      }

      final snapshot = await query.get();
      int totalViews = 0;
      for (var doc in snapshot.docs) {
        final data = doc.data() as Map<String, dynamic>;
        totalViews += (data['views'] as int?) ?? 0;
      }
      return totalViews;
    } catch (e) {
      return 0;
    }
  }



  Future<Map<String, dynamic>> _getInterestMetrics(String? propertyId) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return {'saves': 0};

      // Get saves count using collection group query
      // savedProperties are stored as subcollections: users/{userId}/savedProperties/{propertyId}
      if (propertyId != null) {
        // Count saves for a specific property
        final snapshot = await FirebaseFirestore.instance
            .collectionGroup('savedProperties')
            .where(FieldPath.documentId, isEqualTo: propertyId)
            .count()
            .get();
        final savesCount = snapshot.count ?? 0;
        return {'saves': savesCount};
      } else {
        // Count saves across all properties owned by this landlord
        final propertiesSnapshot = await FirebaseFirestore.instance
            .collection('properties')
            .where('ownerUid', isEqualTo: user.uid)
            .get();

        int totalSaves = 0;
        for (var propDoc in propertiesSnapshot.docs) {
          final propId = propDoc.id;
          final savesSnapshot = await FirebaseFirestore.instance
              .collectionGroup('savedProperties')
              .where(FieldPath.documentId, isEqualTo: propId)
              .count()
            .get();
          totalSaves += savesSnapshot.count ?? 0;
        }
        return {'saves': totalSaves};
      }
    } catch (e) {
      return {'saves': 0};
    }
  }

  List<FlSpot> _generateTrendData(String metricType, String? propertyId) {
    final double baseValue;
    final double step;

    switch (metricType) {
      case 'views':
        baseValue = 18.0;
        step = 10.0;
        break;
      case 'listings':
        baseValue = 2.0;
        step = 1.2;
        break;

      default:
        baseValue = 5.0;
        step = 2.0;
    }

    return List.generate(4, (index) {
      return FlSpot(index.toDouble(), baseValue + (step * index));
    });
  }

  String _getTimeBasedGreeting() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 12) {
      return 'Good Morning';
    } else if (hour >= 12 && hour < 17) {
      return 'Good Afternoon';
    } else {
      return 'Good Evening';
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      return const Scaffold(
        body: Center(child: Text('Not logged in')),
      );
    }

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(
          'Landlord Panel',
          style: GoogleFonts.inter(
            color: Colors.black,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        actions: [
          if (MediaQuery.of(context).size.width > 700) ...[
            TextButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const LandlordInboxPage(),
                  ),
                );
              },
              child: Text(
                'Messages',
                style: GoogleFonts.inter(color: const Color(0xFF0052CC)),
              ),
            ),
            TextButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const LandlordActivityPage(),
                  ),
                );
              },
              child: Text(
                'Activity',
                style: GoogleFonts.inter(color: const Color(0xFF0052CC)),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                'Switch to Tenant',
                style: GoogleFonts.inter(color: const Color(0xFF0052CC)),
              ),
            ),
            TextButton(
              onPressed: () => _handleLogout(context),
              child: Text(
                'Logout',
                style: GoogleFonts.inter(color: Colors.red),
              ),
            ),
          ] else
            IconButton(
              icon: const Icon(Icons.more_vert, color: Colors.black),
              onPressed: () {
                showModalBottomSheet(
                  context: context,
                  builder: (context) => SafeArea(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ListTile(
                          leading: const Icon(Icons.message_outlined, color: Color(0xFF0052CC)),
                          title: const Text('Messages'),
                          onTap: () {
                            Navigator.pop(context);
                            Navigator.push(context, MaterialPageRoute(builder: (context) => const LandlordInboxPage()));
                          },
                        ),
                        ListTile(
                          leading: const Icon(Icons.history_outlined, color: Color(0xFF0052CC)),
                          title: const Text('Activity'),
                          onTap: () {
                            Navigator.pop(context);
                            Navigator.push(context, MaterialPageRoute(builder: (context) => const LandlordActivityPage()));
                          },
                        ),
                        ListTile(
                          leading: const Icon(Icons.swap_horiz, color: Color(0xFF0052CC)),
                          title: const Text('Switch to Tenant'),
                          onTap: () {
                            Navigator.pop(context);
                            Navigator.pop(context);
                          },
                        ),
                        ListTile(
                          leading: const Icon(Icons.logout, color: Colors.red),
                          title: const Text('Logout', style: TextStyle(color: Colors.red)),
                          onTap: () {
                            Navigator.pop(context);
                            _handleLogout(context);
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => const LandlordPropertyForm(),
            ),
          );
        },
        backgroundColor: const Color(0xFF0052CC),
        icon: const Icon(Icons.add, color: Colors.white),
        label: Text(
          'Add Listing',
          style: GoogleFonts.inter(color: Colors.white),
        ),
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _userStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          if (!snapshot.hasData || !snapshot.data!.exists) {
            return const Center(child: Text('User data not found'));
          }

          final userData = snapshot.data!.data() ?? <String, dynamic>{};
          final name = userData['name'] as String? ?? 'Landlord';

          return Column(
            children: [
              ConnectivityBanner(isOffline: _isOffline),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _handleRefresh,
                  color: const Color(0xFF0052CC),
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
                  child: Center(
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 1200),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_getTimeBasedGreeting()}, $name',
                            style: GoogleFonts.inter(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (_selectedPropertyId != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8.0),
                              child: Row(
                                children: [
                                  Text(
                                    'Showing stats for selected property',
                                    style: GoogleFonts.inter(
                                      fontSize: 12,
                                      color: const Color(0xFF0052CC),
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  GestureDetector(
                                    onTap: () {
                                      setState(() {
                                        _selectedPropertyId = null;
                                      });
                                    },
                                    child: const Icon(Icons.close,
                                        size: 16, color: Color(0xFF0052CC)),
                                  ),
                                ],
                              ),
                            ),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final isMobile = constraints.maxWidth < 600;
                              final isTablet = constraints.maxWidth >= 600 && constraints.maxWidth < 1000;
                              final crossAxisCount = isMobile ? 2 : (isTablet ? 2 : 4);

                              return FutureBuilder<List<Map<String, dynamic>>>(
                                future: _statsFuture,
                                builder: (context, snapshot) {
                                  if (snapshot.connectionState == ConnectionState.waiting) {
                                    return const Center(child: CircularProgressIndicator());
                                  }

                                  final stats = snapshot.data ?? [
                                    {'label': 'Total Saved', 'value': '0', 'icon': Icons.bookmark_outline, 'color': Colors.green, 'trend': <FlSpot>[]},
                                    {'label': 'Total Listings', 'value': '0', 'icon': Icons.home_work_outlined, 'color': Colors.blue, 'trend': <FlSpot>[]},
                                    {'label': 'Total Views', 'value': '0', 'icon': Icons.visibility_outlined, 'color': Colors.purple, 'trend': <FlSpot>[]},
                                    {'label': 'Pending Requests', 'value': '0', 'icon': Icons.hourglass_empty, 'color': Colors.orange, 'trend': <FlSpot>[]},
                                  ];

                                  return GridView.builder(
                                    shrinkWrap: true,
                                    physics: const NeverScrollableScrollPhysics(),
                                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: crossAxisCount,
                                      crossAxisSpacing: 15,
                                      mainAxisSpacing: 15,
                                      childAspectRatio: isMobile ? 1.5 : 2.0,
                                    ),
                                    itemCount: 4,
                                    itemBuilder: (context, index) {
                                      return _buildStatCardWithSparkline(
                                        stats[index]['label'] as String,
                                        stats[index]['value'] as String,
                                        stats[index]['icon'] as IconData,
                                        stats[index]['color'] as Color,
                                        stats[index]['trend'] as List<FlSpot>,
                                      );
                                    },
                                  );
                                },
                              );
                            },
                          ),
                          const SizedBox(height: 30),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'My Listings',
                                style: GoogleFonts.inter(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              if (_selectedPropertyId != null)
                                TextButton(
                                  onPressed: () {
                                    setState(() {
                                      _selectedPropertyId = null;
                                    });
                                  },
                                  child: Text(
                                    'Clear Selection',
                                    style: GoogleFonts.inter(
                                      color: const Color(0xFF0052CC),
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 15),
                          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                            stream: _propertiesStream,
                            builder: (context, snapshot) {
                              if (snapshot.connectionState == ConnectionState.waiting) {
                                return const Center(child: CircularProgressIndicator());
                              }

                              if (snapshot.hasError) {
                                return Center(child: Text('Error: ${snapshot.error}'));
                              }

                              if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                                return Container(
                                  padding: const EdgeInsets.all(40),
                                  decoration: BoxDecoration(
                                    color: Colors.grey[100],
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Column(
                                    children: [
                                      Icon(
                                        Icons.home_work_outlined,
                                        size: 60,
                                        color: Colors.grey[400],
                                      ),
                                      const SizedBox(height: 16),
                                      Text(
                                        'No listings yet',
                                        style: GoogleFonts.inter(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.grey[600],
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        'Add your first property listing to get started.',
                                        style: GoogleFonts.poppins(
                                          fontSize: 14,
                                          color: Colors.grey[500],
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }

                              final properties = snapshot.data!.docs;

                              return SizedBox(
                                height: 140,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: properties.length,
                                  separatorBuilder: (context, index) =>
                                      const SizedBox(width: 15),
                                  itemBuilder: (context, index) {
                                    final doc = properties[index];
                                    final data = doc.data();
                                    final name = data['name'] as String? ?? 'Untitled';
                                    final location =
                                        data['location'] as String? ?? 'Unknown';
                                    final price = data['price'] as String? ?? '0';
                                    final mediaUrls =
                                        data['mediaUrls'] as List<dynamic>? ?? [];
                                    final imageUrl = mediaUrls.isNotEmpty
                                        ? mediaUrls.first.toString()
                                        : '';

                                    final isSelected = _selectedPropertyId == doc.id;

                                    return _buildMiniListingCard(
                                      name: name,
                                      location: location,
                                      price: price,
                                      imageUrl: imageUrl,
                                      isSelected: isSelected,
                                      onTap: () => _handlePropertySelect(doc.id),
                                      onEdit: () {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (context) =>
                                                LandlordPropertyForm(property: doc),
                                          ),
                                        );
                                      },
                                      onDelete: () {
                                        _deleteProperty(context, doc.id);
                                      },
                                    );
                                  },
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            ],
          );
        },
      ),
    );
  }

  Future<List<Map<String, dynamic>>> _getAllStats(String uid) async {
    final propertyId = _selectedPropertyId;

    final listingsFuture = _getTotalListings(uid, propertyId: propertyId);
    final viewsFuture = _getTotalViews(propertyId);
    final interestFuture = _getInterestMetrics(propertyId);

    final results = await Future.wait([
      listingsFuture,
      viewsFuture,
      interestFuture,
    ]);

    final listings = results[0] as int;
    final views = results[1] as int;
    final interestData = results[2] as Map<String, dynamic>;
    final saves = interestData['saves'] as int;
    // bookings not shown in UI

    return [
      {
        'label': 'Total Saved',
        'value': saves.toString(),
        'icon': Icons.bookmark_outline,
        'color': Colors.green,
        'trend': _generateTrendData('saves', propertyId),
      },
      {
        'label': 'Total Listings',
        'value': listings.toString(),
        'icon': Icons.home_work_outlined,
        'color': Colors.blue,
        'trend': _generateTrendData('listings', propertyId),
      },
      {
        'label': 'Total Views',
        'value': views.toString(),
        'icon': Icons.visibility_outlined,
        'color': Colors.purple,
        'trend': _generateTrendData('views', propertyId),
      },
      {
        'label': 'Tenant Reach',
        'value': (saves * 1.5).toInt().toString(), // Mocked aggregate
        'icon': Icons.people_outline,
        'color': Colors.orange,
        'trend': _generateTrendData('interest', propertyId),
      },
    ];
  }

  Widget _buildStatCardWithSparkline(
    String label,
    String value,
    IconData icon,
    Color color,
    List<FlSpot> trendData,
  ) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: color.withAlpha((0.1 * 255).toInt()),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(height: 5),
              Text(
                value,
                style: GoogleFonts.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                label,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: Colors.grey[700],
                ),
              ),
            ],
          ),
          // Sparkline
          SizedBox(
            height: 30,
            child: LineChart(
              LineChartData(
                gridData: const FlGridData(show: false),
                titlesData: const FlTitlesData(show: false),
                borderData: FlBorderData(show: false),
                lineTouchData: const LineTouchData(
                  enabled: false,
                  handleBuiltInTouches: false,
                ),
                minX: 0,
                maxX: trendData.isEmpty ? 3 : trendData.length - 1,
                minY: trendData.isEmpty
                    ? 0
                    : trendData.map((e) => e.y).reduce((a, b) => a < b ? a : b) - 2,
                maxY: trendData.isEmpty
                    ? 10
                    : trendData.map((e) => e.y).reduce((a, b) => a > b ? a : b) + 2,
                lineBarsData: [
                  LineChartBarData(
                    spots: trendData,
                    isCurved: false,
                    color: color,
                    barWidth: 2,
                    belowBarData: BarAreaData(show: false),
                    dotData: const FlDotData(show: false),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniListingCard({
    required String name,
    required String location,
    required String price,
    required String imageUrl,
    required bool isSelected,
    required VoidCallback onTap,
    required VoidCallback onEdit,
    required VoidCallback onDelete,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 300,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFFE3F2FD) : Colors.white,
            border: Border.all(
              color: isSelected ? const Color(0xFF0052CC) : Colors.grey[200]!,
              width: isSelected ? 2 : 1,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: imageUrl.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: imageUrl,
                        width: 80,
                        height: 80,
                        fit: BoxFit.cover,
                        placeholder: (context, url) => Container(color: Colors.grey[200]),
                        errorWidget: (context, url, error) => Container(color: Colors.grey[300]),
                      )
                    : Container(
                        width: 80,
                        height: 80,
                        color: Colors.grey[200],
                        child: const Icon(Icons.home, color: Colors.grey),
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
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      location,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: Colors.grey,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '₦$price/yr',
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF0052CC),
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit, size: 16, color: Color(0xFF0052CC)),
                        onPressed: onEdit,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete, size: 16, color: Colors.red),
                        onPressed: onDelete,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class LandlordDashboard extends StatefulWidget {
  const LandlordDashboard({super.key});

  @override
  State<LandlordDashboard> createState() => _LandlordDashboardState();
}

class _LandlordDashboardState extends State<LandlordDashboard> {
  int _currentIndex = 0;

  final List<Widget> _screens = const [
    LandlordHomeScreen(),
    LandlordProfileEditor(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _screens[_currentIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (index) {
          setState(() {
            _currentIndex = index;
          });
        },
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_outline),
            label: 'Profile',
          ),
        ],
        selectedItemColor: const Color(0xFF0052CC),
        unselectedItemColor: Colors.grey,
        type: BottomNavigationBarType.fixed,
      ),
    );
  }
}
