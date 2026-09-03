// ignore_for_file: use_build_context_synchronously

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'order_page.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:url_launcher/url_launcher.dart'; // 🟢 مكتبة فتح الواتساب

// ================== صفحة الدخول ==================
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  LoginPageState createState() => LoginPageState();
}

class LoginPageState extends State<LoginPage> {
  final phoneController = TextEditingController();
  final passwordController = TextEditingController();
  bool _isProcessing = false;

  @override
  void dispose() {
    phoneController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  // 🟢 دالة فتح الواتساب مباشرة لرقم الإدارة من الفايربيس
  Future<void> _requestNewAccountViaWhatsApp() async {
    setState(() => _isProcessing = true);
    try {
      // 1. جلب المستند app_config من مجموعة settings
      final docSnapshot = await FirebaseFirestore.instance
          .collection('settings')
          .doc('app_config')
          .get();

      if (!docSnapshot.exists || docSnapshot.data() == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('❌ تعذر الحصول على رقم التواصل')),
        );
        return;
      }

      final data = docSnapshot.data()!;
      // جلب رقم الواتساب من الفايربيس
      String whatsappNumber =
          data['delivery_whatsapp'] ?? data['whatsapp'] ?? data['phone'] ?? '';

      if (whatsappNumber.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('❌ رقم الواتساب غير متوفر حالياً')),
        );
        return;
      }

      // تنظيف الرقم من أي رموز غريبة
      whatsappNumber = whatsappNumber.replaceAll(RegExp(r'[^0-9+]'), '');

      // 2. نص الرسالة
      const String messageText = 'السلام عليكم، أود طلب إنشاء حساب جديد لمحل.';

      final Uri whatsappUri = Uri.parse(
        'https://wa.me/$whatsappNumber?text=${Uri.encodeComponent(messageText)}',
      );

      // 3. فتح الواتساب
      if (await canLaunchUrl(whatsappUri)) {
        await launchUrl(whatsappUri, mode: LaunchMode.externalApplication);
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('❌ تعذر فتح تطبيق الواتساب')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('❌ حدث خطأ: $e')));
    } finally {
      if (mounted) {
        setState(() => _isProcessing = false);
      }
    }
  }

  Future<void> _updateStoreFcmToken(String storeId) async {
    try {
      final fcmToken = await FirebaseMessaging.instance.getToken();
      if (fcmToken == null) return;

      final url = Uri.parse(
        'https://us-central1-sapeq-bd456.cloudfunctions.net/updateAgentStatus',
      );
      await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'agentId': storeId,
          'fcmToken': fcmToken,
          'isOnline': true,
        }),
      );
    } catch (e) {
      debugPrint('❌ فشل تحديث FCM Token: $e');
    }
  }

  Future<void> _loginAccount(String phone, String password) async {
    setState(() => _isProcessing = true);

    try {
      final querySnapshot = await FirebaseFirestore.instance
          .collection('stores')
          .where('phone', isEqualTo: phone)
          .where('password', isEqualTo: password)
          .limit(1)
          .get();

      if (querySnapshot.docs.isNotEmpty) {
        final doc = querySnapshot.docs.first;
        final data = doc.data();

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('userType', 'store');
        await prefs.setString('storeId', doc.id);

        if (!mounted) return;
        await _updateStoreFcmToken(doc.id);

        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => OrderPage(
              storeId: doc.id,
              storeName: data['storeName'] ?? '',
              address: data['address'] ?? '',
              phone: data['phone'] ?? '',
              storeRegion: data['storeRegion'] ?? '',
              isGuest: false,
              lat: (data['location']?['lat'] ?? 0.0).toDouble(),
              lng: (data['location']?['lng'] ?? 0.0).toDouble(),
              averageRating: (data['averageRating'] ?? 0.0).toDouble(),
              createdAt: data['createdAt']?.toDate().toString() ?? '',
              isOpen: data['isOpen'] ?? true,
              logoUrl: data['logoUrl'] ?? '',
              totalRating: (data['totalRating'] ?? 0.0).toDouble(),
            ),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('❌ رقم الهاتف أو كلمة السر خاطئة')),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('❌ حدث خطأ: $e')));
    } finally {
      setState(() => _isProcessing = false);
    }
  }

  Widget _buildTextField(
    TextEditingController controller,
    String label,
    IconData icon, {
    bool obscureText = false,
  }) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: TextField(
          controller: controller,
          obscureText: obscureText,
          decoration: InputDecoration(
            border: InputBorder.none,
            labelText: label,
            prefixIcon: Icon(icon, color: Colors.indigo),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        padding: const EdgeInsets.all(20),
        color: Colors.indigo.shade50,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'تسجيل الدخول',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
                color: Color.fromARGB(255, 55, 5, 190),
              ),
            ),
            const SizedBox(height: 20),
            _buildTextField(phoneController, 'رقم التليفون', Icons.phone),
            _buildTextField(
              passwordController,
              'كلمة السر',
              Icons.lock,
              obscureText: true,
            ),
            const SizedBox(height: 20),
            _isProcessing
                ? const CircularProgressIndicator()
                : Column(
                    children: [
                      ElevatedButton(
                        onPressed: () => _loginAccount(
                          phoneController.text.trim(),
                          passwordController.text.trim(),
                        ),
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                          backgroundColor: Colors.indigo,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                        ),
                        child: const Text(
                          'تسجيل الدخول',
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                      const SizedBox(height: 10),
                      // 🟢 الضغط هنا يرسل رسالة الواتساب مباشرة دون فتح أي صفحة جديدة
                      TextButton(
                        onPressed: _requestNewAccountViaWhatsApp,
                        child: const Text(
                          'إنشاء حساب جديد',
                          style: TextStyle(
                            decoration: TextDecoration.underline,
                            color: Colors.indigo,
                          ),
                        ),
                      ),
                    ],
                  ),
          ],
        ),
      ),
    );
  }
}
