import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shimmer/shimmer.dart';
import 'property_details_page.dart';

class SearchPage extends StatefulWidget {
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? initialQuery;

  const SearchPage({
    super.key,
    this.controller,
    this.focusNode,
    this.initialQuery,
  });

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

  @override
  void initState() {
    super.initState();
    if (widget.initialQuery != null && widget.initialQuery!.isNotEmpty) {
      _controller.text = widget.initialQuery!;
    }
    _controller.addListener(_onQueryChanged);
    _loadSearchHistory();
    _loadAllProperties();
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

  Future<void> _loadAllProperties() async {
    setState(() => _isLoadingProperties = true);
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('properties')
          .orderBy('createdAt', descending: true)
          .limit(30)
          .get();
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
    _controller.notifyListeners();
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
            // Search Bar
            Padding(
              padding: const EdgeInsets.all(16),
              child: Container(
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
                  controller: _controller,
                  focusNode: _focusNode,
                  decoration: InputDecoration(
                    hintText: 'Search houses in Uyo...',
                    hintStyle: GoogleFonts.poppins(color: Colors.grey[400]),
                    prefixIcon: const Icon(Icons.search, color: Colors.grey),
                           suffixIcon: _controller.text.isNotEmpty
                         ? IconButton(
                             icon: const Icon(Icons.clear, color: Colors.grey),
                             onPressed: () {
                               _controller.clear();
                               _loadAllProperties();
                             },
                           )
                         : null,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onSubmitted: _onSearchSubmitted,
                ),
              ),
            ),
            const Divider(height: 1, color: Colors.grey),
            Expanded(
              child: CustomScrollView(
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
                    SliverToBoxAdapter(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(40),
                          child: CircularProgressIndicator(
                            valueColor: AlwaysStoppedAnimation<Color>(const Color(0xFF0052CC)),
                          ),
                        ),
                      ),
                    )
                  else if (_filteredProperties.isEmpty)
                    SliverToBoxAdapter(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(40),
                          child: Column(
                            children: [
                              Icon(Icons.search_off, size: 60, color: Colors.grey[300]),
                              const SizedBox(height: 16),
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
                      sliver: SliverGrid(
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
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
                            );
                          },
                          childCount: _filteredProperties.length,
                         ),
                      ),
                     ),
                   const SliverToBoxAdapter(child: SizedBox(height: 80)),
                ],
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

  const _DiscoveryCard({
    required this.imageUrl,
    required this.propertyId,
    required this.title,
    required this.location,
    required this.price,
  });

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
                    ? Image.network(
                        imageUrl,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        loadingBuilder: (context, child, loadingProgress) {
                          if (loadingProgress == null) return child;
                          return Shimmer.fromColors(
                            baseColor: Colors.grey[200]!,
                            highlightColor: Colors.grey[100]!,
                            child: Container(color: Colors.grey[200]),
                          );
                        },
                        errorBuilder: (context, error, stackTrace) => Container(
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
                  Row(
                    children: [
                      const Icon(Icons.location_on_outlined, size: 12, color: Colors.grey),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          location,
                          style: GoogleFonts.inter(fontSize: 12, color: Colors.grey[600]),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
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
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
