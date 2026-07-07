// mandoob_login_page.dart
// ignore_for_file: use_build_context_synchronously

import 'package:device_info_plus/device_info_plus.dart'; // لا تنسَ هذا الـ Import
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'mandoob_register_page.dart'; // تأكد أن اسم الملف مطابق تماماً لما سميته في مجلد lib
import 'mandoob_home_page.dart';
import 'super_admin_dashboard_page.dart';
import 'manager_home_page.dart';
import 'dart:io';
import 'create_store_order_page.dart';
import 'package:flutter/foundation.dart' show kIsWeb; // تأكد من هذا الاستيراد

class MandoobLoginPage extends StatefulWidget {
  const MandoobLoginPage({super.key});

  @override
  MandoobLoginPageState createState() => MandoobLoginPageState();
}

class MandoobLoginPageState extends State<MandoobLoginPage> {
  bool _isLoading = false;
  final usernameController = TextEditingController();
  final passwordController = TextEditingController();
  final TextEditingController phoneController =
      TextEditingController(); // هذا الحقل غير مستخدم في منطق الدخول الحالي

  @override
  void dispose() {
    usernameController.dispose();
    passwordController.dispose();
    phoneController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // تأكد من إضافة هذا السطر هنا لاستدعاء الدالة
  }

  Future<void> _showAddStoreDialog() async {
    final TextEditingController phoneCtrl = TextEditingController();
    final TextEditingController nameCtrl = TextEditingController();
    final TextEditingController passCtrl = TextEditingController();
    final TextEditingController addressCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تسجيل محل جديد'),
        content: SingleChildScrollView(
          child: Column(
            children: [
              TextField(
                controller: phoneCtrl,
                decoration: const InputDecoration(
                  labelText: 'رقم الهاتف (الاسم)',
                ),
              ),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'اسم المحل'),
              ),
              TextField(
                controller: passCtrl,
                decoration: const InputDecoration(labelText: 'كلمة السر'),
              ),
              TextField(
                controller: addressCtrl,
                decoration: const InputDecoration(labelText: 'العنوان'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () async {
              await FirebaseFirestore.instance
                  .collection('pnges_stores')
                  .doc(phoneCtrl.text.trim())
                  .set({
                    'phone': phoneCtrl.text.trim(),
                    'storeName': nameCtrl.text.trim(),
                    'password': passCtrl.text.trim(),
                    'address': addressCtrl.text.trim(),
                    'manager_id': '', // القيمة فارغة كما طلبت
                    'isActive': true,
                  });
              if (mounted) Navigator.pop(context);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  Future<void> _checkDeviceAndRegisterManager() async {
    // 1. جلب معرف الجهاز الحالي
    final DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();
    String? deviceId;
    if (Theme.of(context).platform == TargetPlatform.android) {
      AndroidDeviceInfo androidInfo = await deviceInfo.androidInfo;
      deviceId = androidInfo.id;
    }

    if (deviceId == null) return;

    // 2. البحث عن عدد الحسابات المسجلة بهذا الجهاز في مجموعة 'managers'
    // ملاحظة: تأكد أنك تحفظ 'deviceId' عند إنشاء حساب المدير
    final QuerySnapshot querySnapshot = await FirebaseFirestore.instance
        .collection('managers')
        .where('deviceId', isEqualTo: deviceId)
        .get();

    // 3. التحقق من الشرط (أقل من 2)
    if (querySnapshot.docs.length >= 2) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ عذراً، لا يمكنك إنشاء حسابات اخرى .'),
          backgroundColor: Colors.red,
        ),
      );
    } else {
      // 4. إذا كان العدد أقل من 2، نفتح نافذة الإنشاء
      _showAddManagerDialog(deviceId);
    }
  }

  // الدالة الاحترافية لإنشاء المدير
  Future<void> _showAddManagerDialog(String deviceId) async {
    final TextEditingController managerIdCtrl = TextEditingController();
    final TextEditingController managerNameCtrl = TextEditingController();
    final TextEditingController passwordCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (context) {
        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'إنشاء حساب مدير جديد',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.teal,
                  ),
                ),
                const SizedBox(height: 20),
                _buildTextField(
                  managerIdCtrl,
                  'رقم الهاتف ',
                  Icons.phone_android,
                ),
                const SizedBox(height: 12),
                _buildTextField(managerNameCtrl, 'اسم المدير', Icons.person),
                const SizedBox(height: 12),
                _buildTextField(
                  passwordCtrl,
                  'كلمة السر',
                  Icons.lock,
                  obscure: true,
                ),
                const SizedBox(height: 25),
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text(
                          'إلغاء',
                          style: TextStyle(color: Colors.grey),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.teal,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () async {
                          try {
                            await FirebaseFirestore.instance
                                .collection('managers')
                                .doc(managerIdCtrl.text.trim())
                                .set({
                                  'managerName': managerNameCtrl.text.trim(),
                                  'password': passwordCtrl.text.trim(),
                                  'phone': managerIdCtrl.text
                                      .trim(), // الهاتف = المعرف
                                  'paymentPhoneNumber': '01500083403',
                                  'commissionRate': 0.005,
                                  'duesLimit': 1000.0,
                                  'currentDues': 0.0,
                                  'totalEarnings': 0.0,
                                  'isActive': true,
                                  'deviceId': deviceId,
                                });
                            if (!mounted) return;
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('تم إنشاء الحساب بنجاح'),
                              ),
                            );
                          } catch (e) {
                            ScaffoldMessenger.of(
                              context,
                            ).showSnackBar(SnackBar(content: Text('خطأ: $e')));
                          }
                        },
                        child: const Text(
                          'إنشاء الحساب',
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // المساعد لتصميم الخانات بالأيقونات
  Widget _buildTextField(
    TextEditingController controller,
    String label,
    IconData icon, {
    bool obscure = false,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: Colors.teal),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: Colors.grey[50],
      ),
    );
  }

