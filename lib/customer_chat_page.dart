// ignore_for_file: use_build_context_synchronously
import 'package:flutter/material.dart';
import 'tracking_map_screen.dart';
import 'package:audioplayers/audioplayers.dart'; // عشان تشغيل الصوت
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:async';
import 'dart:developer' as dev;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:uuid/uuid.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'dart:convert';
import 'dart:io';
import 'package:record/record.dart';
import 'package:zed/privacy_policy_page.dart';
import 'package:geolocator/geolocator.dart';
import 'package:zed/device_helper.dart';
import 'package:flutter/services.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:lottie/lottie.dart';

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

const double mansouraLat = 31.0364;
const double mansouraLng = 31.3807;
const double allowedRadiusInMeters = 10000; // 10 كم

class _ChatPageState extends State<ChatPage> {
  Timer? _recordingTimer; // محتاج تعمل import لـ 'dart:async' فوق
  int _recordingDuration = 0; // الثواني اللي عدت
  bool isRecording = false; // هل الزبون بيسجل دلوقتي؟
  bool isLocked = false; // هل سحب لفوق وقفل التسجيل؟
  double dragOffset = 0.0; // عشان نحسب السحب لفوق قد إيه
  int _statusIndex = 0; // عشان نعرف إحنا في أنهي جملة
  final AudioRecorder audioRecorder = AudioRecorder();
  final List<String> _searchMessages = [
    "جاري البحث عن أقرب مندوب ليك... 🔍 ✨",
    "     برجاء الانتظار   📍 🛵",
    "   بمجرد قبول مشوارك ستظهر بيانات المندوب   🕵️‍♂️ ⚡",
    "لحظات.. وسيقبل أقرب مندوب المشوار     ⏳ ✨",
    "  عادةً ما تستغرق العملية 5 دقائق ⏳ 🛵",
  ];
  bool _isSearchingForDriver = false; // لإظهار أو إخفاء العدسة
  String _searchStatusText = "جاري البحث عن أقرب مندوب ليك...";
  Timer? _statusTimer; // لازم تعمل import 'async' فوق خالص
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final user = FirebaseAuth.instance.currentUser;
  String _currentSessionId = const Uuid().v4();
  List<Map<String, dynamic>> _messages = [];
  final List<File> _selectedFiles = [];
  StreamSubscription? _chatSubscription;
  StreamSubscription? _banSubscription;

  bool _isTyping = false;
  bool? _cachedInsideMansoura;

  String _deviceId = "";
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  DateTime? _lastPressedAt; // متغير لمراقبة وقت آخر ضغطة رجوع
  bool _isOrderFinalized = false; // عشان نعرف إن الطلب اتحول لدليفري

