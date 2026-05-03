import 'package:flutter/material.dart'; // Refreshed to resolve library summary issue
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:shimmer/shimmer.dart';
import 'profile_view_page.dart';
import 'chat_page.dart';
import 'property_details_page.dart';

Widget _buildErrorState(BuildContext context, Object error) {
  return Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline, size: 60, color: Colors.red[300]),
          const SizedBox(height: 16),
          const Text(
            'Firebase Error',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          SelectableText(
            error.toString(),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.red, fontSize: 12),
          ),
        ],
      ),
    ),
  );
}

Widget _buildSkeletonList() {
  return ListView.separated(
    padding: const EdgeInsets.all(20),
    itemCount: 4,
    separatorBuilder: (context, index) => const SizedBox(height: 14),
    itemBuilder: (context, index) {
      return Shimmer.fromColors(
        baseColor: Colors.grey[300]!,
        highlightColor: Colors.grey[100]!,
        child: Container(
          height: 120,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      );
    },
  );
}

class BookingsSavedPage extends StatelessWidget {
  const BookingsSavedPage({super.key});

  static const _primaryColor = Color(0xFF0052CC);

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            'Activity',
            style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
          ),
          backgroundColor: Colors.white,
          elevation: 0,
          bottom: const TabBar(
            labelColor: _primaryColor,
            unselectedLabelColor: Colors.grey,
            indicatorColor: _primaryColor,
            tabs: [
              Tab(text: 'Saved'),
              Tab(text: 'My Bookings'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            SavedTab(),
            BookingsTab(),
          ],
        ),
      ),
    );
  }
}

class SavedTab extends StatefulWidget {
  const SavedTab({super.key});

  @override
  State<SavedTab> createState() => _SavedTabState();
}

class _SavedTabState extends State<SavedTab> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  @override
  Widget build(BuildContext context) {
    final user = _auth.currentUser;
    if (user == null) {
      return const Center(
        child: Text('Please log in to view saved properties'),
      );
    }

      return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _firestore
            .collection('users')
            .doc(user.uid)
            .collection('savedProperties')
            .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _buildErrorState(context, snapshot.error ?? 'Unknown error');
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return _buildSkeletonList();
        }

        final savedDocs = snapshot.data?.docs ?? [];
        if (savedDocs.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'No Saved Properties Yet',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Save homes you like to see them here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: BookingsSavedPage._primaryColor,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                    ),
                    onPressed: () {
                      // Navigate to explore homes - assuming tenant dashboard
                      Navigator.of(context).pushReplacementNamed('/tenant-dashboard');
                    },
                    child: const Text('Explore Homes'),
                  ),
                ],
              ),
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(20),
          itemCount: savedDocs.length,
          separatorBuilder: (context, index) => const SizedBox(height: 14),
          itemBuilder: (context, index) {
            final doc = savedDocs[index];
            final propertyId = doc.id; // Assuming doc ID is the property ID

            return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              future: _firestore.collection('properties').doc(propertyId).get(),
              builder: (context, propertySnapshot) {
                if (propertySnapshot.connectionState == ConnectionState.waiting) {
                  return const SizedBox(
                    height: 100,
                    child: Center(child: CircularProgressIndicator()),
                  );
                }

                if (propertySnapshot.hasError || !propertySnapshot.hasData || !propertySnapshot.data!.exists) {
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.grey[200]!),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.error, color: Colors.red),
                        SizedBox(width: 14),
                        Text('Property not found'),
                      ],
                    ),
                  );
                }

                final propertyData = propertySnapshot.data!.data() as Map<String, dynamic>;
                final title = propertyData['name'] ?? propertyData['title'] ?? 'Unknown Property';
                final location = propertyData['location'] ?? 'Unknown Location';
                final price = propertyData['price'] ?? '0';
                final mediaUrls = List<String>.from(propertyData['mediaUrls'] ?? []);
                final description = propertyData['description'] as String?;
                final amenities = List<String>.from(propertyData['amenities'] ?? []);

                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => PropertyDetailsPage(
                            title: title,
                            price: price.toString(),
                            location: location,
                            mediaUrls: mediaUrls,
                            description: description,
                            amenities: amenities,
                            propertyId: propertyId,
                          ),
                        ),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.grey[200]!),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withAlpha(5),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 68,
                            height: 68,
                            decoration: BoxDecoration(
                              color: Colors.grey[200],
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: mediaUrls.isNotEmpty
                                ? ClipRRect(
                                    borderRadius: BorderRadius.circular(14),
                                    child: Image.network(
                                      mediaUrls[0],
                                      fit: BoxFit.cover,
                                      cacheWidth: 300,
                                      errorBuilder: (context, error, stackTrace) => const Icon(
                                        Icons.home,
                                        color: Colors.grey,
                                        size: 28,
                                      ),
                                    ),
                                  )
                                : const Icon(Icons.home, color: Colors.grey, size: 28),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  location,
                                  style: const TextStyle(color: Colors.grey, fontSize: 13),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '₦${NumberFormat('#,###').format(int.tryParse(price.toString().replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)}/yr',
                                  style: const TextStyle(
                                    color: BookingsSavedPage._primaryColor,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () async {
                              try {
                                await _firestore
                                    .collection('users')
                                    .doc(user.uid)
                                    .collection('savedProperties')
                                    .doc(propertyId)
                                    .delete();
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Property removed from saved')),
                                  );
                                }
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Error removing property')),
                                  );
                                }
                              }
                            },
                            icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}