  Future<void> _updateAgentStatusInFirestore(
    String agentId,
    bool isOnline, {
    String? fcmToken,
  }) async {
    try {
      Map<String, dynamic> updateData = {
        'isOnline': isOnline,
        'latitude': null, // أو 0.0
        'longitude': null, // أو 0.0
        'lastLocationUpdateAt':
            FieldValue.serverTimestamp(), // بيتم تحديثه هنا كمان
      };

      if (fcmToken != null && isOnline) {
        updateData['fcmToken'] = fcmToken;
      }

      // ⭐ التعديل هنا: استخدام set مع merge: true
      await FirebaseFirestore.instance
          .collection('agents')
          .doc(agentId)
          .set(updateData, SetOptions(merge: true)); // استخدام set مع merge

      debugPrint('Agent status updated in Firestore: $isOnline for $agentId');
    } catch (e) {
      debugPrint('Error updating agent status in Firestore: $e');
    }
  }

  Future<void> _checkInternetAndLogin() async {
    bool isConnected = true;

    // فحص الاتصال (فقط على الموبايل لأن الويب لا يدعم dart:io)
    if (!kIsWeb) {
      try {
        final result = await InternetAddress.lookup('google.com');
        isConnected = result.isNotEmpty && result[0].rawAddress.isNotEmpty;
      } on SocketException catch (_) {
        isConnected = false;
      }
    }

    // إذا لم يوجد إنترنت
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

    // إذا كان هناك إنترنت، أو كنا على الويب، أكمل عملية تسجيل الدخول
    _login();
  }

