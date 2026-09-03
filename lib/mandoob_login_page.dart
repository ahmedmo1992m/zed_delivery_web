// mandoob_login_page.dart
// ignore_for_file: use_build_context_synchronously

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'mandoob_home_page.dart';
import 'super_admin_dashboard_page.dart';
import 'manager_home_page.dart';
import 'marketer_home_page.dart';
import 'create_store_order_page.dart';

// --- الثوابت اللونية ---
const Color kPrimaryDark = Color(0xFF1B233A);
const Color kAccentOrange = Color(0xFFFF7A00);

class MandoobLoginPage extends StatefulWidget {
  const MandoobLoginPage({super.key});

  @override
  MandoobLoginPageState createState() => MandoobLoginPageState();
}

class MandoobLoginPageState extends State<MandoobLoginPage> {
  bool _isLoading = false;

  final GoogleSignIn _googleSignIn = GoogleSignIn();
  final FirebaseAuth _auth = FirebaseAuth.instance;

  Future<void> _updateAgentStatusInFirestore(
    String agentId,
    bool isOnline, {
    String? fcmToken,
  }) async {
    try {
      Map<String, dynamic> updateData = {
        'isOnline': isOnline,
        'latitude': null,
        'longitude': null,
        'lastLocationUpdateAt': FieldValue.serverTimestamp(),
      };

      if (fcmToken != null && isOnline) {
        updateData['fcmToken'] = fcmToken;
      }

      await FirebaseFirestore.instance
          .collection('agents')
          .doc(agentId)
          .set(updateData, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Error updating agent status in Firestore: $e');
    }
  }

  Future<bool> _checkInternetConnection() async {
    if (kIsWeb) return true;
    try {
      final result = await InternetAddress.lookup('google.com');
      return result.isNotEmpty && result[0].rawAddress.isNotEmpty;
    } on SocketException catch (_) {
      return false;
    }
  }

  // 🚀 تسجيل الدخول التلقائي والكامل بواسطة حساب جوجل وتأكيد Firebase Auth
  Future<void> _signInWithGoogleAndVerify() async {
    bool isConnected = await _checkInternetConnection();
    if (!isConnected) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ لا يوجد اتصال بالإنترنت، يرجى التأكد من الشبكة'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      // 1️⃣ إظهار قائمة إيميلات جوجل على الهاتف
      await _googleSignIn.signOut();
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();

      if (googleUser == null) {
        // إلغاء الاختيار من قِبل المستخدم
        setState(() => _isLoading = false);
        return;
      }

      // 2️⃣ التوثيق الآمن في Firebase Auth باستخدام اعتمادات Google Credential
      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;
      final AuthCredential credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      final UserCredential userCredential = await _auth.signInWithCredential(
        credential,
      );

      String inputGmail = userCredential.user?.email ?? googleUser.email.trim();

      // 3️⃣ البحث المتوازي والسريع في كولكشنز المنظومة
      final results = await Future.wait([
        FirebaseFirestore.instance
            .collection('agents')
            .where('gmail', isEqualTo: inputGmail)
            .limit(1)
            .get(),
        FirebaseFirestore.instance
            .collection('managers')
            .where('gmail', isEqualTo: inputGmail)
            .limit(1)
            .get(),
        FirebaseFirestore.instance
            .collection('marketers')
            .where('gmail', isEqualTo: inputGmail)
            .limit(1)
            .get(),
        FirebaseFirestore.instance
            .collection('pnges_stores')
            .where('gmail', isEqualTo: inputGmail)
            .limit(1)
            .get(),
        FirebaseFirestore.instance
            .collection('super_admins')
            .where('gmail', isEqualTo: inputGmail)
            .limit(1)
            .get(),
      ]);

      DocumentSnapshot? matchedDoc;
      String? userRole;

      if (results[0].docs.isNotEmpty) {
        matchedDoc = results[0].docs.first;
        userRole = 'agent';
      } else if (results[1].docs.isNotEmpty) {
        matchedDoc = results[1].docs.first;
        userRole = 'manager';
      } else if (results[2].docs.isNotEmpty) {
        matchedDoc = results[2].docs.first;
        userRole = 'marketer';
      } else if (results[3].docs.isNotEmpty) {
        matchedDoc = results[3].docs.first;
        userRole = 'store';
      } else if (results[4].docs.isNotEmpty) {
        matchedDoc = results[4].docs.first;
        userRole = 'super_admin';
      }

      // 🛑 تراجع وتسجيل خروج فوراً إذا كان الإيميل غير مسجل بالسيستم
      if (matchedDoc == null || userRole == null) {
        await _auth.signOut();
        await _googleSignIn.signOut();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '❌ البريد ($inputGmail) غير مسجل في أي حساب بالمنظومة!',
            ),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      final userData = matchedDoc.data() as Map<String, dynamic>;
      final prefs = await SharedPreferences.getInstance();

      // 4️⃣ مطابقة شروط الدور والتوجيه للشاشة المخصصة
      if (userRole == 'agent') {
        bool isActive = userData['isActive'] ?? true;
        if (!isActive) {
          await _auth.signOut();
          await _googleSignIn.signOut();
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تم إيقاف حسابك. الرجاء التواصل مع الإدارة.'),
              backgroundColor: Colors.red,
            ),
          );
          return;
        }

        double currentDues = 0.0;
        if (userData['currentDues'] != null) {
          dynamic duesValue = userData['currentDues'];
          currentDues = duesValue is num
              ? duesValue.toDouble()
              : (double.tryParse(duesValue.toString()) ?? 0.0);
        }

        double duesLimit = (userData['duesLimit'] is num)
            ? userData['duesLimit'].toDouble()
            : 500.0;

        if (currentDues >= duesLimit) {
          await _auth.signOut();
          await _googleSignIn.signOut();
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'لقد وصلت للحد الأقصى للمستحقات ($duesLimit جنيه). يرجى السداد لمواصلة العمل.',
              ),
              backgroundColor: Colors.red,
            ),
          );
          return;
        }

        String agentId = matchedDoc.id;
        String agentName = userData['agentName'] ?? 'غير معروف';
        String agentPhone = userData['agentPhone'] ?? agentId;
        double commissionRate = (userData['commissionRate'] is num)
            ? userData['commissionRate'].toDouble()
            : 0.10;
        int completedOrdersCount = (userData['completedOrdersCount'] is int)
            ? userData['completedOrdersCount']
            : 0;
        String? paymentPhoneNumber = userData['paymentPhoneNumber']?.toString();
        double totalEarnings = (userData['totalEarnings'] is num)
            ? userData['totalEarnings'].toDouble()
            : 0.0;
        bool hasActiveOrder = userData['hasActiveOrder'] ?? false;

        if (!userData.containsKey('maxOrders')) {
          await matchedDoc.reference.update({'maxOrders': 4});
        }

        String? fcmToken = await FirebaseMessaging.instance.getToken();
        await _updateAgentStatusInFirestore(agentId, true, fcmToken: fcmToken);

        String currentCycleId = userData['currentCycleId']?.toString() ?? '0';
        if (!userData.containsKey('currentCycleId')) {
          await matchedDoc.reference.update({'currentCycleId': '0'});
        }

        await prefs.setString('currentCycleId', currentCycleId);
        await prefs.setString('userType', 'agent');
        await prefs.setString('agentId', agentId);
        await prefs.setString('agentName', agentName);
        await prefs.setString('agentPhone', agentPhone);
        await prefs.setDouble('commissionRate', commissionRate);
        await prefs.setInt('completedOrdersCount', completedOrdersCount);
        await prefs.setDouble('currentDues', currentDues);
        await prefs.setDouble('duesLimit', duesLimit);
        await prefs.setBool('isActive', isActive);
        if (paymentPhoneNumber != null) {
          await prefs.setString('paymentPhoneNumber', paymentPhoneNumber);
        }
        await prefs.setDouble('totalEarnings', totalEarnings);

        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => MandoobHomePage(
              agentName: agentName,
              agentPhone: agentPhone,
              onOrderDelivered: () {},
              onLogout: () {},
              hasActiveOrder: hasActiveOrder,
            ),
          ),
        );
      } else if (userRole == 'manager') {
        String managerId = matchedDoc.id;
        String managerName = userData['managerName'] ?? 'مدير';
        String managerPhone = userData['phone'] ?? managerId;

        await prefs.setString('userType', 'manager');
        await prefs.setString('managerId', managerId);
        await prefs.setString('managerName', managerName);
        await prefs.setString('managerPhone', managerPhone);

        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) =>
                ManagerHomePage(managerName: managerName, managerId: managerId),
          ),
        );
      } else if (userRole == 'marketer') {
        String marketerId = matchedDoc.id;
        String marketerName = userData['name'] ?? 'مسوق';
        String marketerPhone = userData['phone'] ?? marketerId;

        await prefs.setString('userType', 'marketer');
        await prefs.setString('marketerId', marketerId);
        await prefs.setString('marketerName', marketerName);

        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => MarketerHomePage(
              marketerId: marketerId,
              marketerName: marketerName,
              marketerPhone: marketerPhone,
            ),
          ),
        );
      } else if (userRole == 'store') {
        String storeId = matchedDoc.id;
        String storeName = userData['storeName'] ?? 'محل غير معروف';
        String storeAddress = userData['address'] ?? '';
        String managerId = userData['manager_id'] ?? '';

        await prefs.setString('userType', 'store');
        await prefs.setString('storeId', storeId);
        await prefs.setString('storeName', storeName);
        await prefs.setString('managerId', managerId);
        await prefs.setString('username', storeId);

        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => CreateStoreOrderPage(
              storePhone: storeId,
              storeName: storeName,
              initialStoreAddress: storeAddress,
              managerId: managerId,
            ),
          ),
        );
      } else if (userRole == 'super_admin') {
        String adminId = matchedDoc.id;
        String adminName = userData['adminName'] ?? 'سوبر أدمن';

        await prefs.setString('userType', 'super_admin');
        await prefs.setString('adminName', adminName);
        await prefs.setString('adminId', adminId);

        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => SuperAdminDashboardPage(adminName: adminName),
          ),
        );
      }
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('❌ فشل التوثيق عبر جوجل: ${e.message}'),
          backgroundColor: Colors.red,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('❌ حدث خطأ: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text(
          'تسجيل الدخول',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: kPrimaryDark,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Image.asset(
                'assets/appicon.jpg',
                height: 140,
                width: 140,
                fit: BoxFit.contain,
              ),
              const SizedBox(height: 35),
              const Text(
                'مرحباً بك في ادارة بنجز ',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: kPrimaryDark,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'اختر حساب جوجل المسجل لدى الإدارة للدخول مباشرة',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: Colors.grey),
              ),
              const SizedBox(height: 40),
              _isLoading
                  ? const CircularProgressIndicator(color: kAccentOrange)
                  : ElevatedButton.icon(
                      onPressed: _signInWithGoogleAndVerify,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: kPrimaryDark,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 54),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 4,
                      ),
                      icon: const Icon(
                        Icons.account_circle,
                        color: kAccentOrange,
                        size: 28,
                      ),
                      label: const Text(
                        'تسجيل الدخول بواسطة جوجل',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
            ],
          ),
        ),
      ),
    );
  }
}
