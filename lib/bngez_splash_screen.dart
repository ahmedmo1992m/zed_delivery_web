// ignore_for_file: use_build_context_synchronously
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:in_app_update/in_app_update.dart';
import 'pages/client_auth_screen.dart';
import 'pages/marketplace_page.dart';
import 'order_page.dart';
import 'manager_home_page.dart'; // 1️⃣ استيراد صفحة المدير

class AppTheme {
  static const Color primaryNavy = Color(0xFF0F172A);
  static const Color accentOrange = Color(0xFFFF6600);
}

class BngezSplashScreen extends StatefulWidget {
  const BngezSplashScreen({super.key});

  @override
  State<BngezSplashScreen> createState() => _BngezSplashScreenState();
}

class _BngezSplashScreenState extends State<BngezSplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();

    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeIn),
    );

    _scaleAnimation = Tween<double>(begin: 0.6, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.elasticOut),
    );

    _animationController.forward();
    _startNextScreenTimer();
  }

  Future<void> _checkForUpdate() async {
    try {
      await InAppUpdate.performImmediateUpdate();
    } catch (e) {
      debugPrint('Update check error (normal in debug mode): $e');
    }
  }

  void _startNextScreenTimer() {
    Timer(const Duration(seconds: 3), () async {
      if (!mounted) return;

      await _checkForUpdate();

      if (!mounted) return;

      Widget nextPage = const ClientAuthScreen();

      try {
        final prefs = await SharedPreferences.getInstance();
        final String? userType = prefs.getString('userType');

        // 2️⃣ لو المستخدم مدير (Manager)
        if (userType == 'manager') {
          final managerId = prefs.getString('managerId') ?? '';
          final managerName = prefs.getString('managerName') ?? 'المدير';

          if (managerId.isNotEmpty) {
            nextPage = ManagerHomePage(
              managerId: managerId,
              managerName: managerName,
            );
          }
        }
        // 3️⃣ لو المستخدم صاحب محل (Store)
        else if (userType == 'store') {
          final storedStoreId = prefs.getString('storeId') ?? '';

          if (storedStoreId.isNotEmpty) {
            final storeName = prefs.getString('storeName') ?? 'المحل';
            final address = prefs.getString('address') ?? '';
            final phone = prefs.getString('phone') ?? '';
            final storeRegion = prefs.getString('storeRegion') ?? '';
            final logoUrl =
                prefs.getString('logoUrl') ??
                'https://ik.imagekit.io/daprl5lfp/stores_logos/default_logo.png';
            final lat = prefs.getDouble('lat') ?? 0.0;
            final lng = prefs.getDouble('lng') ?? 0.0;
            final averageRating = prefs.getDouble('averageRating') ?? 0.0;
            final createdAt = prefs.getString('createdAt') ?? '';
            final isOpen = prefs.getBool('isOpen') ?? false;
            final totalRating = prefs.getInt('totalRating') ?? 0;

            nextPage = OrderPage(
              storeId: storedStoreId,
              storeName: storeName,
              address: address,
              phone: phone,
              storeRegion: storeRegion,
              lat: lat,
              lng: lng,
              averageRating: averageRating,
              createdAt: createdAt,
              isOpen: isOpen,
              logoUrl: logoUrl,
              totalRating: totalRating.toDouble(),
              isGuest: false,
            );
          }
        }
        // 4️⃣ لو المستخدم زبون عادي (Client)
        else if (userType == 'client') {
          final user = FirebaseAuth.instance.currentUser;
          nextPage = (user != null)
              ? const MarketplacePage()
              : const ClientAuthScreen();
        }
      } catch (e) {
        debugPrint('Error in Splash Login Check: $e');
      }

      if (!mounted) return;

      Navigator.of(context).pushReplacement(
        PageRouteBuilder(
          pageBuilder: (context, animation, secondaryAnimation) => nextPage,
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(opacity: animation, child: child);
          },
          transitionDuration: const Duration(milliseconds: 600),
        ),
      );
    });
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppTheme.primaryNavy, Color(0xFF1E293B), Colors.white],
            stops: [0.0, 0.4, 1.0],
          ),
        ),
        child: Center(
          child: AnimatedBuilder(
            animation: _animationController,
            builder: (context, child) {
              return Opacity(
                opacity: _fadeAnimation.value,
                child: Transform.scale(
                  scale: _scaleAnimation.value,
                  child: Image.asset(
                    'assets/icon.png',
                    width: 180,
                    height: 180,
                    fit: BoxFit.contain,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
