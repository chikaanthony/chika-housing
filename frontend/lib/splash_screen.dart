import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'tenant_dashboard.dart';
import 'landlord_dashboard.dart';

class ChikaSplashScreen extends StatefulWidget {
  const ChikaSplashScreen({super.key});

  @override
  State<ChikaSplashScreen> createState() => _ChikaSplashScreenState();
}

class _ChikaSplashScreenState extends State<ChikaSplashScreen> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeIn),
    );

    _scaleAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.elasticOut),
    );

    _controller.forward();

    _handleNavigation();
  }

  Future<void> _handleNavigation() async {
    // Wait for the animation to play a bit
    await Future.delayed(const Duration(seconds: 3));

    final user = FirebaseAuth.instance.currentUser;

    if (user != null) {
      debugPrint('Persistent User Found: ${user.email}');
      
      // Check local cache for role first (for instant offline redirect)
      final prefs = await SharedPreferences.getInstance();
      final cachedRole = prefs.getString('user_role');
      
      if (!mounted) return;

      if (cachedRole == 'landlord') {
        debugPrint('Redirecting to Landlord Dashboard (Cached Role)');
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (context) => const LandlordDashboard()),
        );
      } else {
        debugPrint('Redirecting to Tenant Dashboard (Cached Role/Default)');
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (context) => const TenantDashboard()),
        );
      }
    } else {
      debugPrint('No user logged in. Opening in Guest Mode.');
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (context) => const TenantDashboard()),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FadeTransition(
              opacity: _fadeAnimation,
              child: ScaleTransition(
                scale: _scaleAnimation,
                child: Image.asset(
                  'assets/logo.png',
                  width: 180,
                  height: 180,
                ),
              ),
            ),
            const SizedBox(height: 30),
            FadeTransition(
              opacity: _fadeAnimation,
              child: Column(
                children: [
                  Text(
                    'CHIKA',
                    style: GoogleFonts.poppins(
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 4,
                      color: const Color(0xFF0052CC),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 40),
                    child: Text(
                      'Skip the trek, find your home.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        color: Colors.grey[600],
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 60),
            const CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF0052CC)),
              strokeWidth: 2,
            ),
          ],
        ),
      ),
    );
  }
}