class BookingsTab extends StatelessWidget {
  const BookingsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final FirebaseAuth auth = FirebaseAuth.instance;
    final FirebaseFirestore firestore = FirebaseFirestore.instance;

    final user = auth.currentUser;
    if (user == null) {
      return const Center(
        child: Text('Please log in to view bookings'),
      );
    }

      return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: firestore
            .collection('bookings')
            .where('tenantId', isEqualTo: user.uid)
            .orderBy('createdAt', descending: true)
            .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _buildErrorState(context, snapshot.error ?? 'Unknown error');
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return _buildSkeletonList();
        }

        final bookings = snapshot.data?.docs ?? [];
        if (bookings.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'No Bookings Yet',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Book a property to see your requests here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: BookingsSavedPage._primaryColor,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                    ),
                    onPressed: () {
                      Navigator.of(context).pop();
                    },
                    child: const Text('Explore Homes'),
                  ),
                ],
              ),
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(20),
          itemCount: bookings.length,
          separatorBuilder: (context, index) => const SizedBox(height: 14),
          itemBuilder: (context, index) {
            final bookingDoc = bookings[index];
            final bookingData = bookingDoc.data();
            
            final propertyId = bookingData['propertyId'] as String? ?? '';
            final status = bookingData['status'] as String? ?? 'pending';
            final createdAt = bookingData['createdAt'] as Timestamp?;
            final landlordId = bookingData['landlordId'] as String? ?? '';

            return FutureBuilder<DocumentSnapshot>(
              future: firestore.collection('properties').doc(propertyId).get(),
              builder: (context, propertySnapshot) {
                if (propertySnapshot.connectionState == ConnectionState.waiting) {
                  return const SizedBox(
                    height: 100,
                    child: Center(child: CircularProgressIndicator()),
                  );
                }

                String title = 'Unknown Property';
                String imageUrl = '';
                String location = 'Unknown Location';
                String price = '0';
                List<String> mediaUrls = [];
                String? description;
                List<String> amenities = [];
                
                if (propertySnapshot.hasData && propertySnapshot.data!.exists) {
                  final propertyData = propertySnapshot.data!.data() as Map<String, dynamic>;
                  title = propertyData['title'] ?? propertyData['name'] ?? 'Unknown Property';
                  location = propertyData['location'] ?? 'Unknown Location';
                  price = propertyData['price']?.toString() ?? '0';
                  mediaUrls = List<String>.from(propertyData['mediaUrls'] ?? []);
                  if (mediaUrls.isNotEmpty) {
                    imageUrl = mediaUrls.first.toString();
                  }
                  description = propertyData['description'] as String?;
                  amenities = List<String>.from(propertyData['amenities'] ?? []);
                }

                final date = createdAt != null
                    ? '${createdAt.toDate().month}/${createdAt.toDate().day}'
                    : 'N/A';

                return BookingCard(
                  title: title,
                  status: status,
                  date: date,
                  imageUrl: imageUrl,
                  landlordId: landlordId,
                  bookingId: bookingDoc.id,
                  propertyId: propertyId,
                  price: price,
                  location: location,
                  mediaUrls: mediaUrls,
                  description: description,
                  amenities: amenities,
                );
              },
            );
          },
        );
      },
    );
  }
}

class BookingCard extends StatelessWidget {
  final String title;
  final String status;
  final String date;
  final String imageUrl;
  final String landlordId;
  final String bookingId;
  final String propertyId;
  final String price;
  final String location;
  final List<String> mediaUrls;
  final String? description;
  final List<String> amenities;

  const BookingCard({
    super.key,
    required this.title,
    required this.status,
    required this.date,
    required this.imageUrl,
    required this.landlordId,
    required this.bookingId,
    required this.propertyId,
    required this.price,
    required this.location,
    required this.mediaUrls,
    this.description,
    required this.amenities,
  });

