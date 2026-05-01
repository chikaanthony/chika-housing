import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';
import 'chat_page.dart';

class BookingRequestPendingPage extends StatefulWidget {
  final String bookingId;
  final String propertyId;
  final String propertyTitle;
  final String? propertyImage;
  final String landlordId;
  final String landlordName;
  final String? landlordPhoto;
  final String? landlordPhone;

  const BookingRequestPendingPage({
    super.key,
    required this.bookingId,
    required this.propertyId,
    required this.propertyTitle,
    this.propertyImage,
    required this.landlordId,
    required this.landlordName,
    this.landlordPhoto,
    this.landlordPhone,
  });

  @override
  State<BookingRequestPendingPage> createState() => _BookingRequestPendingPageState();
}

class _BookingRequestPendingPageState extends State<BookingRequestPendingPage> {
  late Stream<DocumentSnapshot<Map<String, dynamic>>> _bookingStream;
  bool _hasNavigated = false;

  @override
  void initState() {
    super.initState();
    _bookingStream = FirebaseFirestore.instance
        .collection('bookings')
        .doc(widget.bookingId)
        .snapshots();
    _createBookingDocument();
  }

  Future<void> _createBookingDocument() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      
      final userDoc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      final userData = userDoc.data() ?? {};
      final tenantName = userData['name'] ?? 'Anonymous';
      final tenantPhoto = userData['photoUrl'] ?? '';

