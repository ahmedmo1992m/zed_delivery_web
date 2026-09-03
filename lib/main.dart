import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'services/cart_provider.dart';
import 'package:provider/provider.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:async';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart'; // 💡 تم الإضافة
import 'bngez_splash_screen.dart';
// **********************************************
// 💡 الإضافات الجديدة لـ Local Notifications
// **********************************************

// تهيئة الـ Plugin الخاص بـ Local Notifications
final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

// تعريف القناة (Channel) لإشعارات الأندرويد
const AndroidNotificationChannel channel = AndroidNotificationChannel(
  'high_importance_channel', // id: مهم إنك تستخدمه في الـ Backend لما تبعت الإشعار
  'إشعارات الطلبات الهامة', // title
  description: 'القناة الخاصة بالإشعارات المهمة للطلبات الجديدة في تطبيق بنجز.',
  importance: Importance.max,
);

// **********************************************
// **********************************************

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // **********************************************
  // 💡 إضافة: تهيئة Local Notifications والقناة على Android
  // **********************************************

  // 1. إنشاء القناة على الأندرويد
  await flutterLocalNotificationsPlugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >()
      ?.createNotificationChannel(channel);

  // 2. تهيئة إعدادات Local Notifications
  const AndroidInitializationSettings initializationSettingsAndroid =
      AndroidInitializationSettings('@mipmap/ic_launcher'); // أيقونة التطبيق

  const InitializationSettings initializationSettings = InitializationSettings(
    android: initializationSettingsAndroid,
    // iOS: أضف هنا: ios: DarwinInitializationSettings(), لو بتدعم iOS
  );
  await flutterLocalNotificationsPlugin.initialize(initializationSettings);

  // **********************************************
  // **********************************************

  Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    ); // تأكيد تهيئة Firebase
    // هنا ممكن تعمل أي حاجة مع الرسالة، زي طباعة بياناتها
    debugPrint(
      'رسالة في الخلفية: ${message.messageId}',
    ); // تم تعديل ('...') لـ debugPrint
  }

  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

  runApp(
    ChangeNotifierProvider(create: (_) => CartProvider(), child: const MyApp()),
  );
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  String? storeId;
  final AudioPlayer _audioPlayer = AudioPlayer();
  int _previousOrdersCount = 0;
  StreamSubscription<QuerySnapshot>? _orderSubscription;

  @override
  void initState() {
    super.initState();
    _checkLoginStatus();
    FirebaseMessaging messaging = FirebaseMessaging.instance;

    // طلب إذن الإشعارات (خصوصًا على iOS)
    messaging.requestPermission(alert: true, badge: true, sound: true);

    // استقبال الرسائل أثناء تشغيل التطبيق (Foreground)
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      if (message.notification != null) {
        // 💡 التعديل هنا: استخدام Local Notifications لعرض الإشعار بدلاً من SnackBar
        RemoteNotification? notification = message.notification;
        AndroidNotification? android = message.notification?.android;

        // عرض الإشعار باستخدام Local Notifications
        if (notification != null && android != null) {
          flutterLocalNotificationsPlugin.show(
            notification.hashCode,
            notification.title,
            notification.body,
            NotificationDetails(
              android: AndroidNotificationDetails(
                channel.id,
                channel.name,
                channelDescription: channel.description,
                icon: android
                    .smallIcon, // ممكن تستخدم أي أيقونة موجودة في drawable
              ),
            ),
            // payload: ممكن تبعت هنا البيانات الإضافية لو حبيت تعمل إجراء عند الضغط على الإشعار
          );
        }

        // تشغيل الصوت اللي حضرتك مجهزه (بدون تغيير)
        _playOrderSound();

        // ❌ تم حذف ScaffoldMessenger.of().showSnackBar() لمنع ظهورها مع الإشعار الجديد
      }
    });
  }

  void _setupStoreOrdersListener(String currentStoreId) {
    _orderSubscription?.cancel();

    _orderSubscription = FirebaseFirestore.instance
        .collection('stores')
        .doc(currentStoreId)
        .collection('orders')
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .listen((snapshot) {
          final newOrdersCount = snapshot.docs.length;
          if (newOrdersCount > _previousOrdersCount) {
            _playOrderSound();
          }
          _previousOrdersCount = newOrdersCount;
        });
  }

  Future<void> _playOrderSound() async {
    await _audioPlayer.play(AssetSource('sounds/new_order_sound.mp3'));
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    _orderSubscription?.cancel();
    super.dispose();
  }

  Future<void> _checkLoginStatus() async {
    // الدالة دي دلوقتي بقيت مسؤولة فقط عن ربط إشعارات وتوكن المحلات في الخلفية أول ما الأبلكيشن يقوم
    try {
      final prefs = await SharedPreferences.getInstance();
      final userType = prefs.getString('userType');

      if (userType == 'store') {
        final storedStoreId = prefs.getString('storeId') ?? '';

        if (storedStoreId.isNotEmpty) {
          // تشغيل مستمع الأوردرات للمحل عشان الصوت يشتغل
          _setupStoreOrdersListener(storedStoreId);

          // تحديث توكن الإشعارات للمحل في قاعدة البيانات
          FirebaseMessaging.instance.getToken().then((token) {
            if (token != null) {
              debugPrint('FCM Token for Store $storedStoreId: $token');
              FirebaseFirestore.instance
                  .collection('stores')
                  .doc(storedStoreId)
                  .update({'fcmToken': token});
            }
          });

          FirebaseMessaging.instance.onTokenRefresh.listen((newToken) {
            FirebaseFirestore.instance
                .collection('stores')
                .doc(storedStoreId)
                .update({'fcmToken': newToken});
          });
        }
      }
    } catch (e, st) {
      debugPrint('Error in Background Notification Setup: $e\n$st');
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'بنجز',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        visualDensity: VisualDensity.adaptivePlatformDensity,
        fontFamily: 'Cairo',
      ),
      home: const BngezSplashScreen(),
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<Color?> _colorAnimation;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    )..repeat(reverse: true);

    _colorAnimation = ColorTween(
      begin: const Color(0xFFFF3B30),
      end: Colors.white,
    ).animate(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _colorAnimation,
      builder: (context, child) => Scaffold(
        body: Container(
          color: _colorAnimation.value,
          child: const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'ZED',
                  style: TextStyle(
                    fontSize: 40,
                    fontWeight: FontWeight.bold,
                    color: Color.fromARGB(255, 14, 5, 0),
                  ),
                ),
                SizedBox(height: 1), // مسافة بين الكلمتين
                Text(
                  'Delivery',
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w500,
                    color: Color.fromARGB(255, 14, 5, 0),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
