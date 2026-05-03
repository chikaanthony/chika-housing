import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_core/firebase_core.dart';
import 'splash_screen.dart';
import 'tenant_dashboard.dart';
import 'services/offline_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await OfflineService.init();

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

  runApp(const ChikaApp());
}

class ChikaApp extends StatelessWidget {
  const ChikaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CHIKA',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0052CC)),
        textTheme: GoogleFonts.interTextTheme(),
        useMaterial3: true,
      ),
      home: const ChikaSplashScreen(),
      routes: {
        '/dashboard': (context) {
          final args = ModalRoute.of(context)?.settings.arguments as String?;
          return TenantDashboard(initialSearchQuery: args);
        },
      },
    );
  }
}