      final docRef = FirebaseFirestore.instance.collection('bookings').doc(widget.bookingId);
      final docSnap = await docRef.get();
      if (!docSnap.exists) {
        await docRef.set({
          'tenantId': user.uid,
          'tenantName': tenantName,
          'tenantPhoto': tenantPhoto,
          'landlordId': widget.landlordId,
          'propertyId': widget.propertyId,
          'propertyTitle': widget.propertyTitle,
          'propertyImage': widget.propertyImage ?? '',
          'status': 'pending',
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error finalizing request: ')),
        );
      }
    }
  }

  Future<void> _cancelBooking() async {
    try {
      await FirebaseFirestore.instance
          .collection('bookings')
          .doc(widget.bookingId)
          .delete();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Booking request cancelled')),
        );
        // Return to dashboard/home after cancellation
        Navigator.popUntil(context, (route) => route.isFirst);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error cancelling: $e')),
        );
      }
    }
  }

  Future<void> _callLandlord() async {
    if (widget.landlordPhone == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Phone number not available')),
      );
      return;
    }
    final phone = widget.landlordPhone!.toString();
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
    if (widget.landlordPhone == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Phone number not available')),
      );
      return;
    }
    final phone = widget.landlordPhone!.toString();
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

  Future<void> _openChat() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please log in to message')),
      );
      return;
    }

    final chatId = user.uid.hashCode <= widget.landlordId.hashCode
        ? '${user.uid}_${widget.landlordId}'
        : '${widget.landlordId}_${user.uid}';

    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ChatPage(
          chatId: chatId,
          otherUserId: widget.landlordId,
          otherUserName: widget.landlordName,
          otherUserPhoto: widget.landlordPhoto ?? '',
          propertyTitle: widget.propertyTitle,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _bookingStream,
      builder: (context, snapshot) {
        if (!snapshot.hasData || !snapshot.data!.exists) {
          return _buildBackground(
            child: SafeArea(
              child: Column(
                children: [
                  _buildAppBar(),
                  const Spacer(),
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF0052CC))),
                        const SizedBox(height: 16),
                        Text(
                          'Finalizing your request...',
                          style: GoogleFonts.inter(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                ],
              ),
            ),
          );
        }

        final status = snapshot.data?['status'] as String?;

        if (status != null && status != 'pending' && !_hasNavigated) {
          _hasNavigated = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (context) => BookingResultPage(
                    status: status,
                    propertyTitle: widget.propertyTitle,
                    propertyImage: widget.propertyImage,
                  ),
                ),
              );
            }
          });
        }

        Widget content;
        if (snapshot.connectionState == ConnectionState.waiting) {
          content = _buildPendingContent();
        } else if (snapshot.hasError) {
          content = _buildErrorContent(snapshot.error.toString());
        } else {
          content = _buildPendingContent();
        }

        return _buildBackground(child: content);
      },
    );
  }

  Widget _buildBackground({required Widget child}) {
    if (widget.propertyImage != null && widget.propertyImage!.isNotEmpty) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: Image.network(
              widget.propertyImage!,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => Container(color: Colors.grey[200]),
            ),
          ),
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(color: Colors.transparent),
            ),
          ),
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withAlpha((0.4 * 255).toInt()),
                    Colors.black.withAlpha((0.75 * 255).toInt()),
                  ],
                ),
              ),
            ),
          ),
          child,
        ],
      );
    }
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFF5F7FB),
            Color(0xFFE2E8F0),
          ],
        ),
      ),
      child: child,
    );
  }

  Widget _buildErrorContent(String error) {
    return SafeArea(
      child: Column(
        children: [
          _buildAppBar(),
          const Spacer(),
          Center(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 24),
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(28),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withAlpha((0.1 * 255).toInt()),
                    blurRadius: 24,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.error_outline, size: 60, color: Colors.red[300]),
                  const SizedBox(height: 20),
                  Text(
                    'Error',
                    style: GoogleFonts.inter(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    error,
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      color: Colors.grey[600],
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),
        ],
      ),
    );
  }

  Widget _buildPendingContent() {
    return SafeArea(
      child: Column(
        children: [
          _buildAppBar(),
          const Spacer(),
          Center(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 24),
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(28),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withAlpha((0.1 * 255).toInt()),
                    blurRadius: 24,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 100,
                    height: 100,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF0052CC).withAlpha(20),
                      border: Border.all(
                        color: const Color(0xFF0052CC),
                        width: 3,
                      ),
                    ),
                    child: const Center(
                      child: SizedBox(
                        width: 50,
                        height: 50,
                        child: CircularProgressIndicator(
                          strokeWidth: 4,
                          valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF0052CC)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Booking Request Sent',
                    style: GoogleFonts.inter(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: Colors.black87,
                      letterSpacing: -0.3,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'The landlord has been notified. You will receive a notification once they respond.',
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w400,
                      color: Colors.grey[600],
                      height: 1.5,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5F7FB),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.grey[200]!),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.propertyImage != null && widget.propertyImage!.isNotEmpty)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.network(
                              widget.propertyImage!,
                              width: 50,
                              height: 50,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) => Container(
                                width: 50,
                                height: 50,
                                decoration: BoxDecoration(
                                  color: Colors.grey[300],
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(Icons.home, color: Colors.grey),
                              ),
                            ),
                          )
                        else
                          Container(
                            width: 50,
                            height: 50,
                            decoration: BoxDecoration(
                              color: Colors.grey[300],
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.home, color: Colors.grey),
                          ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                widget.propertyTitle,
                                style: GoogleFonts.inter(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.black87,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Status: Pending',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: Colors.orange,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                   const SizedBox(height: 28),
                   Wrap(
                     spacing: 16,
                     runSpacing: 12,
                     alignment: WrapAlignment.center,
                     children: [
                       _QuickActionButton(
                         icon: Icons.message_outlined,
                         label: 'Chat',
                         onTap: _openChat,
                       ),
                       _QuickActionButton(
                         icon: Icons.phone,
                         label: 'Call',
                         onTap: _callLandlord,
                       ),
                       _QuickActionButton(
                         icon: Icons.chat_bubble_outline,
                         label: 'WhatsApp',
                         onTap: _openWhatsApp,
                       ),
                     ],
                   ),
                  const SizedBox(height: 24),
                  TextButton(
                    onPressed: () async {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (context) => AlertDialog(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          title: Text(
                            'Cancel Request?',
                            style: GoogleFonts.inter(fontWeight: FontWeight.w600),
                          ),
                          content: Text(
                            'This will withdraw your booking request. You can submit a new request later.',
                            style: GoogleFonts.inter(color: Colors.grey[600]),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context, false),
                              child: const Text('No, keep it'),
                            ),
                            ElevatedButton(
                              onPressed: () => Navigator.pop(context, true),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.red,
                                foregroundColor: Colors.white,
                              ),
                              child: const Text('Yes, cancel'),
                            ),
                          ],
                        ),
                      );
                      if (confirmed == true) {
                        _cancelBooking();
                      }
                    },
                    child: Text(
                      'Cancel Request',
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: Colors.red[400],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),
        ],
      ),
    );
  }

  Widget _buildAppBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Material(
            color: Colors.white.withAlpha(200),
            shape: const CircleBorder(),
            elevation: 4,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => Navigator.pop(context),
              child: const Padding(
                padding: EdgeInsets.all(10),
                child: Icon(Icons.arrow_back, color: Colors.black87, size: 22),
              ),
            ),
          ),
          Text(
            'Booking Request',
            style: GoogleFonts.inter(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 42),
        ],
      ),
    );
  }
}

