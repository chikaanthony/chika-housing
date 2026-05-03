import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'profile_view_page.dart';

class ChatPage extends StatefulWidget {
  final String chatId;
  final String otherUserId;
  final String otherUserName;
  final String otherUserPhoto;
  final String propertyTitle;
  final String propertyImage;

  const ChatPage({
    super.key,
    required this.chatId,
    required this.otherUserId,
    required this.otherUserName,
    this.otherUserPhoto = '',
    this.propertyTitle = '',
    this.propertyImage = '',
  });

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool _isUploading = false;

  Future<void> _uploadImage() async {
    final ImagePicker picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: ImageSource.gallery, imageQuality: 70);
    
    if (image == null) return;

    final currentUser = _auth.currentUser;
    if (currentUser == null) return;

    setState(() {
      _isUploading = true;
    });

    try {
      final timestamp = DateTime.now().millisecondsSinceEpoch.toString();
      final storageRef = FirebaseStorage.instance
          .ref()
          .child('chat_media')
          .child(widget.chatId)
          .child('${timestamp}_${image.name}');

      if (kIsWeb) {
        final bytes = await image.readAsBytes();
        await storageRef.putData(bytes);
      } else {
        await storageRef.putFile(File(image.path));
      }

      final downloadUrl = await storageRef.getDownloadURL();
      
      await _sendMessage(text: '📸 Image', type: 'image', imageUrl: downloadUrl);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to upload image: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUploading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<Map<String, String>> _resolveChatParticipantIds(User currentUser) async {
    final currentUserDoc = await _firestore.collection('users').doc(currentUser.uid).get();
    final otherUserDoc = await _firestore.collection('users').doc(widget.otherUserId).get();

    final currentRole = currentUserDoc.data()?['role'] as String? ?? '';
    final otherRole = otherUserDoc.data()?['role'] as String? ?? '';

    if (currentRole == 'landlord') {
      return {
        'landlordId': currentUser.uid,
        'tenantId': widget.otherUserId,
      };
    }

    if (otherRole == 'landlord') {
      return {
        'landlordId': widget.otherUserId,
        'tenantId': currentUser.uid,
      };
    }

    return {
      'landlordId': widget.otherUserId,
      'tenantId': currentUser.uid,
    };
  }

  Future<void> _sendMessage({String? text, String type = 'text', String? imageUrl}) async {
    final messageText = text ?? _messageController.text.trim();
    if (messageText.isEmpty && type == 'text') return;

    final currentUser = _auth.currentUser;
    if (currentUser == null) return;

    try {
      final chatDoc = _firestore.collection('chats').doc(widget.chatId);
      final chatSnapshot = await chatDoc.get();
      
      final data = <String, Object>{
        'participants': [currentUser.uid, widget.otherUserId],
        'lastMessage': messageText,
        'lastMessageTime': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };
      
      if (widget.propertyTitle.isNotEmpty) {
        data['propertyTitle'] = widget.propertyTitle;
      }
      if (widget.propertyImage.isNotEmpty) {
        data['propertyImage'] = widget.propertyImage;
      }

      final needsParticipantIds = !chatSnapshot.exists ||
          chatSnapshot.data()?['landlordId'] == null;
      if (needsParticipantIds) {
        final participantIds = await _resolveChatParticipantIds(currentUser);
        data.addAll(participantIds);
      }

      await chatDoc.set(data, SetOptions(merge: true));

      final messageData = <String, dynamic>{
        'senderId': currentUser.uid,
        'text': messageText,
        'type': type,
        'createdAt': FieldValue.serverTimestamp(),
      };
      
      if (imageUrl != null) {
        messageData['imageUrl'] = imageUrl;
      }

      await chatDoc.collection('messages').add(messageData);

      _messageController.clear();
      _scrollToBottom();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to send message: $e')),
        );
      }
    }
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = _auth.currentUser;

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundImage: widget.otherUserPhoto.isNotEmpty
                  ? NetworkImage(widget.otherUserPhoto)
                  : null,
              backgroundColor: Colors.grey[300],
              child: widget.otherUserPhoto.isEmpty
                  ? const Icon(Icons.person, size: 16)
                  : null,
            ),
            const SizedBox(width: 10),
            Text(
              widget.otherUserName,
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w600,
                color: Colors.black,
              ),
            ),
          ],
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.person_outline, color: Color(0xFF0052CC)),
            onPressed: () => _viewProfile(context),
            tooltip: 'View Profile',
          ),
        ],
      ),
      body: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
            children: [
              Expanded(
                child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: _firestore
                      .collection('chats')
                      .doc(widget.chatId)
                      .collection('messages')
                      .orderBy('createdAt', descending: true)
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    if (snapshot.hasError) {
                      return Center(child: Text('Error: ${snapshot.error}'));
                    }

                    final messages = snapshot.data?.docs ?? [];
                    
                    if (messages.isEmpty) {
                      return Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.chat_bubble_outline, size: 60, color: Colors.grey[300]),
                            const SizedBox(height: 16),
                            Text(
                              'Start a conversation',
                              style: GoogleFonts.inter(
                                fontSize: 16,
                                color: Colors.grey[600],
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    return ListView.builder(
                      controller: _scrollController,
                      reverse: true,
                      padding: const EdgeInsets.all(16),
                      itemCount: messages.length,
                      itemBuilder: (context, index) {
                        final messageDoc = messages[index];
                        final messageData = messageDoc.data();
                        final senderId = messageData['senderId'] as String? ?? '';
                        final text = messageData['text'] as String? ?? '';
                        final createdAt = messageData['createdAt'] as Timestamp?;

                        final isMe = senderId == currentUser?.uid;
                        final time = createdAt != null
                            ? '${createdAt.toDate().hour}:${createdAt.toDate().minute.toString().padLeft(2, '0')}'
                            : '';

                        return Align(
                          alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            decoration: BoxDecoration(
                              color: isMe ? const Color(0xFF0052CC) : Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withAlpha(10),
                                  blurRadius: 4,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  text,
                                  style: GoogleFonts.inter(
                                    color: isMe ? Colors.white : Colors.black87,
                                    fontSize: 15,
                                  ),
                                ),
                                if (time.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    time,
                                    style: GoogleFonts.inter(
                                      fontSize: 10,
                                      color: isMe ? Colors.white70 : Colors.grey[600],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
              // Message Input
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withAlpha(10),
                      blurRadius: 8,
                      offset: const Offset(0, -2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.image_outlined),
                      color: Colors.grey[600],
                      onPressed: _isUploading ? null : _uploadImage,
                    ),
                    Expanded(
                      child: TextField(
                        controller: _messageController,
                        decoration: InputDecoration(
                          hintText: 'Type a message...',
                          hintStyle: GoogleFonts.inter(color: Colors.grey[500]),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                          filled: true,
                          fillColor: Colors.grey[100],
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 12,
                          ),
                        ),
                        style: GoogleFonts.inter(),
                        onSubmitted: (_) => _sendMessage(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _isUploading
                        ? const Padding(
                            padding: EdgeInsets.all(12.0),
                            child: SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : CircleAvatar(
                            radius: 24,
                            backgroundColor: const Color(0xFF0052CC),
                            child: IconButton(
                              icon: const Icon(Icons.send, color: Colors.white, size: 20),
                              onPressed: () => _sendMessage(),
                            ),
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

  Future<void> _viewProfile(BuildContext context) async {
    try {
      final currentUser = _auth.currentUser;
      if (currentUser == null) return;

      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.otherUserId)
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

      // Check if there's a confirmed or pending booking between current user and this user
      final bookingQuery = await FirebaseFirestore.instance
          .collection('bookings')
          .where('tenantId', isEqualTo: currentUser.uid)
          .where('landlordId', isEqualTo: widget.otherUserId)
          .where('status', whereIn: ['confirmed', 'pending'])
          .limit(1)
          .get();

      final reverseQuery = await FirebaseFirestore.instance
          .collection('bookings')
          .where('tenantId', isEqualTo: widget.otherUserId)
          .where('landlordId', isEqualTo: currentUser.uid)
          .where('status', whereIn: ['confirmed', 'pending'])
          .limit(1)
          .get();

      final canContact = bookingQuery.docs.isNotEmpty || reverseQuery.docs.isNotEmpty;

      if (!context.mounted) return;

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ProfileViewPage(
            userId: widget.otherUserId,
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
