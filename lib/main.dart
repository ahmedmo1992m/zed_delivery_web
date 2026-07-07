import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:audioplayers/audioplayers.dart';
import 'firebase_options.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; // تأكد إن الـimport ده موجود!
import 'package:zed_delivery/manager_home_page.dart';
import 'package:zed_delivery/mandoob_home_page.dart';
import 'package:zed_delivery/super_admin_dashboard_page.dart';
import 'package:zed_delivery/mandoob_login_page.dart';
import 'package:zed_delivery/customer_chat_page.dart';
import 'package:zed_delivery/login_screen.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:geolocator/geolocator.dart';
import 'dart:ui';
import 'create_store_order_page.dart';
import 'package:flutter/foundation.dart'
    show kIsWeb; // تأكد من استيراد هذه المكتبة

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  debugPrint("Handling a background message: ${message.messageId}");
  if (message.data['notification_type'] == 'new_order_broadcast') {
    debugPrint('New order notification received in background!');
  }
}

@pragma('vm:entry-point')
void onStart(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();

  if (service is AndroidServiceInstance) {
    service.setAsForegroundService();
  }

  // الاستماع للموقع كل 2 أمتار
  Geolocator.getPositionStream(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 2, // 👈 التحديث كل 2 متر كما طلبت
    ),
  ).listen((Position position) async {
    final prefs = await SharedPreferences.getInstance();
    final String? agentId = prefs.getString('agentId');

    if (agentId != null) {
      // إرسال الإحداثيات لـ Firestore
      await FirebaseFirestore.instance
          .collection('agents')
          .doc(agentId)
          .update({
            'latitude': position.latitude,
            'longitude': position.longitude,
            'lastLocationUpdateAt': FieldValue.serverTimestamp(),
          });
      debugPrint(
        "تم تحديث الموقع من الخلفية: ${position.latitude}, ${position.longitude}",
      );
    }
  });
}

// أضف هذه الدالة داخل class _MyAppState
Future<void> _checkAndStartService() async {
  final prefs = await SharedPreferences.getInstance();
  // التأكد إن المستخدم اللي فاتح التطبيق هو "مندوب"
  if (prefs.getString('userType') == 'agent') {
    final service = FlutterBackgroundService();
    // تشغيل الخدمة
    await service.startService();
    debugPrint("✅ تم طلب تشغيل خدمة الخلفية تلقائياً");
  }
}

Future<void> initializeService() async {
  if (kIsWeb) {
    debugPrint("Background service is not supported on Web. Skipping.");
    return;
  }
  final service = FlutterBackgroundService();
  await service.configure(
    androidConfiguration: AndroidConfiguration(
      onStart: onStart,
      autoStart: false, // لا تشغله تلقائياً، سنشغله من زر "بدأ العمل"
      isForegroundMode: true,
      notificationChannelId: 'default_channel',
      initialNotificationTitle: 'بنجز سائقين',
      initialNotificationContent: 'التطبيق يعمل ومستعد لاستقبال الطلبات    ',
      foregroundServiceNotificationId: 888,
    ),
    iosConfiguration: IosConfiguration(),
  );
}

// --- الدالة الرئيسية لتشغيل التطبيق ---
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await initializeService();
  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
  const AndroidNotificationChannel channel = AndroidNotificationChannel(
    'default_channel',
    'Default Notifications',
    description: 'This channel is used for important notifications.',
    importance: Importance.high,
    playSound: true,
    sound: RawResourceAndroidNotificationSound(
      'notification',
    ), // اسم الملف بدون .wav
  );

  await flutterLocalNotificationsPlugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >()
      ?.createNotificationChannel(channel);

  runApp(const MyApp());
}