class BookingResultPage extends StatelessWidget {
  final String status;
  final String propertyTitle;
  final String? propertyImage;

  const BookingResultPage({
    super.key,
    required this.status,
    required this.propertyTitle,
    this.propertyImage,
  });

  @override
  Widget build(BuildContext context) {
    final bool isAccepted = status == 'accepted';
    final String title = isAccepted ? 'Booking Confirmed!' : 'Booking Declined';
    final String message = isAccepted
        ? 'Your booking has been approved. You can now contact the landlord.'
        : 'Unfortunately, the landlord has declined your booking request.';

     return Scaffold(
       backgroundColor: const Color(0xFFF5F7FB),
       body: Stack(
         children: [
           if (propertyImage != null && propertyImage!.isNotEmpty) ...[
             Positioned.fill(
               child: Image.network(
                 propertyImage!,
                 fit: BoxFit.cover,
                 errorBuilder: (context, error, stackTrace) => Container(color: Colors.grey[200]),
               ),
             ),
             Positioned.fill(
               child: Container(
                 decoration: BoxDecoration(
                   gradient: LinearGradient(
                     begin: Alignment.topCenter,
                     end: Alignment.bottomCenter,
                     colors: [
                       Colors.black.withAlpha((0.3 * 255).toInt()),
                       Colors.black.withAlpha((0.7 * 255).toInt()),
                     ],
                   ),
                 ),
               ),
             ),
           ],
           SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Material(
                        color: Colors.white.withAlpha(200),
                        shape: const CircleBorder(),
                        elevation: 4,
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => Navigator.popUntil(context, (route) => route.isFirst),
                          child: const Padding(
                            padding: EdgeInsets.all(10),
                            child: Icon(Icons.arrow_back, color: Colors.black87, size: 22),
                          ),
                        ),
                      ),
                      Text(
                        isAccepted ? 'Confirmed' : 'Declined',
                        style: GoogleFonts.inter(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 42),
                    ],
                  ),
                ),
                const Spacer(),
                Center(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 24),
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(28),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withAlpha((0.1 * 255).toInt()),
                          blurRadius: 24,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 100,
                          height: 100,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isAccepted ? Colors.green.withAlpha(20) : Colors.red.withAlpha(20),
                            border: Border.all(
                              color: isAccepted ? Colors.green : Colors.red,
                              width: 3,
                            ),
                          ),
                          child: Icon(
                            isAccepted ? Icons.check : Icons.close,
                            size: 50,
                            color: isAccepted ? Colors.green : Colors.red,
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          title,
                          style: GoogleFonts.inter(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: Colors.black87,
                            letterSpacing: -0.3,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          message,
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            fontWeight: FontWeight.w400,
                            color: Colors.grey[600],
                            height: 1.5,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          propertyTitle,
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: Colors.grey[500],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 24),
                        if (isAccepted)
                          ElevatedButton(
                            onPressed: () {
                              Navigator.pop(context);
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0052CC),
                              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            ),
                            child: const Text(
                              'Back to Properties',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                            ),
                          )
                        else
                          ElevatedButton(
                            onPressed: () {
                              Navigator.pop(context);
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.grey[600],
                              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            ),
                            child: const Text(
                              'Back to Search',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const Spacer(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF0052CC),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 6,
      shadowColor: const Color(0xFF0052CC).withAlpha(80),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white, size: 20),
              const SizedBox(width: 8),
              Text(
                label,
                style: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