  @override
  Widget build(BuildContext context) {
    final Color statusColor;
    final Color statusBackground;
    
    switch (status.toLowerCase()) {
      case 'confirmed':
        statusColor = Colors.green[700]!;
        statusBackground = Colors.green[50]!;
        break;
      case 'pending':
        statusColor = Colors.orange[800]!;
        statusBackground = Colors.orange[50]!;
        break;
      case 'cancelled':
        statusColor = Colors.red[700]!;
        statusBackground = Colors.red[50]!;
        break;
      default:
        statusColor = Colors.grey[700]!;
        statusBackground = Colors.grey[50]!;
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => PropertyDetailsPage(
                title: title,
                price: price,
                location: location,
                mediaUrls: mediaUrls,
                description: description,
                amenities: amenities,
                propertyId: propertyId,
              ),
            ),
          );
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey[200]!),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Property Image
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: Colors.grey[200],
                  borderRadius: BorderRadius.circular(14),
                ),
                child: imageUrl.isNotEmpty
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.network(
                          imageUrl,
                          fit: BoxFit.cover,
                          cacheWidth: 300,
                          errorBuilder: (context, error, stackTrace) => const Icon(
                            Icons.home,
                            color: Colors.grey,
                            size: 28,
                          ),
                        ),
                      )
                    : const Icon(Icons.home, color: Colors.grey, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: statusBackground,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            status[0].toUpperCase() + status.substring(1),
                            style: TextStyle(
                              color: statusColor,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Requested: $date',
                          style: const TextStyle(color: Colors.grey, fontSize: 12),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Action Buttons
                    Row(
                      children: [
                        // Message Landlord button
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => _openChat(context, landlordId, title, imageUrl),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: BookingsSavedPage._primaryColor,
                              foregroundColor: Colors.white, // High contrast text/icon
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              elevation: 0,
                            ),
                            icon: const Icon(Icons.message, size: 16, color: Colors.white),
                            label: const Text(
                              'Message',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // View Profile button
                        if (landlordId.isNotEmpty)
                          TextButton.icon(
                            onPressed: () => _viewProfile(context, landlordId, status),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                              minimumSize: const Size(0, 36),
                            ),
                            icon: const Icon(Icons.person_outline, size: 16),
                            label: const Text(
                              'View Profile',
                              style: TextStyle(fontSize: 12),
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
    );
  }

  Future<void> _openChat(BuildContext context, String landlordId, String propertyTitle, String propertyImage) async {
    final FirebaseAuth auth = FirebaseAuth.instance;
    final user = auth.currentUser;

    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please log in to message')),
      );
      return;
    }

    // Fetch landlord profile to get name
    try {
      final landlordDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(landlordId)
          .get();

      if (!landlordDoc.exists) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Landlord not found')),
        );
        return;
      }

      final landlordData = landlordDoc.data() as Map<String, dynamic>;
      final landlordName = landlordData['name'] ?? 'Landlord';
      final landlordPhoto = landlordData['photoUrl'] ?? '';

      final chatId = _generateChatId(user.uid, landlordId);
      
      if (!context.mounted) return;
      
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ChatPage(
            chatId: chatId,
            otherUserId: landlordId,
            otherUserName: landlordName,
            otherUserPhoto: landlordPhoto,
            propertyTitle: propertyTitle,
            propertyImage: propertyImage,
          ),
        ),
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error opening chat: $e')),
        );
      }
    }
  }

  Future<void> _viewProfile(BuildContext context, String userId, String bookingStatus) async {
    try {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .get();

      if (!userDoc.exists) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('User not found')),
          );
        }
        return;
      }

      final userData = userDoc.data() as Map<String, dynamic>;
      final name = userData['name'] ?? 'Unknown';
      final photoUrl = userData['photoUrl'] ?? '';
      final role = userData['role'] ?? 'tenant';
      final isVerified = userData['isVerified'] == true;

      final canContact = bookingStatus == 'confirmed' || bookingStatus == 'pending';

      if (!context.mounted) return;

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ProfileViewPage(
            userId: userId,
            userName: name,
            userPhoto: photoUrl,
            userRole: role,
            isVerified: isVerified,
            canContact: canContact,
          ),
        ),
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading profile: $e')),
        );
      }
    }
  }

  String _generateChatId(String uid1, String uid2) {
    return uid1.hashCode <= uid2.hashCode ? '${uid1}_$uid2' : '${uid2}_$uid1';
  }
}