// --- Widget الرئيسي للتطبيق ---
class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  AudioPlayer? _player;

  @override
  void initState() {
    super.initState();
    _setupFirebaseMessaging();
    _checkAndStartService();
  }

  void _setupFirebaseMessaging() async {
    // 🔥🔥🔥 الخطوة الجديدة والمهمة: طلب إذن الإشعارات أولاً 🔥🔥🔥
    NotificationSettings settings = await FirebaseMessaging.instance
        .requestPermission(
          alert: true,
          announcement: false,
          badge: true,
          carPlay: false,
          criticalAlert: false,
          provisional: false,
          sound: true,
        );

    debugPrint(
      'User Notification Permission Status: ${settings.authorizationStatus}',
    );
    // -------------------------------------------------------------
    // 1. جلب التوكن
    // التوكن هيتجاب دلوقتي بس لو المستخدم وافق في الخطوة اللي فاتت
    String? fcmToken = await FirebaseMessaging.instance.getToken();
    debugPrint("FCM Token for this device: $fcmToken");

    final prefs = await SharedPreferences.getInstance();
    final String? userType = prefs.getString('userType');
    final String? agentId = prefs.getString('agentId');

    if (userType == 'agent' && agentId != null) {
      await _updateAgentStatusInFirestore(agentId, true, fcmToken: fcmToken);
      // 🔑 الاستماع لتحديث التوكن وإرساله للسيرفر (مهم جداً لضمان عمل الإشعارات دائماً)
      FirebaseMessaging.instance.onTokenRefresh.listen((newToken) {
        debugPrint('Token refreshed, sending new token to server...');
        _updateAgentStatusInFirestore(agentId, true, fcmToken: newToken);
      });
    }

    FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
      debugPrint(
        '📩 إشعار جديد أثناء تشغيل التطبيق: ${message.notification?.title}',
      );
      const AndroidNotificationDetails androidPlatformChannelSpecifics =
          AndroidNotificationDetails(
            'default_channel',
            'Default Notifications',
            importance: Importance.high,
            priority: Priority.high,
            playSound: true,
          );
      const NotificationDetails platformChannelSpecifics = NotificationDetails(
        android: androidPlatformChannelSpecifics,
      );

      await flutterLocalNotificationsPlugin.show(
        0,
        message.notification?.title ?? 'إشعار جديد',
        message.notification?.body ?? '',
        platformChannelSpecifics,
      );

      if (message.notification != null) {
        String title = message.notification!.title ?? 'إشعار جديد';
        String body = message.notification!.body ?? '';

        _player = AudioPlayer();
        await _player!.play(AssetSource('audio/notification.wav'));
        if (!mounted) return;

        if (context.mounted) {
          showDialog(
            context: context,
            builder: (context) => AlertDialog(
              title: Text(title),
              content: Text(body),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('حسناً'),
                ),
              ],
            ),
          );
        }
      }
    });

    // إشعار تم فتحه من خارج التطبيق
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      debugPrint('🔔 تم فتح التطبيق من إشعار: ${message.notification?.title}');
    });

    // إشعار تم استلامه قبل فتح التطبيق
    RemoteMessage? initialMessage = await FirebaseMessaging.instance
        .getInitialMessage();
    if (initialMessage != null) {
      debugPrint(
        '📬 إشعار تم استلامه قبل فتح التطبيق: ${initialMessage.notification?.title}',
      );
    }
  }

  // ⭐⭐⭐ الكود الجديد الذي يجب وضعه مكان القديم ⭐⭐⭐
  // --- دالة لتحديث حالة المندوب في Firestore مباشرةً ---
  Future<void> _updateAgentStatusInFirestore(
    String agentId,
    bool isOnline, {
    String? fcmToken,
  }) async {
    try {
      Map<String, dynamic> updateData = {'isOnline': isOnline};

      if (fcmToken != null && isOnline) {
        // بنحدث التوكن بس لو المندوب داخل (online)
        updateData['fcmToken'] = fcmToken;
      } else if (!isOnline) {
        // عند تسجيل الخروج، بنمسح التوكن
        updateData['fcmToken'] = FieldValue.delete();
      }

      // ⭐ تحديث مباشر لملف المندوب في Firestore
      await FirebaseFirestore.instance
          .collection('agents')
          .doc(agentId)
          .update(updateData);

      debugPrint('✅ Agent status updated in Firestore: $isOnline for $agentId');
    } catch (e) {
      debugPrint('⚠️ Error updating agent status in Firestore: $e');
    }
  }

  // ⭐⭐⭐ نهاية الكود الجديد ⭐⭐⭐
  Future<void> logoutAgent(String agentId) async {
    await _updateAgentStatusInFirestore(agentId, false);
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();

    if (navigatorKey.currentContext != null) {
      navigatorKey.currentState!.pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const MandoobLoginPage()),
        (Route<dynamic> route) => false,
      );
    }
  }

  // --- دالة فحص المستخدم المسجل دخول ---
  Future<Widget> _checkLoggedInUser() async {
    final prefs = await SharedPreferences.getInstance();
    final String? userType = prefs.getString('userType');
    final currentUser = FirebaseAuth.instance.currentUser;
    if (userType == 'super_admin') {
      final String adminName = prefs.getString('adminName') ?? 'سوبر أدمن';
      return SuperAdminDashboardPage(adminName: adminName);
    } else if (userType == 'agent') {
      final String agentName =
          prefs.getString('agentName') ?? 'مندوب غير معروف';
      final String agentPhone = prefs.getString('agentPhone') ?? '';
      final bool currentHasActiveOrder =
          prefs.getBool('hasActiveOrder') ?? false;
      // ✅ تمرير الدالة لتحديث الحالة عند الحاجة (مثلاً من صفحة المندوب الرئيسية)
      return MandoobHomePage(
        agentName: agentName,
        agentPhone: agentPhone,
        onOrderDelivered: () {},
        onStatusToggle: (bool status) async {
          String? currentToken = status
              ? await FirebaseMessaging.instance.getToken()
              : null;
          await _updateAgentStatusInFirestore(
            prefs.getString('agentId')!,
            status,
            fcmToken: currentToken,
          );
        },
        // 💡💡 الخطوة الجديدة: تمرير دالة تسجيل الخروج 💡💡
        onLogout: () {
          final String? agentId = prefs.getString('agentId');
          if (agentId != null) {
            logoutAgent(agentId);
          }
        },
        hasActiveOrder: currentHasActiveOrder,
      );
    } else if (userType == 'manager') {
      final String managerName = prefs.getString('managerName') ?? 'مدير';
      final String managerId = prefs.getString('managerId') ?? '';
      return ManagerHomePage(managerName: managerName, managerId: managerId);
    } else if (userType == 'store') {
      final String storePhone = prefs.getString('storeId') ?? '';
      final String storeName = prefs.getString('storeName') ?? 'محل';
      final String managerId = prefs.getString('managerId') ?? '';

      return CreateStoreOrderPage(
        storePhone: storePhone,
        storeName: storeName,
        initialStoreAddress: '',
        managerId: managerId,
      );
    } else if (currentUser != null) {
      return const ChatPage();
    } else {
      return const MandoobLoginPage();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey, // اضف هنا

      title: 'زد تطبيق التوصيل',
      debugShowCheckedModeBanner: false,
      routes: {
        '/chat': (context) => const ChatPage(),
        '/login': (context) => const LoginScreen(),
      },
      theme: ThemeData(
        primarySwatch: Colors.blue,
        visualDensity: VisualDensity.adaptivePlatformDensity,
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFB39DDB),
          foregroundColor: Colors.white,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            minimumSize: const Size(double.infinity, 48),
            backgroundColor: const Color(0xFFB39DDB),
            foregroundColor: Colors.white,
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
      home: FutureBuilder<Widget>(
        future: _checkLoggedInUser(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFB39DDB), Colors.white],
                ),
              ),
              child: const Center(child: CircularProgressIndicator()),
            );
          } else if (snapshot.hasError) {
            return Scaffold(
              body: Center(
                child: Text('خطأ في تحميل البيانات: ${snapshot.error}'),
              ),
            );
          } else {
            return Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFB39DDB), Colors.white],
                ),
              ),
              child: snapshot.data ?? const MandoobLoginPage(),
            );
          }
        },
      ),
    );
  }
}
