// ignore_for_file: use_build_context_synchronously
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'marketplace_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'dart:io';

// 🎨 الألوان الموحدة لهوية بنجز بناءً على الشعار الجديد
class BngezTheme {
  static const Color primaryNavy = Color(0xFF0F172A); // كحلي غامق
  static const Color accentOrange = Color(0xFFFF6600); // برتقالي حيوي
  static const Color backgroundLight = Color(
    0xFFFFFFFF,
  ); // خلفية بيضاء صافية للاندماج مع اللوجو
}

class ClientAuthScreen extends StatefulWidget {
  const ClientAuthScreen({super.key});

  @override
  State<ClientAuthScreen> createState() => _LoginPageState();
}

class _LoginPageState extends State<ClientAuthScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _isLoading = false; // 🟢 متغير تتبع حالة التحميل

  void _showErrorToast(String message) {
    Fluttertoast.showToast(
      msg: message,
      toastLength: Toast.LENGTH_LONG,
      gravity: ToastGravity.BOTTOM,
      backgroundColor: Colors.redAccent,
      textColor: Colors.white,
    );
  }

  Future<LatLng?> _getCurrentLocation() async {
    bool serviceEnabled;
    LocationPermission permission;

    try {
      serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return null;
      }

      permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          return null;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        return null;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      return LatLng(position.latitude, position.longitude);
    } catch (e) {
      return null;
    }
  }

  Future<bool> _checkInternetConnection() async {
    final connectivityResult = await Connectivity().checkConnectivity();
    if (connectivityResult.contains(ConnectivityResult.none)) {
      _showErrorToast('🌐 لا يوجد اتصال بالإنترنت.');
      return false;
    }
    return true;
  }

  Future<String> getDeviceId() async {
    // 🌐 حل المشكلة الأساسية: التحقق من الويب أولاً لمنع انهيار البرنامج بسبب dart:io
    if (kIsWeb) {
      return "web_browser_device";
    }

    final deviceInfo = DeviceInfoPlugin();

    if (Platform.isAndroid) {
      final androidInfo = await deviceInfo.androidInfo;
      return androidInfo.id;
    } else if (Platform.isIOS) {
      final iosInfo = await deviceInfo.iosInfo;
      return iosInfo.identifierForVendor ?? "unknown_ios";
    } else {
      return "unknown_device";
    }
  }

  Future<void> _signInWithGoogle() async {
    if (_isLoading) return; // منع الضغط المكرر
    if (!await _checkInternetConnection()) return;

    setState(() {
      _isLoading = true; // 🟢 بدء التحميل
    });

    try {
      UserCredential userCredential;

      if (kIsWeb) {
        userCredential = await FirebaseAuth.instance.signInWithPopup(
          GoogleAuthProvider(),
        );
      } else {
        final googleUser = await GoogleSignIn().signIn();
        if (googleUser == null) {
          // إلغاء المستخدم لتسجيل الدخول
          return;
        }

        final googleAuth = await googleUser.authentication;
        final credential = GoogleAuthProvider.credential(
          accessToken: googleAuth.accessToken,
          idToken: googleAuth.idToken,
        );

        userCredential = await FirebaseAuth.instance.signInWithCredential(
          credential,
        );
      }

      final user = userCredential.user;
      if (user == null) return;

      final deviceId = await getDeviceId();

      final blacklistCheck = await FirebaseFirestore.instance
          .collection('blacklist')
          .doc(deviceId)
          .get();

      final systemUserDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();

      if (blacklistCheck.exists ||
          (systemUserDoc.exists &&
              systemUserDoc.data()?['isBlocked'] == true)) {
        await FirebaseAuth.instance.signOut();
        _showErrorToast(
          "عذراً، هذا الجهاز (أو الحساب) محظور نهائياً من استخدام بنجز 🚫",
        );
        return;
      }

      final clientDoc = FirebaseFirestore.instance
          .collection('clients')
          .doc(user.uid);
      final clientSnapshot = await clientDoc.get();
      String clientName = user.displayName ?? 'مستخدم جديد';

      if (!clientSnapshot.exists) {
        await clientDoc.set({
          'email': user.email,
          'name': clientName,
          'points': 0,
          'createdAt': FieldValue.serverTimestamp(),
        });
      } else {
        clientName = clientSnapshot.data()?['name'] ?? clientName;
      }

      await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
        "email": user.email,
        "name": clientName,
        "deviceId": deviceId,
        "lastLogin": FieldValue.serverTimestamp(),
        "isBlocked": false,
      }, SetOptions(merge: true));

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('userType', 'client');
      await prefs.setString('customer_id', user.uid);
      await prefs.setBool('isLoggedIn', true);

      await prefs.setString('chat_user_id', user.uid);
      await prefs.setString('chat_user_name', clientName);
      
      final location = await _getCurrentLocation();
      _navigateToHome(location);
    } catch (e) {
      debugPrint("Login Error: $e");
      // إذا قام المستخدم بإغلاق نافذة تسجيل الدخول المنبثقة على الويب، لا تظهر رسالة خطأ مزعجة
      if (e.toString().contains('popup-closed-by-user') || e.toString().contains('cancelled')) {
        return;
      }
      _showErrorToast('فشل تسجيل الدخول، تأكد من إعدادات المتصفح');
    } finally {
      // 🟢 إيقاف التحميل سواء عند النجاح أو الفشل أو الإلغاء
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _navigateToHome(LatLng? location) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => MarketplacePage(userLocation: location),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final logoSize = screenWidth * 0.50;

    return Scaffold(
      backgroundColor: BngezTheme.backgroundLight,
      appBar: AppBar(
        title: const Text(
          'تسجيل الدخول',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: BngezTheme.primaryNavy,
          ),
        ),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: BngezTheme.primaryNavy),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 10),
                Image.asset(
                  'assets/logo.png',
                  width: logoSize,
                  height: logoSize,
                  fit: BoxFit.contain,
                ),
                const SizedBox(height: 24),
                const Text(
                  'بنجز .. طلباتك في الانجاز',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: BngezTheme.accentOrange,
                  ),
                ),
                const SizedBox(height: 50),
                SizedBox(
                  width: double.infinity,
                  height: 58,
                  child: OutlinedButton(
                    onPressed: _isLoading ? null : _signInWithGoogle,
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white,
                      elevation: 2,
                      shadowColor: Colors.black12,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      side: const BorderSide(
                        color: BngezTheme.accentOrange,
                        width: 1.5,
                      ),
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                BngezTheme.accentOrange,
                              ),
                            ),
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Image.asset('assets/google_logo.png', height: 26),
                              const SizedBox(width: 10),
                              const Text(
                                'اضغط هنا للدخول',
                                style: TextStyle(
                                  fontSize: 16,
                                  color: BngezTheme.primaryNavy,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ),
          ),
        ),
      ),
    );
  }
}