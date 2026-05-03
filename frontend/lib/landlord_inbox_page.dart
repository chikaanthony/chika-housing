import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_fonts/google_fonts.dart';
import 'chat_page.dart';

class LandlordInboxPage extends StatefulWidget {
  const LandlordInboxPage({super.key});

  @override
  State<LandlordInboxPage> createState() => _LandlordInboxPageState();
}

class _LandlordInboxPageState extends State<LandlordInboxPage> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Stream<QuerySnapshot<Map<String, dynamic>>>? _chatStream;
  User? _currentUser;
  StreamSubscription<User?>? _authSubscription;

  @override
  void initState() {
    super.initState();
    _currentUser = _auth.currentUser;
    if (_currentUser != null) {
      _initializeChatStream(_currentUser!);
    }

    _authSubscription = _auth.authStateChanges().listen((user) {
      if (user == null) {
        debugPrint('DEBUG: authStateChanges -> user is null');
        setState(() {
          _currentUser = null;
          _chatStream = null;
        });
        return;
      }

      if (_currentUser == null || _currentUser!.uid != user.uid) {
        debugPrint('DEBUG: authStateChanges -> Current User ID: ${user.uid}');
        setState(() {
          _currentUser = user;
          _initializeChatStream(user);
        });
      }
    });
  }

  void _initializeChatStream(User user) {
    debugPrint('DEBUG: Initializing chat stream for landlordId=${user.uid}');
    _chatStream = _firestore
        .collection('chats')
        .where('landlordId', isEqualTo: user.uid)
        .orderBy('lastMessageTime', descending: true)
        .snapshots();
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = _currentUser;
    if (currentUser == null) {
      debugPrint('DEBUG: LandlordInboxPage build -> currentUser is null');
      return const Scaffold(
        body: Center(child: Text('Not logged in')),
      );
    }

    if (_chatStream == null) {
      debugPrint('DEBUG: LandlordInboxPage build -> chatStream is null for user ${currentUser.uid}');
      _initializeChatStream(currentUser);
    }

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(
          'Messages',
          style: GoogleFonts.inter(
            color: Colors.black,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
       body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
         stream: _chatStream,
         builder: (context, snapshot) {
           if (snapshot.connectionState == ConnectionState.waiting) {
             debugPrint('DEBUG: chat stream waiting for user ${currentUser.uid}');
             return Center(
               child: Column(
                 mainAxisSize: MainAxisSize.min,
                 children: [
                   const CircularProgressIndicator(),
                   const SizedBox(height: 16),
                   Text(
                     'Connecting to chat stream...',
                     style: GoogleFonts.inter(
                       color: Colors.grey,
                       fontSize: 14,
                     ),
                   ),
                 ],
               ),
             );
           }

          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.error_outline, size: 60, color: Colors.red[300]),
                    const SizedBox(height: 16),
                    Text(
                      'Firebase Error',
                      style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 12),
                    SelectableText(
                      snapshot.error.toString(),
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(color: Colors.red, fontSize: 12),
                    ),
                  ],
                ),
              ),
            );
          }

           if (!snapshot.hasData) {
             debugPrint('DEBUG: chat stream has no data for user ${currentUser.uid}');
             return Center(
               child: Column(
                 mainAxisSize: MainAxisSize.min,
                 children: [
                   const CircularProgressIndicator(),
                   const SizedBox(height: 16),
                   Text(
                     'Waiting for messages...',
                     style: GoogleFonts.inter(
                       color: Colors.grey,
                       fontSize: 14,
                     ),
                   ),
                 ],
               ),
             );
           }

           final chats = snapshot.data?.docs ?? [];
           if (snapshot.hasData && chats.isEmpty) {
             debugPrint('DEBUG: No chats found in database for current user ${currentUser.uid}');
             return Center(
               child: Padding(
                 padding: const EdgeInsets.symmetric(horizontal: 24),
                 child: Column(
                   mainAxisSize: MainAxisSize.min,
                   children: [
                     Icon(Icons.chat_bubble_outline, size: 60, color: Colors.grey[300]),
                     const SizedBox(height: 16),
                     Text(
                       'No chats found in database',
                       style: GoogleFonts.inter(
                         fontSize: 18,
                         fontWeight: FontWeight.w600,
                       ),
                     ),
                     const SizedBox(height: 12),
                     Text(
                       'The stream is connected, but no chats match your landlordId.',
                       textAlign: TextAlign.center,
                       style: GoogleFonts.inter(color: Colors.grey),
                     ),
                     const SizedBox(height: 12),
                     Text(
                       'Current user UID: ${currentUser.uid}',
                       textAlign: TextAlign.center,
                       style: GoogleFonts.inter(
                         color: Colors.grey,
                         fontSize: 12,
                       ),
                     ),
                   ],
                 ),
               ),
             );
           }

          return Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 800),
              child: ListView.separated(
                padding: const EdgeInsets.all(20),
                itemCount: chats.length,
                separatorBuilder: (context, index) => const SizedBox(height: 14),
                itemBuilder: (context, index) {
                  final chatDoc = chats[index];
                  final chatData = chatDoc.data();

                  final participants = List<String>.from(chatData['participants'] ?? []);
                  final otherUserId = participants.firstWhere(
                    (uid) => uid != currentUser.uid,
                    orElse: () => '',
                  );

                  if (otherUserId.isEmpty) {
                    return const SizedBox.shrink();
                  }

                  final lastMessage = chatData['lastMessage'] as String? ?? 'No messages yet';
                  final lastMessageTime = chatData['lastMessageTime'] as Timestamp?;

                  return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                    future: _firestore.collection('users').doc(otherUserId).get(),
                    builder: (context, userSnapshot) {
                      if (userSnapshot.connectionState == ConnectionState.waiting) {
                        return const SizedBox(
                          height: 80,
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }

                      if (userSnapshot.hasError) {
                        return const SizedBox.shrink();
                      }

                      if (!userSnapshot.hasData || !userSnapshot.data!.exists) {
                        return const SizedBox.shrink();
                      }

                      final userData = userSnapshot.data!.data() ?? <String, dynamic>{};
                      String otherUserName = userData['name'] ?? 'Unknown User';
                      String otherUserPhoto = userData['photoUrl'] ?? '';

                      final time = lastMessageTime != null
                          ? _formatTime(lastMessageTime.toDate())
                          : '';

                      return _buildChatListItem(
                        context,
                        name: otherUserName,
                        lastMessage: lastMessage,
                        time: time,
                        photoUrl: otherUserPhoto,
                        chatId: chatDoc.id,
                        otherUserId: otherUserId,
                      );
                    },
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }

  String _formatTime(DateTime dateTime) {
    final now = DateTime.now();
    final difference = now.difference(dateTime);

    if (difference.inDays > 0) {
      return '${difference.inDays}d ago';
    } else if (difference.inHours > 0) {
      return '${difference.inHours}h ago';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes}m ago';
    } else {
      return 'Just now';
    }
  }

  Widget _buildChatListItem(
    BuildContext context, {
    required String name,
    required String lastMessage,
    required String time,
    required String photoUrl,
    required String chatId,
    required String otherUserId,
  }) {
    return InkWell(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => ChatPage(
              chatId: chatId,
              otherUserId: otherUserId,
              otherUserName: name,
              otherUserPhoto: photoUrl,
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
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundImage: photoUrl.isNotEmpty
                  ? NetworkImage(photoUrl)
                  : null,
              backgroundColor: Colors.grey[300],
              child: photoUrl.isEmpty
                  ? const Icon(Icons.person, size: 24, color: Colors.grey)
                  : null,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    lastMessage,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      color: Colors.grey[600],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (time.isNotEmpty)
              Text(
                time,
                style: GoogleFonts.inter(
                  fontSize: 11,
                  color: Colors.grey[500],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