  Future<void> _login() async {
    setState(() => _isLoading = true);
    String username = usernameController.text.trim();
    String password = passwordController.text.trim();

    if (username.isEmpty || password.isEmpty) {
      setState(() => _isLoading = false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الرجاء إدخال اسم المستخدم وكلمة السر')),
      );
      return;
    }

    try {
      // 1. محاولة تسجيل الدخول كمسؤول عام (Super Admin)
      DocumentSnapshot superAdminDoc = await FirebaseFirestore.instance
          .collection('super_admins')
          .doc(username)
          .get();

      if (superAdminDoc.exists && superAdminDoc.data() != null) {
        Map<String, dynamic> adminData =
            superAdminDoc.data() as Map<String, dynamic>;
        String storedAdminPassword = adminData.containsKey('password')
            ? adminData['password']
            : '';
        String adminName = adminData.containsKey('adminName')
            ? adminData['adminName']
            : 'سوبر أدمن';

        if (storedAdminPassword == password) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('✅ تم تسجيل الدخول كمسؤول عام بنجاح!'),
            ),
          );

          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('userType', 'super_admin');
          await prefs.setString('adminName', adminName);
          await prefs.setString('adminId', username);

          usernameController.clear();
          passwordController.clear();

          if (!mounted) return;
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) =>
                  SuperAdminDashboardPage(adminName: adminName),
            ),
          );
          return;
        }
      }

      // 2. محاولة تسجيل الدخول كمدير (Manager)
      DocumentSnapshot managerDoc = await FirebaseFirestore.instance
          .collection('managers')
          .doc(username)
          .get();

      if (managerDoc.exists && managerDoc.data() != null) {
        Map<String, dynamic> managerData =
            managerDoc.data() as Map<String, dynamic>;
        String storedManagerPassword = managerData.containsKey('password')
            ? managerData['password']
            : '';
        String managerName = managerData.containsKey('managerName')
            ? managerData['managerName']
            : 'مدير';
        String managerPhone = managerData.containsKey('phone')
            ? managerData['phone']
            : '';

        if (storedManagerPassword == password) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('✅ تم تسجيل الدخول كمدير بنجاح!')),
          );

          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('userType', 'manager');
          await prefs.setString('managerId', username);
          await prefs.setString('managerName', managerName);
          await prefs.setString('managerPhone', managerPhone);

          usernameController.clear();
          passwordController.clear();

          if (!mounted) return;
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) => ManagerHomePage(
                managerName: managerName,
                managerId: username,
              ),
            ),
          );
          return;
        }
      }
      // 3. محاولة تسجيل الدخول كمحل (Store)
      DocumentSnapshot storeDoc = await FirebaseFirestore.instance
          .collection('pnges_stores')
          .doc(username) // نفترض أن الـ username هو رقم الهاتف
          .get();

      if (storeDoc.exists && storeDoc.data() != null) {
        Map<String, dynamic> storeData =
            storeDoc.data() as Map<String, dynamic>;
        String storedPassword = storeData['password'] ?? '';
        String storeName = storeData['storeName'] ?? 'محل غير معروف';
        String storeAddress = storeData['address'] ?? '';
        String managerId = storeData['manager_id'] ?? '';

        if (storedPassword == password) {
          if (!mounted) return;

          // حفظ البيانات في SharedPreferences
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('userType', 'store');
          await prefs.setString('storeId', username);
          await prefs.setString('storeName', storeName);
          await prefs.setString('managerId', managerId); // <--- إضافة هذا السطر
          await prefs.setString('username', username);
          if (!mounted) return;

          // الانتقال لصفحة المحل مع تمرير البيانات
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) => CreateStoreOrderPage(
                storePhone:
                    username, // تأكد أن الاسم يطابق الاسم في كلاس CreateStoreOrderPage
                storeName: storeName,
                initialStoreAddress: storeAddress,
                managerId: managerId, // <--- تمرير الـ ID للصفحة
              ),
            ),
          );
          return; // نخرج من الدالة بعد نجاح التسجيل
        } else {
          // كلمة السر خطأ
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('❌ كلمة سر المحل غير صحيحة')),
          );
          return;
        }
      }
      // 3. إذا لم يكن مسؤول عام أو مدير، محاولة تسجيل الدخول كمندوب
      DocumentSnapshot agentDoc = await FirebaseFirestore.instance
          .collection('agents')
          .doc(username)
          .get();

      if (!mounted) return;

      if (agentDoc.exists && agentDoc.data() != null) {
        String storedPassword = agentDoc['password'] ?? '';
        String agentName = agentDoc['agentName'] ?? 'غير معروف';
        String agentPhone = agentDoc['agentPhone'] ?? '';
        double commissionRate = (agentDoc['commissionRate'] is num)
            ? agentDoc['commissionRate'].toDouble()
            : 0.10;
        int completedOrdersCount = (agentDoc['completedOrdersCount'] is int)
            ? agentDoc['completedOrdersCount']
            : 0;

        double currentDues = 0.0;
        if (agentDoc['currentDues'] != null) {
          dynamic duesValue = agentDoc['currentDues'];
          if (duesValue is num) {
            currentDues = duesValue.toDouble();
          } else if (duesValue is String) {
            currentDues = double.tryParse(duesValue) ?? 0.0;
          }
        }

        double duesLimit = (agentDoc['duesLimit'] is num)
            ? agentDoc['duesLimit'].toDouble()
            : 500.0;
        bool isActive = agentDoc['isActive'] ?? true;
        String? paymentPhoneNumber = (agentDoc['paymentPhoneNumber'] is String)
            ? agentDoc['paymentPhoneNumber']
            : (agentDoc['paymentPhoneNumber'] is num
                  ? agentDoc['paymentPhoneNumber'].toString()
                  : null);
        double totalEarnings = (agentDoc['totalEarnings'] is num)
            ? agentDoc['totalEarnings'].toDouble()
            : 0.0;
        bool hasActiveOrder = agentDoc['hasActiveOrder'] ?? false;
        if (!isActive) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'تم إيقاف حسابك. الرجاء التواصل مع الإدارة.',
                style: TextStyle(color: Colors.white),
              ),
              backgroundColor: Colors.red,
              duration: Duration(seconds: 5),
            ),
          );
          return;
        }

        if (currentDues >= duesLimit) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'لقد وصلت للحد الأقصى للمستحقات ($duesLimit جنيه). يرجى السداد لمواصلة العمل.',
                style: const TextStyle(color: Colors.white),
              ),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 5),
            ),
          );
          return;
        }

        if (storedPassword == password) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('✅ تم تسجيل الدخول بنجاح!')),
          );
          final agentDocRef = FirebaseFirestore.instance
              .collection('agents')
              .doc(username);
          final agentSnapshot = await agentDocRef.get();
          if (agentSnapshot.exists) {
            final agentData = agentSnapshot.data() as Map<String, dynamic>;
            if (!agentData.containsKey('maxOrders')) {
              await agentDocRef.update({'maxOrders': 4});
            }
          }
          // ****** الجزء الجديد والمهم هنا للمناديب ******

          // 1️⃣ جلب FCM Token من Firebase Messaging
          String? fcmToken = await FirebaseMessaging.instance.getToken();
          debugPrint('FCM Token on login: $fcmToken');

          // 2️⃣ تحديث حالة المندوب (isOnline: true) في Firestore مباشرةً
          //    مع تحديث الـFCM Token
          await _updateAgentStatusInFirestore(
            username, // Agent ID
            true, // isOnline: true
            fcmToken: fcmToken,
          );

          String currentCycleId =
              agentDoc.data() != null &&
                  (agentDoc.data() as Map).containsKey('currentCycleId') &&
                  agentDoc['currentCycleId'] != null
              ? agentDoc['currentCycleId'].toString()
              : '0'; // إذا لم يكن موجوداً، نعتبره '0'

          // إذا لم يكن موجوداً في الداتابيز، نقوم بإنشائه الآن
          if (!(agentDoc.data() as Map).containsKey('currentCycleId')) {
            await FirebaseFirestore.instance
                .collection('agents')
                .doc(username)
                .update({'currentCycleId': '0'});
          }
          // حفظ الـ cycleId في الـ SharedPreferences عشان تستخدمه في أي مكان في التطبيق
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('currentCycleId', currentCycleId);
          await prefs.setString('userType', 'agent');
          await prefs.setString('agentId', username); // حفظ ID المندوب
          await prefs.setString('agentName', agentName);
          await prefs.setString('agentPhone', agentPhone);
          await prefs.setDouble('commissionRate', commissionRate);
          await prefs.setInt('completedOrdersCount', completedOrdersCount);
          await prefs.setDouble('currentDues', currentDues);
          await prefs.setDouble('duesLimit', duesLimit);
          await prefs.setBool('isActive', isActive);
          if (paymentPhoneNumber != null) {
            await prefs.setString('paymentPhoneNumber', paymentPhoneNumber);
          } else {
            await prefs.remove('paymentPhoneNumber');
          }
          await prefs.setDouble('totalEarnings', totalEarnings);
          // لا نحتاج لحفظ 'isOnline' في SharedPreferences هنا، السيرفر هو المصدر الأساسي للحالة

          usernameController.clear();
          passwordController.clear();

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
        } else {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('❌ كلمة السر غير صحيحة')),
          );
        }
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('❌ اسم المستخدم غير موجود أو كلمة السر غير صحيحة'),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('❌ حدث خطأ: $e')));
    } finally {
      // هذا هو السطر الذي سيحل المشكلة، أضفه هنا:
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  } // هذا قوس إغلاق دالة _login

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text(
          'تسجيل الدخول',
          style: TextStyle(color: Colors.white),
        ),
        backgroundColor: Color(0xFF00796B),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // 1. الشعار يوضع هنا في أول سطر داخل الـ children
            Padding(
              padding: const EdgeInsets.only(top: 20, bottom: 30),
              child: Center(
                child: Image.asset(
                  'assets/appicon.jpg',
                  height: 120,
                  width: 120,
                  fit: BoxFit.contain,
                ),
              ),
            ),
            const SizedBox(height: 30),
            TextField(
              controller: usernameController,
              keyboardType: TextInputType.text,
              decoration: InputDecoration(
                labelText: '  رقم الهاتف',
                hintText: 'أدخل  رقم الهاتف المسجل بالتطبيق  ',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                prefixIcon: Icon(Icons.person, color: Color(0xFF00796B)),
                contentPadding: const EdgeInsets.symmetric(
                  vertical: 16.0,
                  horizontal: 16.0,
                ),
              ),
            ),
            const SizedBox(height: 15),
            TextField(
              controller: passwordController,
              obscureText: true,
              decoration: InputDecoration(
                labelText: 'كلمة السر',
                hintText: 'أدخل كلمة السر الخاصة بك',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                prefixIcon: Icon(Icons.lock, color: Color(0xFF00796B)),
                contentPadding: const EdgeInsets.symmetric(
                  vertical: 16.0,
                  horizontal: 16.0,
                ),
              ),
            ),
            const SizedBox(height: 30),
            // هذا هو الجزء الموجود داخل الـ build (تحت الـ ElevatedButton)
            _isLoading
                ? const Center(child: CircularProgressIndicator())
                : ElevatedButton(
                    onPressed: _checkInternetAndLogin, // قمنا بتغييرها هنا
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF00796B),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 5,
                    ),
                    child: const Text(
                      'تسجيل الدخول',
                      style: TextStyle(fontSize: 18),
                    ),
                  ),
            // أضف هذا الجزء بعد زر "تسجيل الدخول" وقبل الـ SizedBox(height: 25) التالي
            const SizedBox(height: 25),

            StreamBuilder<DocumentSnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('settings')
                  .doc('app_config')
                  .snapshots(),
              builder: (context, snapshot) {
                // إذا كانت البيانات لا تزال تحمل، لا نعرض شيئاً
                if (!snapshot.hasData || !snapshot.data!.exists) {
                  return const SizedBox.shrink();
                }

                // قراءة القيمة من Firebase
                bool canRegister =
                    snapshot.data!.get('allow_registration') ?? false;

                // إذا كانت القيمة false، نخفي الزر تماماً
                if (!canRegister) {
                  return const SizedBox.shrink();
                }

                // إذا كانت true، نظهر الزر مع كود الفحص الخاص بالجهاز
                return Padding(
                  padding: const EdgeInsets.only(top: 25),
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      // 1. جلب معرف الجهاز
                      final DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();
                      String? deviceId;

                      if (Theme.of(context).platform ==
                          TargetPlatform.android) {
                        AndroidDeviceInfo androidInfo =
                            await deviceInfo.androidInfo;
                        deviceId = androidInfo.id; // معرف الجهاز الفريد
                      }

                      // 2. الفحص في Firebase
                      final querySnapshot = await FirebaseFirestore.instance
                          .collection('agents')
                          .where('deviceId', isEqualTo: deviceId)
                          .get();

                      // 3. اتخاذ القرار
                      if (querySnapshot.docs.length >= 2) {
                        // لو الجهاز مسجل مسبقاً
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'عذراً، تم تسجيل حساب سابق من هذا الجهاز. للمساعدة تواصل مع الإدارة: 01500083403',
                            ),
                            backgroundColor: Colors.red,
                            duration: Duration(seconds: 5),
                          ),
                        );
                      } else {
                        // لو الجهاز جديد، يدخل عادي
                        if (!context.mounted) return;
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const MandoobRegisterPage(),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.person_add), // أيقونة إضافة شخص
                    label: const Text(
                      'إنشاء حساب مندوب جديد',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      side: const BorderSide(
                        color: Color(0xFF00796B),
                        width: 2,
                      ), // إطار أزرق
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 15),

            // استبدل الـ Padding القديم بهذا:
            Padding(
              padding: const EdgeInsets.only(top: 15),
              child: OutlinedButton.icon(
                onPressed: _showAddStoreDialog,
                icon: const Icon(Icons.store_mall_directory),
                label: const Text(
                  'تسجيل محل جديد',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(
                    double.infinity,
                    50,
                  ), // هذا السطر يجعل العرض كاملاً
                  side: const BorderSide(
                    color: Color(0xFF00796B),
                    width: 2,
                  ), // نفس الإطار
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ), // نفس الحواف
                  foregroundColor: const Color(0xFF00796B), // نفس اللون
                ),
              ),
            ),
            const SizedBox(height: 15),

            // تأكد أن الكود الخاص به يبدو هكذا:
            Padding(
              padding: const EdgeInsets.only(top: 15),
              child: OutlinedButton.icon(
                onPressed: _checkDeviceAndRegisterManager,
                icon: const Icon(Icons.local_shipping_outlined, size: 22),
                label: const Text(
                  'إنشاء حساب شركة شحن وتوصيل',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 50), // عرض كامل
                  side: const BorderSide(
                    color: Color(0xFF00796B),
                    width: 2,
                  ), // إطار متناسق
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ), // حواف دائرية
                  foregroundColor: const Color(
                    0xFF00796B,
                  ), // لون النص والأيقونة
                ),
              ),
            ),
            const SizedBox(height: 50),
          ],
        ),
      ),
    );
  }
}
