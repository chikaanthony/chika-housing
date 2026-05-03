import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'profile_view_page.dart';

class LandlordActivityPage extends StatelessWidget {
  const LandlordActivityPage({super.key});

  @override
  Widget build(BuildContext context) {
    final FirebaseAuth auth = FirebaseAuth.instance;
    final FirebaseFirestore firestore = FirebaseFirestore.instance;

    final currentUser = auth.currentUser;
    if (currentUser == null) {
      return const Scaffold(
        body: Center(child: Text('Not logged in')),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      appBar: AppBar(
        title: const Text(
          'Booking Requests',
          style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: firestore
            .collection('bookings')
            .where('landlordId', isEqualTo: currentUser.uid)
            .orderBy('createdAt', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          final bookings = snapshot.data?.docs ?? [];
          if (bookings.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.inbox, size: 60, color: Colors.grey[300]),
                    const SizedBox(height: 16),
                    const Text(
                      'No Booking Requests',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'When tenants book your properties, requests will appear here.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey),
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
              final tenantId = bookingData['tenantId'] as String? ?? '';
              final tenantName = bookingData['tenantName'] as String? ?? 'Unknown Tenant';
              final tenantPhoto = bookingData['tenantPhoto'] as String? ?? '';
              final status = bookingData['status'] as String? ?? 'pending';
              final createdAt = bookingData['createdAt'] as Timestamp?;

              return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                future: firestore.collection('properties').doc(propertyId).get(),
                builder: (context, propertySnapshot) {
                  String propertyTitle = 'Unknown Property';
                  String propertyImage = '';

                  if (propertySnapshot.hasData && propertySnapshot.data!.exists) {
                    final propertyData = propertySnapshot.data!.data() as Map<String, dynamic>;
                    propertyTitle = propertyData['name'] ?? propertyData['title'] ?? 'Unknown Property';
                    final mediaUrls = propertyData['mediaUrls'] as List<dynamic>? ?? [];
                    if (mediaUrls.isNotEmpty) {
                      propertyImage = mediaUrls.first.toString();
                    }
                  }

                  final date = createdAt != null
                      ? '${createdAt.toDate().day}/${createdAt.toDate().month}/${createdAt.toDate().year}'
                      : 'N/A';

                  return _buildBookingRequestCard(
                    context,
                    propertyTitle: propertyTitle,
                    propertyImage: propertyImage,
                    tenantName: tenantName,
                    tenantPhoto: tenantPhoto,
                    tenantId: tenantId,
                    status: status,
                    date: date,
                    bookingId: bookingDoc.id,
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildBookingRequestCard(
    BuildContext context, {
    required String propertyTitle,
    required String propertyImage,
    required String tenantName,
    required String tenantPhoto,
    required String tenantId,
    required String status,
    required String date,
    required String bookingId,
  }) {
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

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Column(
        children: [
          // Property Info
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: Colors.grey[200],
                  borderRadius: BorderRadius.circular(12),
                ),
                child: propertyImage.isNotEmpty
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(
                          propertyImage,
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
                      propertyTitle,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                      maxLines: 2,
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
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Tenant Info
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundImage: tenantPhoto.isNotEmpty
                    ? NetworkImage(tenantPhoto)
                    : null,
                backgroundColor: Colors.grey[300],
                child: tenantPhoto.isEmpty
                    ? const Icon(Icons.person, size: 20, color: Colors.grey)
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tenantName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      'Tenant',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ),
              // View Client Profile button
              TextButton.icon(
                onPressed: () => _viewTenantProfile(context, tenantId, status),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  backgroundColor: const Color(0xFFF5FAFF),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: Color(0xFF0052CC)),
                  ),
                ),
                icon: const Icon(Icons.person_outline, size: 16, color: Color(0xFF0052CC)),
                label: const Text(
                  'View Profile',
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFF0052CC),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          // Action Buttons for Pending Bookings
          if (status == 'pending') ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _updateBookingStatus(context, bookingId, 'confirmed'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.check, size: 16),
                    label: const Text('Confirm', style: TextStyle(fontSize: 13)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _updateBookingStatus(context, bookingId, 'cancelled'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.close, size: 16),
                    label: const Text('Decline', style: TextStyle(fontSize: 13)),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _updateBookingStatus(BuildContext context, String bookingId, String newStatus) async {
    try {
      await FirebaseFirestore.instance
          .collection('bookings')
          .doc(bookingId)
          .update({
        'status': newStatus,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Booking $newStatus successfully'),
            backgroundColor: newStatus == 'confirmed' ? Colors.green : Colors.red,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update: $e')),
        );
      }
    }
  }

  Future<void> _viewTenantProfile(BuildContext context, String tenantId, String bookingStatus) async {
    try {
      final tenantDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(tenantId)
          .get();

      if (!tenantDoc.exists) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Tenant not found')),
          );
        }
        return;
      }

      final tenantData = tenantDoc.data() as Map<String, dynamic>;
      final name = tenantData['name'] ?? 'Unknown';
      final photoUrl = tenantData['photoUrl'] ?? '';
      final role = tenantData['role'] ?? 'tenant';
      final isVerified = tenantData['isVerified'] == true;

      final canContact = bookingStatus == 'confirmed' || bookingStatus == 'pending';

      if (!context.mounted) return;

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ProfileViewPage(
            userId: tenantId,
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
}