  @override
  void initState() {
    super.initState();

    // مراقبة حالة الأوردر
    FirebaseFirestore.instance
        .collection('client_orders')
        .where('sessionId', isEqualTo: _currentSessionId)
        .snapshots()
        .listen((snapshot) {
          if (snapshot.docs.isNotEmpty) {
            var orderData = snapshot.docs.first.data();
            var orderStatus = orderData['status'];

            // لو الحالة بقت مقبولة
            if (orderStatus == 'accepted') {
              if (mounted) {
                setState(() {
                  _isSearchingForDriver = false; // اخفي العدسة فوراً
                  _isOrderFinalized =
                      true; // القفل السحري: فعّل مسار الشات مع المندوب
                });
                _statusTimer?.cancel(); // وقف تايمر جمل البحث

                // نصيحة: ممكن تطلع SnackBar أو Alert بسيط يعرف العميل إن المندوب قبله
                /* ScaffoldMessenger.of(context).showSnackBar(
           SnackBar(content: Text("الكابتن ${orderData['driverName']} قبل طلبك وفي الطريق إليك"))
        ); */
              }
            }
          }
        });
    _setupFcmToken(); // ضيف السطر ده هنا
    _initDeviceId().then((_) {
      if (_deviceId.isNotEmpty) {
        _listenToBanStatus();
      }
    });

    _startChatListener();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkUserDataAndShowDialog();
    });
  }

  void _showCancelConfirmation() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text(
          "تأكيد الإلغاء",
          style: TextStyle(color: Colors.white, fontFamily: 'Cairo'),
          textAlign: TextAlign.right,
        ),
        content: const Text(
          "هل أنت متأكد من رغبتك في إلغاء المشوار؟",
          style: TextStyle(color: Colors.white70, fontFamily: 'Cairo'),
          textAlign: TextAlign.right,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              "تراجع",
              style: TextStyle(color: Colors.grey, fontFamily: 'Cairo'),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _cancelOrder(); // تنفيذ الإلغاء
            },
            child: const Text(
              "نعم، إلغاء",
              style: TextStyle(color: Colors.redAccent, fontFamily: 'Cairo'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _startRecording() async {
    try {
      // التأكد إن العميل وافق على إذن المايك
      if (await audioRecorder.hasPermission()) {
        final directory = await getApplicationDocumentsDirectory();
        // تسمية الملف بوقته عشان ما يتكررش
        String filePath =
            '${directory.path}/zed_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';

        const config = RecordConfig(); // إعدادات التسجيل الافتراضية
        await audioRecorder.start(config, path: filePath);
        _recordingDuration = 0;
        _recordingTimer = Timer.periodic(const Duration(seconds: 1), (Timer t) {
          setState(() {
            _recordingDuration++;
          });
        });
        ("بدأ التسجيل في تطبيق بِـنْجـز: $filePath");
      }
    } catch (e) {
      ("خطأ أثناء بدء المايك: $e");
    }
  }

  Future<void> _stopAndSendRecording() async {
    try {
      // 1. وقف العداد فوراً وصفر الثواني
      _recordingTimer?.cancel();

      // 2. اقفل المايك وهات مسار الملف
      final path = await audioRecorder.stop();

      if (path != null) {
        setState(() {
          isRecording = false; // بنشيل شكل الريكورد من الشاشة
          isLocked = false;
          _recordingDuration = 0;
        });

        // 3. ابعت المسار لدالة الإرسال المركزية اللي بتفحص (النت، الموقع، والحظر)
        _sendMessage(audioPath: path);

        debugPrint("تم حفظ تسجيل بِـنْجـز في: $path");
      }
    } catch (e) {
      debugPrint("خطأ أثناء قفل المايك: $e");
      setState(() {
        isRecording = false;
        isLocked = false;
      });
    }
  }

  void _cancelRecording() async {
    try {
      // 1. بنوقف التسجيل باستخدام الاسم الصحيح (بدون _)
      // بنستخدم audioRecorder اللي إنت عرفته فوق
      if (await audioRecorder.isRecording()) {
        await audioRecorder.stop();
      }

      // 2. بنصفر العداد ونقفل الحالة
      _recordingTimer?.cancel();
      setState(() {
        _recordingDuration = 0;
        isRecording = false;
        isLocked = false;
      });

      dev.log(
        "تم إلغاء التسجيل ومسح الملف بنجاح",
      ); // استخدم dev.log اللي إنت عامل له import
    } catch (e) {
      dev.log("خطأ أثناء إلغاء التسجيل: $e");
    }
  }

  Future<void> _cancelOrder() async {
    try {
      var querySnapshot = await FirebaseFirestore.instance
          .collection('client_orders')
          .where('sessionId', isEqualTo: _currentSessionId)
          .get();

      if (querySnapshot.docs.isNotEmpty) {
        String docId = querySnapshot.docs.first.id;
        await FirebaseFirestore.instance
            .collection('client_orders')
            .doc(docId)
            .update({'status': 'canceled'});

        if (mounted) {
          setState(() {
            _isSearchingForDriver = false; // نخفي العدسة والزرار فوراً
          });
          _statusTimer?.cancel();

          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                "تم إلغاء المشوار بنجاح ❌",
                style: TextStyle(fontFamily: 'Cairo'),
              ),
            ),
          );
        }
      }
    } catch (e) {
      ("خطأ في الإلغاء: $e");
    }
  }

  void _checkUserDataAndShowDialog() async {
    var userDoc = await FirebaseFirestore.instance
        .collection('users')
        .doc(user?.uid)
        .get();
    String existingPref = userDoc.data()?['user_preference'] ?? "";

    // لو الخانة فاضية أو ممسوحة، نفتح الديالوج إجباري
    if (existingPref.isEmpty) {
      _showMandatoryDataDialog();
    }
  }

  Future<bool> _hasInternet() async {
    try {
      final result = await InternetAddress.lookup('google.com');
      return result.isNotEmpty && result[0].rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  void _showPricingDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A), // لون غامق احترافي
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(25),
          side: const BorderSide(color: Color(0xFF1E293B), width: 1),
        ),
        contentPadding: const EdgeInsets.all(20),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // أيقونة ترحيبية
              const CircleAvatar(
                radius: 30,
                backgroundColor: Color(0xFF1E293B),
                child: Icon(
                  Icons.info_outline,
                  color: Color(0xFF00B4D8),
                  size: 35,
                ),
              ),
              const SizedBox(height: 15),
              const Text(
                "دليل خدمات وأسعار بنجز ⚡",
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'Cairo',
                ),
              ),
              const Divider(color: Colors.white10, height: 30),

              // تنبيه تسجيل البيانات
              // تنبيه تسجيل البيانات
              const SizedBox(height: 15),

              // قائمة الأسعار
              // استبدل الـ _buildInfoCard القديم بهذا الجزء
              StreamBuilder<DocumentSnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('app_settings')
                    .doc('pricing_info')
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return const Text(
                      "حدث خطأ في تحميل الأسعار",
                      style: TextStyle(color: Colors.red),
                    );
                  }

                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(10.0),
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    );
                  }

                  if (snapshot.hasData && snapshot.data!.exists) {
                    // سحب النص من فيربيز، ولو مش موجود يحط نص افتراضي
                    String fees =
                        snapshot.data!.get('delivery_fees') ??
                        "لم يتم تحديد الأسعار بعد";

                    // بنرجع الكارد بتاعك الجميل بالبيانات الجديدة
                    return _buildInfoCard(
                      "تسعيرة التوصيل",
                      fees.replaceAll(
                        r'\n',
                        '\n',
                      ), // دي عشان لو كاتب \n في فيربيز تنزل سطر جديد فعلاً
                      Icons.local_shipping_outlined,
                      const Color(0xFF00B4D8),
                    );
                  }

                  return const Text(
                    "لا توجد بيانات حالياً",
                    style: TextStyle(color: Colors.white),
                  );
                },
              ),
              const SizedBox(height: 15),

              // نطاق الخدمة
              _buildInfoCard(
                "خدماتنا الشاملة",
                "• توصيل طلبات (أكل، سوبر ماركت، أغراض شخصية ).\n• حجز عيادات  ومشاوير خاصة.\n• شحن أوردرات المحلات ومبيعات الأونلاين.\nمن أي مكان لأي مكان داخل المدينة وضواحيها.",
                Icons.auto_awesome_motion_rounded,
                Colors.greenAccent,
              ),

              const SizedBox(height: 20),

              const Text(
                "نتمنى خدمتنا تنول رضاكم ❤️",
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey, fontSize: 13),
              ),

              const SizedBox(height: 15),

              // أزرار التواصل
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        // رقم التليفون بصيغة دولية بدون + أو أصفار في الأول
                        var whatsappUrl =
                            "https://wa.me/201556798005?text=${Uri.parse("السلام عليكم، محتاج مساعدة بخصوص تطبيق زِد")}";
                        if (await canLaunchUrl(Uri.parse(whatsappUrl))) {
                          await launchUrl(
                            Uri.parse(whatsappUrl),
                            mode: LaunchMode.externalApplication,
                          );
                          if (!mounted) return;
                        } else {
                          // لو الواتساب مش متطبب، افتح المتصفح أو طلع رسالة
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                "عفواً، تطبيق واتساب غير مثبت على جهازك",
                              ),
                            ),
                          );
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(
                          0xFF25D366,
                        ), // لون واتساب الأخضر الشهير
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(
                        Icons.chat_bubble_outline, // أيقونة شات تليق بالواتس
                        size: 18,
                        color: Colors.white,
                      ),
                      label: const Text(
                        "للشكاوى والاقتراحات",
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Colors.white24),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        "إغلاق",
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoCard(
    String title,
    String body,
    IconData icon,
    Color color, {
    Widget? action,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0x08FFFFFF),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        // حولناها لـ Column عشان الزرار يكون تحت الكلام
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      body,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (action != null) ...[
            const SizedBox(height: 10),
            action, // هنا هيظهر زرار "سجل الآن"
          ],
        ],
      ),
    );
  }

  void _addBotError(String errorMsg) {
    if (!mounted) return;
    setState(() {
      _messages.add({"text": errorMsg, "isMe": false});
      _isTyping = false;
    });
    _scrollToBottom();
  }

  void _listenToBanStatus() {
    _banSubscription?.cancel();
    _banSubscription = FirebaseFirestore.instance
        .collection('blacklist')
        .doc(_deviceId)
        .snapshots()
        .listen((snapshot) {
          if (snapshot.exists) {
            _showBanDialog();
          }
        });
  }

  void _showBanDialog() {
    if (!mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false, // ميعرفش يقفلها ويستخدم التطبيق
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          "تنبيه هـام 🚫",
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
        ),
        content: const Text(
          "تم حظر جهازك من الوصول إلى خدماتنا لسوء الاستخدام. إذا كنت تعتقد أن هذا خطأ، يرجى التواصل مع الإدارة.",
          textAlign: TextAlign.center,
        ),
        actions: [
          Center(
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                shape: const StadiumBorder(),
              ),
              onPressed: () {
                SystemNavigator.pop(); // يقفل التطبيق خالص
              },
              child: const Text("خروج", style: TextStyle(color: Colors.white)),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _setupFcmToken() async {
    FirebaseMessaging messaging = FirebaseMessaging.instance;

    // 1. طلب إذن الإشعارات (مهم جداً لأندرويد 13 فما فوق)
    NotificationSettings settings = await messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    if (settings.authorizationStatus == AuthorizationStatus.authorized) {
      // 2. جلب التوكن الخاص بالجهاز
      String? token = await messaging.getToken();

      if (token != null && user != null) {
        // 3. حفظ التوكن في Firestore تحت بيانات العميل
        await FirebaseFirestore.instance.collection('users').doc(user!.uid).set(
          {'fcmToken': token, 'lastTokenUpdate': FieldValue.serverTimestamp()},
          SetOptions(merge: true),
        );

        dev.log("FCM Token Saved: $token");
      }
    }
  }

  Future<void> _initDeviceId() async {
    _deviceId = await DeviceHelper.getDeviceId();
    dev.log(
      "Device ID Initialized: $_deviceId",
    ); // سطر جدعنة عشان تتأكد في الـ Debug
  }

  Future<String> checkLocationStatus() async {
    try {
      // 1. فحص هل الـ GPS مفتوح في إعدادات الموبايل؟
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return "gps_off";

      // 2. فحص صلاحيات الوصول للموقع
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) return "permission_denied";
      }

      if (permission == LocationPermission.deniedForever) {
        return "permission_forever_denied";
      }

      // 3. الحصول على إحداثيات العميل الحالية
      Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      // 4. حساب المسافة بين العميل وسنتر المنصورة
      double distance = Geolocator.distanceBetween(
        mansouraLat,
        mansouraLng,
        position.latitude,
        position.longitude,
      );

      // 5. مقارنة المسافة بالنطاق المسموح (allowedRadiusInMeters)
      if (distance <= allowedRadiusInMeters) {
        return "ok"; // العميل داخل النطاق وكله تمام
      } else {
        return "outside_range"; // العميل بره النطاق (أبعد من 10 كم مثلاً)
      }
    } catch (e) {
      return "error"; // لو حصل أي خطأ غير متوقع
    }
  }

  Future<Map<String, dynamic>> _getWorkSettings() async {
    try {
      // بنروح نجيب الإعدادات من كوليكشن إسمه app_settings
      var doc = await FirebaseFirestore.instance
          .collection('app_settings')
          .doc('work_status')
          .get();

      if (doc.exists) {
        return doc.data()!;
      }
    } catch (e) {
      debugPrint("خطأ في جلب المواعيد: $e");
    }
    // لو النت فصل أو الدوكيومنت مش موجود، بنحط قيم افتراضية عشان التطبيق ميهنجش
    return {
      "isOpen": true,
      "openHour": 8,
      "closeHour": 2,
      "closedMessage":
          "نحن خارج أوقات العمل الرسمية الآن. مواعيدنا من 8 صباحاً لـ 2 فجراً.",
    };
  }

  // --- دالة اختيار الصور المتعدلة للتوفير ---

  Widget _buildImagePreview() {
    if (_selectedFiles.isEmpty) return const SizedBox();

    return Container(
      height: 100,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: const BoxDecoration(color: Colors.white),

      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: _selectedFiles.length,
        itemBuilder: (context, index) {
          return Stack(
            children: [
              Container(
                margin: const EdgeInsets.only(right: 10),
                width: 80,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  image: DecorationImage(
                    image: FileImage(_selectedFiles[index]),
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              Positioned(
                top: 0,
                right: 10,
                child: GestureDetector(
                  onTap: () => setState(() => _selectedFiles.removeAt(index)),
                  child: const CircleAvatar(
                    radius: 10,
                    backgroundColor: Colors.red,
                    child: Icon(Icons.close, size: 12, color: Colors.white),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
  // دالة معالجة الصور وإرسالها لـ "بنجز"

 void _showMandatoryDataDialog({String? currentPreference}) {
    final TextEditingController prefController = TextEditingController(
      text: currentPreference,
    );
    final GlobalKey<FormState> formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        final screenSize = MediaQuery.of(context).size;
        bool isLoading = false; // متغير للتحكم في حالة التحميل

        return StatefulBuilder(
          builder: (context, setDialogState) {
            return PopScope(
              canPop: false, // منع الرجوع
              child: AlertDialog(
                backgroundColor: const Color(0xFF1A1A1A),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(25),
                ),
                insetPadding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 20,
                ),
                content: SizedBox(
                  width: screenSize.width * 0.9,
                  child: Form(
                    key: formKey,
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.person_pin_rounded,
                            color: Color(0xFF00B4D8),
                            size: 50,
                          ),
                          const SizedBox(height: 15),
                          const Text(
                            "سجل بياناتك للبدء ✍️",
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                              fontFamily: 'Cairo',
                            ),
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            "يجب إدخال الاسم، العنوان، ورقم الهاتف لكي يتمكن المندوب من التواصل بحضرتك",
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                              fontFamily: 'Cairo',
                            ),
                          ),
                          const SizedBox(height: 20),
                          TextFormField(
                            controller: prefController,
                            enabled: !isLoading, // تعطيل الكتابة أثناء التحميل
                            maxLines: null,
                            minLines: 3,
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                              color: Colors.white,
                              fontFamily: 'Cairo',
                            ),
                            keyboardType: TextInputType.multiline,
                            decoration: InputDecoration(
                              hintText: "اكتب اسمك وعنوانك باختصار ورقم تليفونك..",
                              hintStyle: const TextStyle(
                                color: Colors.white24,
                                fontSize: 13,
                              ),
                              filled: true,
                              fillColor: Colors.white.withValues(alpha: 0.05),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(15),
                                borderSide: BorderSide.none,
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(15),
                                borderSide: const BorderSide(
                                  color: Color(0xFF00B4D8),
                                ),
                              ),
                            ),
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return "من فضلك أدخل البيانات";
                              }
                              RegExp phoneRegex = RegExp(r'01[0125]\d{8}');
                              if (!phoneRegex.hasMatch(value)) {
                                return "رقم التليفون ناقص أو غير صحيح (11 رقم)";
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 20),
                          // زر الحفظ
                          SizedBox(
                            width: double.infinity,
                            height: 50,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFE63946),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                elevation: 5,
                              ),
                              onPressed: isLoading
                                  ? null
                                  : () async {
                                      if (formKey.currentState!.validate()) {
                                        // 1. تفعيل مؤشر التحميل فوراً
                                        setDialogState(() {
                                          isLoading = true;
                                        });

                                        try {
                                          // 2. فحص الإنترنت
                                          bool connected = await _hasInternet();
                                          if (!connected) {
                                            setDialogState(() {
                                              isLoading = false;
                                            });

                                            if (context.mounted) {
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                const SnackBar(
                                                  content: Text(
                                                    "مفيش إنترنت، اتأكد من الشبكة وحاول تاني 🌐",
                                                    style: TextStyle(fontFamily: 'Cairo'),
                                                  ),
                                                  backgroundColor: Colors.redAccent,
                                                  behavior: SnackBarBehavior.floating,
                                                ),
                                              );
                                            }
                                            return;
                                          }

                                          // 3. الحفظ في الفايربيز
                                          if (user != null) {
                                            await FirebaseFirestore.instance
                                                .collection('users')
                                                .doc(user!.uid)
                                                .set({
                                                  'user_preference': prefController.text.trim(),
                                                  'last_updated': FieldValue.serverTimestamp(),
                                                  'email': user!.email,
                                                }, SetOptions(merge: true));

                                            if (context.mounted) {
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                SnackBar(
                                                  backgroundColor: const Color(0xFF00B4D8),
                                                  behavior: SnackBarBehavior.floating,
                                                  margin: const EdgeInsets.symmetric(
                                                    horizontal: 20,
                                                    vertical: 15,
                                                  ),
                                                  shape: RoundedRectangleBorder(
                                                    borderRadius: BorderRadius.circular(20),
                                                  ),
                                                  duration: const Duration(seconds: 4),
                                                  content: const Row(
                                                    children: [
                                                      Icon(
                                                        Icons.celebration_rounded,
                                                        color: Colors.white,
                                                        size: 28,
                                                      ),
                                                      SizedBox(width: 12),
                                                      Expanded(
                                                        child: Text(
                                                          "تهانينا! تم حفظ بياناتك بنجاح..✨🚀",
                                                          style: TextStyle(
                                                            fontFamily: 'Cairo',
                                                            fontWeight: FontWeight.bold,
                                                            fontSize: 14,
                                                            color: Colors.white,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              );

                                              Navigator.pop(context);
                                            }
                                          }
                                        } catch (e) {
                                          setDialogState(() {
                                            isLoading = false;
                                          });

                                          if (context.mounted) {
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                  "حدث خطأ أثناء الحفظ، حاول مرة أخرى: $e",
                                                  style: const TextStyle(fontFamily: 'Cairo'),
                                                ),
                                                backgroundColor: Colors.redAccent,
                                              ),
                                            );
                                          }
                                        }
                                      }
                                    },
                              child: isLoading
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2.5,
                                      ),
                                    )
                                  : const Text(
                                      "حفظ والبدء الآن",
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  // دالة لمراقبة أي تغيير في Firestore وتحديث الشات فوراً
  void _startChatListener() {
    _chatSubscription?.cancel();
    _chatSubscription = FirebaseFirestore.instance
        .collection('conversations')
        .doc(user?.uid)
        .collection('user_sessions')
        .doc(_currentSessionId)
        .snapshots()
        .listen((snapshot) {
          if (snapshot.exists && snapshot.data() != null) {
            var data = snapshot.data()!;
            List<dynamic> dbMessages = data['messages'] ?? [];

            if (mounted) {
              setState(() {
                _messages = dbMessages.map((m) {
                  String content = m['content'] ?? "";
                  String? phone;
                  String? agentName;

                  if (m['role'] != 'user' &&
                      content.contains("تواصل مع المندوب")) {
                    // --- التعديل المطلوب هنا ---
                    // بمجرد أن يجد الكود رسالة المندوب، نغلق شاشة البحث فوراً
                    _isSearchingForDriver = false;
                    _isOrderFinalized = true;
                    _statusTimer?.cancel(); // إيقاف التايمر الخاص بكلمات البحث
                    // --------------------------

                    final regExpPhone = RegExp(r'(01[0125]\d{8})');
                    phone = regExpPhone.stringMatch(content);

                    final regExpName = RegExp(r'\[(.*?)\]');
                    var match = regExpName.firstMatch(content);
                    if (match != null) {
                      agentName = match.group(1);
                    }
                  }

                  return {
                    "text": content,
                    "isMe": m['role'] == 'user',
                    "phone": phone,
                    "agentName": agentName,
                  };
                }).toList();
                _isTyping = false;
              });
              _scrollToBottom();
            }
          }
        });
  }

  @override
  void dispose() {
    // 1. وقف التايمرات فوراً عشان ما يفضلوش شغالين في الرامات
    _recordingTimer?.cancel();
    _statusTimer?.cancel();

    // 2. قفل المسجل (المفتاح بتاع المايك)
    audioRecorder.dispose();

    // 3. الحاجات اللي كانت عندك أصلاً
    _chatSubscription?.cancel();
    _banSubscription?.cancel();
    _messageController.dispose();
    _scrollController.dispose();

    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeOutQuart,
        );
      }
    });
  }

  void _sendMessage({String? audioPath}) async {
    // أضفنا اختيار لاستقبال مسار الصوت
    if (_isTyping) return;

    String text = _messageController.text.trim();
    if (text.isEmpty && _selectedFiles.isEmpty && audioPath == null) return;
    // 1. فحص الإنترنت السريع جداً (قبل أي شيء)
    try {
      final result = await InternetAddress.lookup('google.com');
      if (result.isEmpty || result[0].rawAddress.isEmpty) {
        _addBotError("🌐 يافندم مفيش إنترنت، اتأكد من الشبكة وحاول تاني.");
        return;
      }
    } catch (_) {
      _addBotError("🌐 يافندم مفيش إنترنت، اتأكد من الشبكة وحاول تاني.");
      return;
    }

    // 2. تحديث الواجهة فوراً (العميل يشوف رسالته ظهرت والخانة فضيت في لحظة)
    List<File> imagesToSend = List.from(_selectedFiles);
    setState(() {
      _isTyping = true;
      _messageController.clear();
      if (imagesToSend.isNotEmpty) {
        _messages.add({
          "text": "📸 جاري رفع الصور ومراجعة طلبك...",
          "isMe": true,
        });
      } else {
        if (audioPath != null) {
          // لو العميل بعت صوت، بنعرض شكل "رسالة صوتية" في الشات
          _messages.add({"audioUrl": audioPath, "isMe": true, "type": "audio"});
        } else if (imagesToSend.isNotEmpty) {
          _messages.add({
            "text": "📸 جاري رفع الصور ومراجعة طلبك...",
            "isMe": true,
          });
        } else {
          _messages.add({"text": text, "isMe": true});
        }
      }
      _selectedFiles.clear();
    });

    _scrollToBottom();

    // 3. الفحوصات التقنية (تتم الآن في الخلفية والعميل شايف علامة التحميل)
    try {
      // فحص حظر الحساب
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user!.uid)
          .get();

      if (userDoc.exists && userDoc.data()?['isBlocked'] == true) {
        _addBotError("🚫 عفواً، تم حظر حسابك الشخصي لمخالفة الشروط.");
        return;
      }

      // فحص الحظر اللحظي (استخدمنا _deviceId الجاهز لتوفير الوقت)
      final blacklistDoc = await FirebaseFirestore.instance
          .collection('blacklist')
          .doc(_deviceId)
          .get();

      if (blacklistDoc.exists) {
        _addBotError(
          "🚫 عفواً، تم تقييد وصولك لخدماتنا بسبب مخالفة سياسات الاستخدام.",
        );
        return;
      }

      // فحص النطاق الجغرافي المطوّر (بديل الكود القديم)
      if (_cachedInsideMansoura != true) {
        String status = await checkLocationStatus();

        if (status == "gps_off") {
          _addBotError(
            "🌐 يافندم الـ GPS عندك مقفول، افتحه عشان بنجز يقدر يحدد مكانك ويخدمك.",
          );
          return;
        } else if (status == "permission_denied") {
          _addBotError(
            "📍 يافندم لازم توافق على إذن الموقع عشان نقدر نستلم طلبك.",
          );
          return;
        } else if (status == "permission_forever_denied") {
          _addBotError(
            "❌ إذن الموقع مرفوض نهائياً من إعدادات جهازك، يرجى تفعيله يدوياً لاستخدام بنجز.",
          );
          return;
        } else if (status == "error") {
          _addBotError(
            "⚠️ حصل مشكلة في تحديد موقعك، تأكد من إشارة الـ GPS وحاول تاني.",
          );
          return;
        } else {
          _cachedInsideMansoura = true;
        }
      }
      // فحص مواعيد العمل
      final settings = await _getWorkSettings();
      bool isOpenNow = settings['isOpen'] ?? true;
      int openH = settings['openHour'] ?? 8;
      int closeH = settings['closeHour'] ?? 2;
      String closedMsg =
          settings['closedMessage'] ?? "نحن خارج أوقات العمل الرسمية الآن.";

      final now = DateTime.now();
      final hour = now.hour;
      bool isWithinTime = (hour >= openH || hour < closeH);

      if (!isOpenNow || !isWithinTime) {
        _addBotError("🚫 $closedMsg");
        return;
      }

      // 4. فحص الردود التلقائية (قبل إرسال الطلب للسيرفر)
      if (imagesToSend.isEmpty && text.isNotEmpty) {
        final autoResponses = await FirebaseFirestore.instance
            .collection('auto_responses')
            .get();
        for (var doc in autoResponses.docs) {
          List keywords = doc.data()['keywords'] ?? [];
          String responseText = doc.data()['response'] ?? "";
          if (keywords.any(
            (k) => text.toLowerCase().contains(k.toString().toLowerCase()),
          )) {
            _addBotError(responseText);
            return;
          }
        }
      }

      // 5. إرسال الطلب الفعلي (ذكاء اصطناعي أو شات مباشر)

      // جلب حالة الجلسة الحالية من Firestore للتأكد 100%
      final sessionDoc = await FirebaseFirestore.instance
          .collection('conversations')
          .doc(user!.uid)
          .collection('user_sessions')
          .doc(_currentSessionId)
          .get();

      // التحقق: هل الأوردر اتقبل فعلاً؟ (نفحص المتغير المحلي + القيمة في الداتابيز)
      bool isOrderActuallyFinalized =
          _isOrderFinalized ||
          (sessionDoc.exists && sessionDoc.data()?['isOrderFinalized'] == true);

      if (isOrderActuallyFinalized) {
        // --- مسار الشات مع المندوب (تحديث Firestore فقط) ---
        // في هذا المسار، الرسالة تذهب للداتابيز، والـ Function (onUserChatMessage) هتبعت إشعار للمندوب
        await FirebaseFirestore.instance
            .collection('conversations')
            .doc(user!.uid)
            .collection('user_sessions')
            .doc(_currentSessionId)
            .update({
              'messages': FieldValue.arrayUnion([
                {'role': 'user', 'content': text, 'timestamp': DateTime.now()},
              ]),
              'lastUpdate': FieldValue.serverTimestamp(),
              'isDriverTyping': false, // تصفير حالة الكتابة احتياطياً
            });

        // تحديث الحالة المحلية للتأكيد
        if (!_isOrderFinalized) {
          setState(() => _isOrderFinalized = true);
        }
      } else {
        List<String> base64Images = [];
        for (var file in imagesToSend) {
          base64Images.add(base64Encode(await file.readAsBytes()));
        }
        LocationSettings locationSettings = const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter:
              100, // اختياري: المسافة بالمتر اللي عندها يتم تحديث الموقع
        );

        Position position = await Geolocator.getCurrentPosition(
          locationSettings: locationSettings,
        );
        String? base64Audio;
        if (audioPath != null) {
          base64Audio = base64Encode(await File(audioPath).readAsBytes());
        }
        final result = await FirebaseFunctions.instance
            .httpsCallable('zedChat')
            .call({
              "userId": user!.uid,
              "deviceId": _deviceId,
              "sessionId": _currentSessionId,
              "images": base64Images,
              "message": text,
              "audio": base64Audio,
              "lat": position.latitude,
              "lng": position.longitude,
            })
            .timeout(const Duration(seconds: 45));

        if (result.data != null) {
          if (result.data['status'] == 'error') {
            throw Exception(result.data['uiMessage'] ?? "Server Error");
          }

          if (result.data['hasJson'] == true) {
            // 1. ثبت إن الأوردر خلص بس من غير ما تظهر شاشة البحث لسه
            setState(() {
              _isOrderFinalized = true;
            });

            // 2. الانتظار 5 ثواني قبل تفعيل شاشة البحث والتايمر
            Future.delayed(const Duration(seconds: 5), () {
              if (mounted) {
                _statusTimer?.cancel();
                _statusIndex = 0;

                setState(() {
                  _isSearchingForDriver =
                      true; // الشاشة تظهر هنا بعد الـ 5 ثواني
                  _searchStatusText = _searchMessages[_statusIndex];
                });

                // 3. ابدأ التايمر بتاع تغيير الكلمات (كل 10 ثواني)
                _statusTimer = Timer.periodic(const Duration(seconds: 8), (
                  timer,
                ) {
                  if (mounted && _isSearchingForDriver) {
                    setState(() {
                      _statusIndex =
                          (_statusIndex + 1) % _searchMessages.length;
                      _searchStatusText = _searchMessages[_statusIndex];
                    });
                  } else {
                    timer.cancel();
                  }
                });
              }
            });
          }
        }
      }
    } on TimeoutException catch (_) {
      _addBotError(
        "⚠️ الشبكة ضعيفة والرد اتأخر، ممكن تتأكد من النت وتجرب تاني؟",
      );
    } catch (e) {
      dev.log("Error: $e");
      _addBotError("❌ حصل مشكلة في الاتصال، حاول مرة تانية كمان شوية.");
    } finally {
      // نوقف علامة التحميل ونمسح الخانة
      if (mounted) {
        setState(() {
          _isTyping = false;
        });
      }
      _scrollToBottom();
    }
  }

  void _loadOldSession(String sessionId, List<dynamic> oldMessages) {
    setState(() {
      _currentSessionId = sessionId;
    });
    _startChatListener(); // تفعيل المراقب للجلسة القديمة
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false, // بنقفل الرجوع المباشر عشان نتحكم فيه
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final now = DateTime.now();
        if (_lastPressedAt == null ||
            now.difference(_lastPressedAt!) > const Duration(seconds: 2)) {
          _lastPressedAt = now;

          // 👇 التعديل هنا: بنمسح أي سناك بار قديم عشان الجديد يظهر فوراً
          ScaffoldMessenger.of(context).clearSnackBars();

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text(
                "إضغط مرة أخرى للرجوع  ", // خليها واضحة للزبون هيرجع فين
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'Cairo'),
              ),
              backgroundColor: const Color(0xFF1E293B),
              duration: const Duration(seconds: 2),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              width: 250,
            ),
          );
        } else {
          // 👇 التعديل هنا: تأمين الـ context قبل الرجوع
          if (context.mounted) {
            Navigator.pop(context);
          }
        }
      },
      child: Scaffold(
        key: _scaffoldKey,
        // شيلنا اللون الأزرق السادة وخلينا الـ Scaffold شفاف عشان يبان التدرج اللي تحت
        backgroundColor: const Color(0xFF00B4D8),
        appBar: AppBar(
          elevation: 0,
          // تغيير الشفافية إلى اللون الفيروزي
          backgroundColor: const Color(0xFF00B4D8),
          centerTitle: false,
          automaticallyImplyLeading: false,
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(2),
                decoration: const BoxDecoration(
                  color: Colors
                      .white, // جعلنا الخلفية بيضاء لتبرز الأيقونة على الفيروزي
                  shape: BoxShape.circle,
                ),
                child: const CircleAvatar(
                  radius: 16,
                  backgroundImage: AssetImage('assets/icon.jpg'),
                ),
              ),
              const SizedBox(width: 12),
              const Text(
                'بِـنْجـز - طلباتك في الانجاز',
                style: TextStyle(
                  color: Color.fromARGB(
                    255,
                    10,
                    10,
                    10,
                  ), // تغيير النص للأبيض ليظهر بوضوح على الفيروزي
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(
                Icons.add_comment_rounded,
                color: Color.fromARGB(
                  255,
                  23,
                  97,
                  5,
                ), // تغيير لون الأيقونة للأبيض
                size: 24,
              ),
              onPressed: () {
                setState(() {
                  _isOrderFinalized = false;
                  _currentSessionId = const Uuid().v4();
                  _messages = [];
                });
                _startChatListener();
              },
            ),
            IconButton(
              icon: const Icon(
                Icons.history_rounded,
                color: Colors.white, // تغيير لون الأيقونة للأبيض
                size: 26,
              ),
              onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
            ),
            const SizedBox(width: 8),
          ],
        ),
        endDrawer: _buildDrawer(),
        body: Container(
          // هنا سحر التدرج من الفيروزي للابيض من فوق لتحت
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFF00B4D8), // لون فيروزي (Cyan) مريح
                Colors.white, // متدرج للابيض تحت
              ],
            ),
          ),
          child: Stack(
            children: [
              // --- الطبقة 1: العلامة المائية (تحت خالص) ---
              Center(
                child: Opacity(
                  opacity: 0.05,
                  child: ClipOval(
                    child: Image.asset(
                      'assets/icon.jpg',
                      width: MediaQuery.of(context).size.width * 0.7,
                      height: MediaQuery.of(context).size.width * 0.7,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),

              // --- الطبقة 2: الشات والمدخلات ---
              Column(
                children: [
                  Expanded(
                    child: _messages.length <= 1
                        ? _buildProfessionalGuide()
                        : ListView.builder(
                            controller: _scrollController,
                            padding: const EdgeInsets.all(16),
                            itemCount: _messages.length,
                            itemBuilder: (context, index) =>
                                _buildAdvancedChatBubble(_messages[index]),
                          ),
                  ),
                  if (_isTyping) _buildTypingIndicator(),
                  _buildImagePreview(),
                  _buildModernInput(),
                ],
              ),

              // --- الطبقة 3: شاشة البحث عن مندوب (فوق الكل) ---
              if (_isSearchingForDriver)
                Positioned.fill(
                  child: Container(
                    // هنخليها برضه فيروزي مريح متناسق مع الخلفية والكتابة جواها سمرا
                    color: const Color(0xFF00B4D8).withValues(alpha: 0.95),
                    child: SafeArea(
                      // عشان نضمن المحتوى ميتداراش في النوتش
                      child: Column(
                        children: [
                          const Spacer(
                            flex: 2,
                          ), // 2. التعديل الثاني: بيزق المحتوى للنص
                          // الجزء اللي فيه اللوتي والنص
                          Lottie.asset(
                            'assets/searching.json',
                            // 1. كبرنا العرض لـ 95% من الشاشة عشان تاخد راحتها
                            width: MediaQuery.of(context).size.width * 0.95,

                            // 2. استخدمنا BoxFit.contain للتأكد إنها واضحة ومحافظة على أبعادها
                            // لو حسيت إنها لسه صغيرة، جرب BoxFit.fill بس دي ممكن تمط الصورة
                            fit: BoxFit.contain,

                            // 3. إضافة اختيارية: بتسرع الرندر عشان تظهر بوضوح وسلاسة أكتر
                            renderCache: RenderCache.raster,
                          ),
                          const SizedBox(height: 30),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 40),
                            child: AnimatedSwitcher(
                              duration: const Duration(
                                milliseconds: 800,
                              ), // سرعة التحول بين الجمل
                              transitionBuilder:
                                  (Widget child, Animation<double> animation) {
                                    return FadeTransition(
                                      opacity: animation,
                                      child: ScaleTransition(
                                        // التغيير هنا: بنبدأ من 0.9 مش من 0
                                        scale:
                                            Tween<double>(
                                              begin: 0.9,
                                              end: 1.0,
                                            ).animate(
                                              CurvedAnimation(
                                                parent: animation,
                                                curve: Curves
                                                    .easeOutBack, // حركة فيها مرونة خفيفة في الآخر
                                              ),
                                            ),
                                        child: child,
                                      ),
                                    );
                                  },
                              child: Text(
                                _searchStatusText,
                                key: ValueKey<int>(_statusIndex),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors
                                      .black, // الكتابة بقت أسمر عشان تبان على الفيروزي
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: 'Cairo',
                                ),
                              ),
                            ),
                          ),

                          const Spacer(
                            flex: 3,
                          ), // 3. التعديل الثالث: بيزق الزرار لتحت خالص
                          // زرار الإلغاء
                          // زرار الإلغاء (أحمر، صغير، وفي الجنب)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 10,
                            ),
                            child: Align(
                              alignment: Alignment
                                  .centerRight, // بيخليه محذوف لليمين (ممكن تغيرها لـ centerLeft لو تحب)
                              child: InkWell(
                                onTap: () => _showCancelConfirmation(),
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    // أحمر خفيف (شفاف شوية) مع حدود حمراء عشان ميبقاش "صارخ" أوي
                                    color: Colors.redAccent.withValues(
                                      alpha: 0.1,
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: Colors.redAccent.withValues(
                                        alpha: 0.5,
                                      ),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize
                                        .min, // بياخد مساحة المحتوى بس
                                    children: [
                                      Icon(
                                        Icons.close_rounded,
                                        color: Colors.redAccent,
                                        size: 14, // أيقونة صغيرة
                                      ),
                                      SizedBox(width: 4),
                                      Text(
                                        "إلغاء المشوار",
                                        style: TextStyle(
                                          color: Colors.redAccent,
                                          fontSize: 12, // خط صغير
                                          fontFamily: 'Cairo',
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAdvancedChatBubble(Map<String, dynamic> msg) {
    bool isMe = msg['isMe'] ?? false;

    // فحص نوع المحتوى عشان نعرف هنعرض إيه
    bool hasText = msg['text'] != null && msg['text'].toString().isNotEmpty;
    bool hasImages =
        msg['images'] != null && (msg['images'] as List).isNotEmpty;
    bool isAudio = msg['type'] == 'audio' || msg['audioUrl'] != null;

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: isMe
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.symmetric(vertical: 6),
            padding: const EdgeInsets.all(
              12,
            ), // قللنا الـ padding شوية عشان الصور
            constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.75,
            ),
            decoration: BoxDecoration(
              color: isMe ? const Color(0xFFE63946) : const Color(0xFF1E293B),
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(20),
                topRight: const Radius.circular(20),
                bottomLeft: Radius.circular(isMe ? 20 : 4),
                bottomRight: Radius.circular(isMe ? 4 : 20),
              ),
              border: isMe ? null : Border.all(color: Colors.white10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. لو فيه صور.. اعرضها الأول
                if (hasImages)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8.0),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: (msg['images'] as List).map((img) {
                          return Image.file(
                            File(img is String ? img : img.path),
                            width: 80,
                            height: 80,
                            fit: BoxFit.cover,
                          );
                        }).toList(),
                      ),
                    ),
                  ),

                // 2. لو ريكورد صوتي.. اعرض شكل التسجيل مع زرار التشغيل
                if (isAudio)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.play_circle_fill,
                          color: Colors.white,
                          size: 32,
                        ),
                        onPressed: () async {
                          final player = AudioPlayer();
                          // بنشغل الملف من المسار اللي اتسجل فيه (audioUrl)
                          await player.play(DeviceFileSource(msg['audioUrl']));
                        },
                      ),
                      const SizedBox(width: 4),
                      const Text(
                        "تسجيل صوتي",
                        style: TextStyle(
                          color: Colors.white,
                          fontFamily: 'Cairo',
                        ),
                      ),
                    ],
                  ),

                // 3. لو فيه نص.. اعرضه (سواء مع الصور أو لوحده)
                if (hasText && !isAudio)
                  Text(
                    msg['text'],
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      height: 1.4,
                      fontFamily: 'Cairo',
                    ),
                  ),
              ],
            ),
          ),

          // زرار الاتصال لو موجود (زي ما هو)
          if (msg['phone'] != null)
            _buildCallButton(msg['phone'], msg['agentName'], _messages),
        ],
      ),
    );
  }

  Widget _buildProfessionalGuide() {
    // LayoutBuilder بيساعدنا نعرف مقاسات الشاشة المتاحة
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          // التنفس في الـ Scroll بيخلي التجربة أحسن
          physics: const BouncingScrollPhysics(),
          child: Container(
            // نحدد أقل طول للكونتينر عشان الـ Spacer يشتغل لو الشاشة كبيرة
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Column(
              mainAxisSize:
                  MainAxisSize.min, // عشان الكولوم مياخدش مساحة أكبر من محتواه
              children: [
                // 1. الجزء العلوي (الأنيميشن والزرار)
                TweenAnimationBuilder(
                  duration: const Duration(milliseconds: 1500),
                  curve: Curves.easeOutCubic,
                  tween: Tween<double>(begin: 0, end: 1),
                  builder: (context, double value, child) {
                    return Opacity(
                      opacity: value,
                      child: Transform.translate(
                        offset: Offset(0, 20 * (1 - value)),
                        child: child,
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.only(
                      top: 20,
                      right: 20,
                      left: 20,
                    ),
                    child: Row(
                      children: [
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextButton.icon(
                            onPressed: () => _showPricingDialog(),
                            style: TextButton.styleFrom(
                              backgroundColor: Colors.white10,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding: const EdgeInsets.symmetric(
                                vertical: 12,
                              ), // زودت الـ padding شوية للمس
                            ),
                            icon: const Icon(
                              Icons.sell_outlined,
                              color: Color.fromARGB(255, 224, 188, 68),
                              size: 18,
                            ),
                            label: const Text(
                              "الخدمات والأسعار",
                              style: TextStyle(
                                color: Color.fromARGB(255, 17, 17, 17),
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(
                  height: 40,
                ), // استبدلت الـ Spacer بمسافة ثابتة أو مرنة
                // 2. رسالة الترحيب
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 25),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ShaderMask(
                            shaderCallback: (bounds) => const LinearGradient(
                              begin: Alignment.centerRight,
                              end: Alignment.centerLeft,
                              colors: [
                                Color(0xFFE63946),
                                Color.fromARGB(255, 73, 61, 121),
                              ],
                            ).createShader(bounds),
                            child: Text(
                              "أهلاً يا ${user?.displayName?.split(' ')[0] ?? 'يا فندم'}",
                              style: const TextStyle(
                                fontSize:
                                    28, // صغرت الخط سنة عشان الشاشات الصغيرة
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Text("👋", style: TextStyle(fontSize: 28)),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        "معاك بِـنْجـز لخدمات التوصيل.. تسعدنا خدمتك،  ! ✨🚀",
                        style: TextStyle(
                          fontSize: 15,
                          color: Color.fromARGB(179, 15, 15, 15),
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 30),

                const SizedBox(height: 20), // مساحة أمان في الآخر عشان السكرول
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTypingIndicator() {
    return Padding(
      padding: const EdgeInsets.only(left: 20, bottom: 15, top: 5),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Row(
          children: [
            const Text(
              " جاري الرد",
              style: TextStyle(
                fontSize: 12,
                color: Color.fromARGB(255, 12, 12, 12),
              ),
            ),
            const SizedBox(width: 8),
            const TypingIndicator(),
          ],
        ),
      ),
    );
  }

  Widget _buildCallButton(
    String? phone,
    String? agentName,
    List<dynamic> messages,
  ) {
    if (phone == null) return const SizedBox();

    // 1. فحص هل الأوردر تسلم؟ (لو الرسائل فيها جملة التسليم، نخفي الأزرار)
    bool isOrderDelivered = messages.any((msg) {
      String content = msg['content'] ?? "";
      return content.contains("تم تسليم طلبك بنجاح");
    });

    if (isOrderDelivered) return const SizedBox();

    // 2. لو متمش التسليم، نعرض الأزرار (اتصال + تتبع)
    return Padding(
      padding: const EdgeInsets.only(top: 5, bottom: 10),
      child: Column(
        children: [
          // زرار الاتصال
          InkWell(
            onTap: () async {
              final uri = Uri(scheme: 'tel', path: phone);
              if (await canLaunchUrl(uri)) await launchUrl(uri);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.green.withAlpha(25),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.green.withAlpha(70)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.phone, size: 16, color: Colors.green),
                  const SizedBox(width: 8),
                  Text(
                    agentName != null
                        ? 'اتصل بـ $agentName: $phone'
                        : 'اتصل بالمندوب: $phone',
                    style: const TextStyle(
                      color: Colors.green,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 8),

          // زرار التتبع
          ElevatedButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => TrackingMapScreen(agentId: phone),
                ),
              );
            },
            icon: const Icon(Icons.location_on),
            label: const Text("تتبع المندوب على الخريطة"),
          ),
        ],
      ),
    );
  }

  Widget _buildModernInput() {
    // تعريف متغير لسهولة الاستخدام
    bool isBlocked = _isSearchingForDriver;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      child: SafeArea(
        child: Row(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(25),
                  border: Border.all(
                    color: isRecording
                        ? Colors.red.withValues(alpha: 0.5) // التعديل هنا
                        : const Color(
                            0xFF00B4D8,
                          ).withValues(alpha: isBlocked ? 0.1 : 0.4),
                    width: 0.5,
                  ),
                ),
                // هنا "السحر": لو بيسجل اظهر العداد، لو مش بيسجل اظهر الـ TextField
                child: isRecording
                    ? Row(
                        children: [
                          IconButton(
                            icon: const Icon(
                              Icons.delete_outline,
                              color: Colors.redAccent,
                              size: 22,
                            ),
                            onPressed: () {
                              HapticFeedback.vibrate(); // هزّة خفيفة للتأكيد
                              _cancelRecording(); // نداء دالة المسح اللي عملناها
                            },
                          ),
                          const SizedBox(width: 5),
                          // نقطة حمراء بتنور وتطفي (ممكن تعملها أنيميشن بعدين)
                          const Icon(Icons.circle, color: Colors.red, size: 10),
                          const SizedBox(width: 10),
                          // العداد بالثواني
                          Text(
                            "${(_recordingDuration ~/ 60).toString().padLeft(2, '0')}:${(_recordingDuration % 60).toString().padLeft(2, '0')}",
                            style: const TextStyle(
                              color: Colors.red,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(width: 15),
                          const Text(
                            "جاري التسجيل...",
                            style: TextStyle(
                              color: Colors.black54,
                              fontSize: 14,
                            ),
                          ),
                          const Spacer(),
                          // كلمة "اسحب للإلغاء" لو لسه ما قفلش التسجيل
                          if (!isLocked)
                            const Text(
                              "< اسحب للإلغاء",
                              style: TextStyle(
                                color: Colors.black38,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      )
                    : TextField(
                        controller: _messageController,
                        enabled: !isBlocked,
                        style: const TextStyle(
                          color: Colors.black,
                          fontSize: 15,
                        ),
                        cursorColor: const Color(0xFF00B4D8),
                        maxLines: 4,
                        minLines: 3,
                        keyboardType: TextInputType.multiline,
                        decoration: InputDecoration(
                          hintText: _isSearchingForDriver
                              ? 'جاري البحث عن مندوب...'
                              : 'اكتب  طلبك  كاملا هنا.. مثلا : عاوز ابعت طلب لعنوان كذا أو عاوز كذا من مكان كذا ',
                          hintStyle: const TextStyle(
                            color: Colors.black45,
                            fontSize: 14,
                          ),
                          border: InputBorder.none,
                        ),
                        onChanged: (v) => setState(() {}),
                      ),
              ),
            ),
            const SizedBox(width: 12),

            GestureDetector(
              onTap: () {
                if (!isBlocked && _messageController.text.isEmpty) {
                  if (!isRecording) {
                    // لو مكنش بيسجل.. ابدأ تسجيل وخليه "مقفول" فوراً
                    HapticFeedback.heavyImpact();
                    setState(() {
                      isRecording = true;
                      isLocked = true; // دي أهم حتة: كأنك سحبت لفوق بالظبط
                    });
                    _startRecording();
                  } else if (isLocked) {
                    // لو هو أصلاً في حالة القفل ودوست تاني.. يبقى بتبعت
                    HapticFeedback.lightImpact();
                    setState(() {
                      isRecording = false;
                      isLocked = false;
                    });
                    _stopAndSendRecording();
                  }
                } else if (_messageController.text.isNotEmpty) {
                  _sendMessage(); // لو في نص ابعته عادي
                }
              },

              // 2. لو المستخدم فضل ضاغط وسحب عشان يلغي (اختياري)
              onLongPressMoveUpdate: (details) {
                if (isRecording && details.localOffsetFromOrigin.dx < -100) {
                  HapticFeedback.vibrate();
                  setState(() {
                    isRecording = false;
                    isLocked = false;
                  });
                  _cancelRecording(); // دالة الإلغاء
                }
              },

              child: AnimatedScale(
                scale: isRecording ? 1.2 : 1.0,
                duration: const Duration(milliseconds: 200),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isBlocked
                        ? Colors.grey.shade400
                        : (isRecording ? Colors.red : const Color(0xFF00B4D8)),
                    boxShadow: [
                      if (isRecording)
                        BoxShadow(
                          color: Colors.red.withValues(alpha: 0.4),
                          blurRadius: 20,
                          spreadRadius: 2,
                        ),
                    ],
                  ),
                  child: CircleAvatar(
                    radius: 26,
                    backgroundColor: Colors.transparent,
                    child: Icon(
                      // لو بيسجل (وهو أكيد مقفول دلوقتي) اظهر أيقونة الإرسال
                      (isRecording || _messageController.text.isNotEmpty)
                          ? Icons.send_rounded
                          : Icons.mic_none_rounded,
                      color: isBlocked ? Colors.white24 : Colors.white,
                      size: 24,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDrawer() {
    return Drawer(
      backgroundColor: Colors.white,
      child: Column(
        children: [
          // 1. هيدر يدوي احترافي (Manual Header) - يغطي منطقة الساعة والنوتش بالكامل
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 60, 20, 30),
            decoration: BoxDecoration(
              color: Colors.transparent,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  const Color(0xFF00B4D8), // فيروزي من فوق
                  Colors.white, // متدرج للابيض تحت
                ],
              ),
              border: const Border(
                bottom: BorderSide(
                  color: Color.fromARGB(26, 14, 13, 13),
                  width: 0.5,
                ),
              ),
            ),
            child: Row(
              children: [
                // دائرة البروفايل اللبنية المنورة
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    color: Color(0xFF00B4D8),
                    shape: BoxShape.circle,
                  ),
                  child: CircleAvatar(
                    radius: 30,
                    backgroundColor: Colors.grey.shade100,
                    child: const Icon(
                      Icons.person_rounded,
                      color: Color.fromARGB(255, 19, 18, 18),
                      size: 35,
                    ),
                  ),
                ),
                const SizedBox(width: 15),
                // بيانات العميل بتنسيق فخم
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        user?.displayName ?? "طلباتك أوامر",
                        style: const TextStyle(
                          color: Colors.black,
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        user?.email ?? "ahmedmo1992m@gmail.com",
                        style: const TextStyle(
                          color: Colors.black54,
                          fontSize: 11,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // 2. قائمة المحادثات والأزرار
          Expanded(
            child: Container(
              color: Colors.white,
              child: SingleChildScrollView(
                // <-- أضف هذا السطر لفتح باب التمرير
                physics: const BouncingScrollPhysics(),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 15, 16, 10),
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              const Color(0xFF00B4D8).withValues(alpha: 0.15),
                              const Color(0xFF00B4D8).withValues(alpha: 0.05),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(
                            color: const Color(
                              0xFF00B4D8,
                            ).withValues(alpha: 0.3),
                            width: 1,
                          ),
                        ),
                        child: ListTile(
                          onTap: () async {
                            // 1. نقفل القائمة الجانبية (Drawer) أولاً
                            Navigator.pop(context);

                            // 2. إظهار علامة تحميل (Loading Indicator)
                            showDialog(
                              context: context,
                              barrierDismissible:
                                  false, // ميتفلش غير لما الداتا تيجي
                              builder: (context) => const Center(
                                child: CircularProgressIndicator(
                                  color: Color(0xFF00B4D8),
                                ),
                              ),
                            );

                            try {
                              // 3. جلب البيانات من Firebase
                              final userDoc = await FirebaseFirestore.instance
                                  .collection('users')
                                  .doc(FirebaseAuth.instance.currentUser!.uid)
                                  .get();

                              String? currentPref = userDoc
                                  .data()?['user_preference'];

                              // 4. نقفل علامة التحميل بعد ما الداتا جت
                              if (context.mounted) Navigator.pop(context);

                              // 5. نفتح الديالوج الأصلي ونبعتله البيانات
                              _showMandatoryDataDialog(
                                currentPreference: currentPref,
                              );
                            } catch (e) {
                              // في حالة حدوث خطأ (مثلاً مفيش نت)
                              if (context.mounted) {
                                Navigator.pop(context);
                              } // قفل علامة التحميل
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    "عذراً، تعذر جلب البيانات ,تأكد من الشبكة: $e",
                                  ),
                                ),
                              );
                            }
                          },
                          leading: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFF00B4D8,
                              ).withValues(alpha: 0.2),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.settings_suggest_rounded,
                              color: Color(0xFF00B4D8),
                            ),
                          ),
                          title: const Text(
                            "تعديل بياناتي",
                            style: TextStyle(
                              color: Color.fromARGB(255, 12, 12, 12),
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          subtitle: const Text(
                            "الاسم، العنوان، الموبايل",
                            style: TextStyle(
                              color: Colors.black54,
                              fontSize: 11,
                            ),
                          ),
                          trailing: const Icon(
                            Icons.arrow_forward_ios_rounded,
                            color: Colors.black26,
                            size: 14,
                          ),
                        ),
                      ),
                    ),
                    // المحادثات الأخيرة
                    Column(
                      // <-- بدون Expanded
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
                          child: Text(
                            "المحادثات الأخيرة",
                            style: TextStyle(
                              color: const Color(0xFF00B4D8),
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ),
                        // نداء الليستة مباشرة بدون Expanded
                        _buildHistoryList(),
                      ], // قفلة الـ children بتاعة الـ Column
                    ), // قفلة الـ Column
                    const Divider(color: Colors.black12, height: 1),
                    _buildDrawerAction(
                      Icons.delete_sweep_rounded,
                      "مسح السجل",
                      Colors.redAccent,
                      () async {
                        await _deleteAllSessions();
                        if (mounted) Navigator.pop(context);
                      },
                    ),

                    _buildDrawerAction(
                      Icons.privacy_tip_outlined,
                      "سياسات وخصوصية ",
                      Colors.black87,
                      () {
                        Navigator.pop(context);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const PrivacyPolicyPage(),
                          ),
                        );
                      },
                    ),

                    const Divider(color: Colors.black12, height: 1),

                    // زر تسجيل الخروج
                    const SizedBox(height: 60),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // دالة مساعدة لبناء أزرار الدرج بشكل موحد وشيك
  Widget _buildDrawerAction(
    IconData icon,
    String title,
    Color color,
    VoidCallback onTap,
  ) {
    return ListTile(
      leading: Icon(icon, color: color, size: 22),
      title: Text(
        title,
        style: const TextStyle(
          color: Color.fromARGB(255, 2, 2, 2),
          fontSize: 14,
        ),
      ),
      onTap: onTap,
      dense: true,
    );
  }

  Widget _buildHistoryList() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('conversations')
          .doc(user?.uid)
          .collection('user_sessions')
          .orderBy('lastUpdate', descending: true)
          // شيلنا الـ limit عشان نقدر نشوف الزيادة ونمسحها
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final docs = snapshot.data!.docs;

        // 🔥 الجزء السحري للمسح التلقائي:
        if (docs.length > 5) {
          // بنقول لـ فلاتر: "لما تخلص رسم الشاشة، امسح الزيادة في صمت"
          Future.microtask(() => _deleteExtraSessions(docs.sublist(5)));
        }
        if (docs.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(16.0),
            child: Text(
              "مفيش محادثات سابقة",
              style: TextStyle(color: Colors.black54),
            ),
          );
        }

        // هنعرض الـ 5 بس عشان شكل الـ UI
        final displayList = docs.length > 5 ? docs.sublist(0, 5) : docs;

        return ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: displayList.length,
          itemBuilder: (context, index) {
            var data = displayList[index].data() as Map<String, dynamic>;
            return ListTile(
              leading: const Icon(
                Icons.chat_bubble_outline,
                size: 20,
                color: Color.fromARGB(255, 6, 102, 121),
              ),
              title: Text(
                data['title'] ?? "محادثة قديمة",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  color: Colors
                      .black87, // قلبناه أسمر شيك عشان ينطق                  fontWeight: FontWeight.w500,
                ),
              ),
              trailing: IconButton(
                icon: const Icon(
                  Icons.delete_outline,
                  color: Colors.red,
                  size: 20,
                ),
                onPressed: () => _deleteSession(displayList[index].id),
              ),
              onTap: () =>
                  _loadOldSession(displayList[index].id, data['messages']),
            );
          },
        );
      },
    );
  }

  // 🛠️ دالة المسح التلقائي للزيادة
  Future<void> _deleteExtraSessions(
    List<QueryDocumentSnapshot> extraDocs,
  ) async {
    try {
      WriteBatch batch = FirebaseFirestore.instance.batch();
      for (var doc in extraDocs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
      ("تم تنظيف الجلسات الزائدة بنجاح ✅");
    } catch (e) {
      ("خطأ أثناء تنظيف الجلسات: $e");
      // هنا مش محتاج تضايق المستخدم بـ SnackBar لأن دي عملية خلفية
    }
  }

  Future<void> _deleteAllSessions() async {
    final sessionsRef = FirebaseFirestore.instance
        .collection('conversations')
        .doc(user?.uid)
        .collection('user_sessions');

    try {
      // 1. هات كل الدوكيومنتس مرة واحدة
      final sessionDocs = await sessionsRef.get();

      if (sessionDocs.docs.isEmpty) return;

      // 2. افتح "Batch" عشان نمسح الكل في طلقة واحدة
      WriteBatch batch = FirebaseFirestore.instance.batch();

      for (var doc in sessionDocs.docs) {
        batch.delete(doc.reference);
      }

      // 3. نفذ العملية
      await batch.commit();

      // 4. حدث الواجهة وصفر الرسايل
      setState(() {
        _currentSessionId = const Uuid().v4();
        _messages = [];
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("تم تنظيف كل المحادثات بنجاح 🧹")),
        );
      }
    } catch (e) {
      ("Error deleting sessions: $e");
    }
  }

  Future<void> _deleteSession(String sessionId) async {
    await FirebaseFirestore.instance
        .collection('conversations')
        .doc(user?.uid)
        .collection('user_sessions')
        .doc(sessionId)
        .delete();
  }
}

class TypingIndicator extends StatefulWidget {
  const TypingIndicator({super.key});
  @override
  State<TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<TypingIndicator>
    with TickerProviderStateMixin {
  late List<AnimationController> _controllers;
  late List<Animation<double>> _animations;

  @override
  void initState() {
    super.initState();
    _controllers = List.generate(
      3,
      (index) => AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 600),
      )..repeat(reverse: true),
    );
    _animations = _controllers
        .map(
          (controller) => Tween<double>(begin: 0, end: -8.0).animate(
            CurvedAnimation(parent: controller, curve: Curves.easeInOut),
          ),
        )
        .toList();
    for (int i = 0; i < _controllers.length; i++) {
      Future.delayed(Duration(milliseconds: i * 200), () {
        if (mounted) _controllers[i].forward();
      });
    }
  }

  @override
  void dispose() {
    for (var controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(
        3,
        (index) => AnimatedBuilder(
          animation: _animations[index],
          builder: (context, child) => Container(
            margin: const EdgeInsets.symmetric(horizontal: 2),
            transform: Matrix4.translationValues(
              0,
              _animations[index].value,
              0,
            ),
            // الكود الجديد الاحترافي
            child: CircleAvatar(
              radius: 3,
              backgroundColor: Colors.white.withValues(alpha: 128),
            ),
          ),
        ),
      ),
    );
  }
}
