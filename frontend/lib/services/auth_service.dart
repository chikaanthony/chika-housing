import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AuthService {
  final FirebaseAuth _firebaseAuth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Sign up with email, password, name, and role
  Future<User?> signUp({
    required String email,
    required String password,
    required String name,
    required String role,
  }) async {
    try {
      debugPrint('Starting sign up process for: $email');

      final UserCredential userCredential =
          await _firebaseAuth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      final User? user = userCredential.user;
      debugPrint('User created: ${user?.uid}');

      if (user != null) {
        debugPrint('Saving user data to Firestore...');
        await _firestore.collection('users').doc(user.uid).set({
          'uid': user.uid,
          'email': email.trim(),
          'name': name.trim(),
          'role': role,
          'createdAt': FieldValue.serverTimestamp(),
        });
        debugPrint('User data saved to Firestore');

        // Cache role locally
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('user_role', role);
      }

      return user;
    } on FirebaseAuthException catch (e) {
      debugPrint('Firebase Auth Error: ${e.code} - ${e.message}');
      throw _handleAuthException(e);
    } on FirebaseException catch (e) {
      debugPrint('Firebase Error: ${e.code} - ${e.message}');
      throw 'Firebase error: ${e.message}';
    } catch (e) {
      debugPrint('Unexpected error: $e');
      throw 'An unexpected error occurred: $e';
    }
  }

  // Sign in with email and password
  Future<User?> signIn({
    required String email,
    required String password,
  }) async {
    try {
      debugPrint('Starting sign in process for: $email');

      final UserCredential userCredential =
          await _firebaseAuth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      debugPrint('User signed in: ${userCredential.user?.uid}');

      if (userCredential.user != null) {
        // Fetch and cache role
        final role = await getUserRole(userCredential.user!.uid);
        if (role != null) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('user_role', role);
        }
      }
      return userCredential.user;
    } on FirebaseAuthException catch (e) {
      debugPrint('Firebase Auth Error: ${e.code} - ${e.message}');
      throw _handleAuthException(e);
    } on FirebaseException catch (e) {
      debugPrint('Firebase Error: ${e.code} - ${e.message}');
      throw 'Firebase error: ${e.message}';
    } catch (e) {
      debugPrint('Unexpected error: $e');
      throw 'An unexpected error occurred: $e';
    }
  }

  // Sign out
  Future<void> signOut() async {
    try {
      final currentUser = _firebaseAuth.currentUser;
      debugPrint(
        'Signing out ${currentUser?.email ?? "current user"} on ${kIsWeb ? "web" : "non-web"}...',
      );
      await _firebaseAuth.signOut();
      debugPrint('User signed out successfully');

      // Clear cached role
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('user_role');
    } on FirebaseAuthException catch (e) {
      debugPrint('Firebase Auth sign out error: ${e.code} - ${e.message}');
      throw e.message ?? 'Failed to sign out. Please try again.';
    } catch (e) {
      debugPrint('Sign out error: $e');
      throw 'Failed to sign out: $e';
    }
  }

  // Get current user
  User? getCurrentUser() {
    final user = _firebaseAuth.currentUser;
    debugPrint('Current user: ${user?.email ?? "Not logged in"}');
    return user;
  }

  // Get user role from Firestore
  Future<String?> getUserRole(String uid) async {
    try {
      debugPrint('Fetching user role for: $uid');
      final doc = await _firestore.collection('users').doc(uid).get();
      if (doc.exists) {
        final role = doc.data()?['role'] as String?;
        debugPrint('User role: $role');
        return role;
      } else {
        debugPrint('User document not found');
        return null;
      }
    } catch (e) {
      debugPrint('Error fetching user role: $e');
      throw 'Failed to fetch user role: $e';
    }
  }

  // Get current user stream
  Stream<User?> get authStateChanges => _firebaseAuth.authStateChanges();

  // Helper method to handle Firebase Auth exceptions
  String _handleAuthException(FirebaseAuthException e) {
    switch (e.code) {
      case 'weak-password':
        return 'Password is too weak. Please use at least 8 characters.';
      case 'email-already-in-use':
        return 'Email is already in use. Please sign in or use a different email.';
      case 'invalid-email':
        return 'Email address is invalid. Please check and try again.';
      case 'user-not-found':
        return 'No user found with this email. Please sign up first.';
      case 'wrong-password':
        return 'Incorrect password. Please try again.';
      case 'operation-not-allowed':
        return 'Email/password accounts are not enabled in Firebase Console.';
      case 'auth/configuration-not-found':
        return 'Firebase is not properly configured. Check Firebase Console settings.';
      case 'auth-domain-config-required':
        return 'Firebase auth domain not configured. Check main.dart credentials.';
      default:
        return 'Authentication error: ${e.code} - ${e.message}';
    }
  }
}
