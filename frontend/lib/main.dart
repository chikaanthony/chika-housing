import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_core/firebase_core.dart';
import 'login_view.dart';
import 'tenant_dashboard.dart'; // Add this import for route

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Firebase.initializeApp(
      options: const FirebaseOptions(
        apiKey: 'AIzaSyAnCNNayGDjuHbGWwleV__5InYN089zEu4',
        authDomain: 'celebrityhousing-be150.firebaseapp.com',
        projectId: 'celebrityhousing-be150',
        storageBucket: 'celebrityhousing-be150.firebasestorage.app',
        messagingSenderId: '936995936507',
        appId: '1:936995936507:web:363e4d3d412ef2b441785e',
      ),
    );
    debugPrint('✓ Firebase initialized successfully');
  } catch (e) {
    debugPrint('✗ Firebase initialization error: $e');
    rethrow;
  }

  runApp(const CelebrityHousingApp());
}

class CelebrityHousingApp extends StatelessWidget {
  const CelebrityHousingApp({super.key});

  @override
  Widget build(BuildContext context) {
     return MaterialApp(
       title: 'Celebrity Housing',
       debugShowCheckedModeBanner: false,
       theme: ThemeData(
         // Using that professional Navy Blue you'd see in a bank app
         colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0052CC)),
         textTheme: GoogleFonts.interTextTheme(),
         useMaterial3: true,
       ),
       home: const LoginView(),
       routes: {
         '/dashboard': (context) {
           final args = ModalRoute.of(context)!.settings.arguments as String?;
           return TenantDashboard(initialSearchQuery: args);
         },
       },
     );
  }
}