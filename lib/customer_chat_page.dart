// ignore_for_file: use_build_context_synchronously
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:async';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'dart:developer' as dev;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:uuid/uuid.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'login_screen.dart';
import 'dart:convert';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:zed_delivery/privacy_policy_page.dart';
import 'package:flutter_tts/flutter_tts.dart' as flutter_tts;
import 'package:geolocator/geolocator.dart';
import 'package:zed_delivery/device_helper.dart';
import 'package:flutter/services.dart';

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

const double mansouraLat = 31.0364;
const double mansouraLng = 31.3807;
const double allowedRadiusInMeters = 10000; // 10 كم

class _ChatPageState extends State<ChatPage> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final user = FirebaseAuth.instance.currentUser;
  late flutter_tts.FlutterTts _flutterTts;
  String _currentSessionId = const Uuid().v4();
  List<Map<String, dynamic>> _messages = [];
  final List<File> _selectedFiles = [];
  StreamSubscription? _chatSubscription;
  StreamSubscription? _banSubscription;
  late stt.SpeechToText _speech;
  bool _isListening = false;
  bool _isTyping = false;
  bool? _cachedInsideMansoura;
  String _deviceId = "";
  @override
  @override
  void initState() {
    super.initState();
    _flutterTts = flutter_tts.FlutterTts();
    _speech = stt.SpeechToText();
    _initDeviceId().then((_) {
      if (_deviceId.isNotEmpty) {
        _listenToBanStatus();
      }
    });

    _startChatListener();
    _speakWelcome();

    _messages.add({
      "text":
          "أهلاً بيك يا ${user?.displayName?.split(' ')[0] ?? 'يا فندم'}، معاك بِـنْجـز في خدمتك.. طلباتك إيه ؟ 😊",
      "isMe": false,
    });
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

  Future<void> _initDeviceId() async {
    _deviceId = await DeviceHelper.getDeviceId();
    dev.log(
      "Device ID Initialized: $_deviceId",
    ); // سطر جدعنة عشان تتأكد في الـ Debug
  }

  Future<bool> isUserInsideMansoura() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return false;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return false;
    }

    if (permission == LocationPermission.deniedForever) return false;

    Position position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    );

    double distance = Geolocator.distanceBetween(
      mansouraLat,
      mansouraLng,
      position.latitude,
      position.longitude,
    );

    return distance <= allowedRadiusInMeters;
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

  Future<void> _speakWelcome() async {
    // إعدادات الصوت البشري المريح
    await _flutterTts.setLanguage("ar-EG"); // لهجة مصرية
    await _flutterTts.setSpeechRate(0.45); // سرعة هادية (بشرية)
    await _flutterTts.setPitch(1.0); // نبرة طبيعية
    await _flutterTts.setVolume(1.0);

    String name = user?.displayName?.split(' ')[0] ?? 'يا فندم';
    await _flutterTts.speak("أهلن بيك يا $name في زِد.");
  }

  final ImagePicker _picker = ImagePicker();

  // --- دالة اختيار الصور المتعدلة للتوفير ---
  Future<void> _pickImages(ImageSource source) async {
    if (source == ImageSource.gallery) {
      // تعديل التوفير: إضافة maxWidth و maxHeight و imageQuality
      final List<XFile> images = await _picker.pickMultiImage(
        imageQuality: 50, // جودة 50% كافية جداً للذكاء الاصطناعي
        maxWidth: 800, // عرض 800 بكسل بيوفر كتير في التوكنز
        maxHeight: 800,
      );
      if (images.isNotEmpty) {
        setState(() => _selectedFiles.addAll(images.map((e) => File(e.path))));
      }
    } else {
      final XFile? photo = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 50,
        maxWidth: 800,
        maxHeight: 800,
      );
      if (photo != null) {
        setState(() => _selectedFiles.add(File(photo.path)));
      }
    }
  }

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
  // دالة معالجة الصور وإرسالها لـ "بِـنْجـز"

  void _showPickImageOptions() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt, color: Colors.blueAccent),
              title: const Text('تصوير فاتورة بالكاميرا'),
              onTap: () {
                Navigator.pop(context);
                _pickImages(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.photo_library,
                color: Colors.blueAccent,
              ),
              title: const Text('اختيار صور من الاستوديو'),
              onTap: () {
                Navigator.pop(context);
                _pickImages(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  // دالة إظهار نافذة تعديل البيانات
  void _showEditPreferencesDialog() async {
    final TextEditingController prefController = TextEditingController();

    // جلب البيانات الحالية لو موجودة عشان تظهر للعميل وهو بيعدل
    var userDoc = await FirebaseFirestore.instance
        .collection('users')
        .doc(user?.uid)
        .get();
    if (userDoc.exists) {
      prefController.text = userDoc.data()?['user_preference'] ?? "";
    }

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          "تعديل بياناتي للـ AI",
          textAlign: TextAlign.right,
          style: TextStyle(
            color: Colors.blueAccent,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              "اكتب هنا (اسمك، عنوانك، تليفونك، ) عشان بِـنْجـز يحفظهم وميسألكش عليهم كل مرة.",
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 13, color: Colors.grey),
            ),
            const SizedBox(height: 15),
            TextField(
              controller: prefController,
              maxLines: 5,
              textAlign: TextAlign.right,
              decoration: InputDecoration(
                hintText:
                    "مثلاً: أنا أحمد، عنواني المشاية عمارة 10، ورقمي 010...",
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
                filled: true,
                fillColor: Colors.grey[100],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("إلغاء"),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blueAccent,
              shape: StadiumBorder(),
            ),
            onPressed: () async {
              if (user != null) {
                await FirebaseFirestore.instance
                    .collection('users')
                    .doc(user!.uid)
                    .set({
                      'user_preference': prefController.text.trim(),
                      'last_updated': FieldValue.serverTimestamp(),
                      'email': user!.email,
                    }, SetOptions(merge: true));
                if (!mounted) return;
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      "تم حفظ بياناتك بنجاح.. بِـنْجـز بقى عارفك دلوقتي!",
                    ),
                  ),
                );
              }
            },
            child: const Text(
              "حفظ البيانات",
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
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
                  String? agentName; // متغير جديد للاسم

                  if (m['role'] != 'user' &&
                      content.contains("تواصل مع المندوب")) {
                    // 1. استخراج الرقم
                    final regExpPhone = RegExp(r'(01[0125]\d{8})');
                    phone = regExpPhone.stringMatch(content);

                    // 2. استخراج الاسم (اللي بين القوسين [])
                    final regExpName = RegExp(r'\[(.*?)\]');
                    var match = regExpName.firstMatch(content);
                    if (match != null) {
                      agentName = match.group(1); // ده هيطلع "أحمد" مثلاً
                    }
                  }

                  return {
                    "text": content,
                    "isMe": m['role'] == 'user',
                    "phone": phone,
                    "agentName": agentName, // ضفنا الاسم هنا
                  };
                }).toList();
                _isTyping = false; // نوقف مؤشر الكتابة أول ما الرد يوصل
              });
              _scrollToBottom();
            }
          }
        });
  }

  @override
  void dispose() {
    _chatSubscription?.cancel();
    _banSubscription?.cancel(); // ضيف السطر ده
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

  void _listen() async {
    if (!_isListening) {
      bool available = await _speech.initialize(
        onStatus: (val) => dev.log('Status: $val'),
        onError: (val) => dev.log('Error: $val'),
      );
      if (available) {
        setState(() => _isListening = true);
        _speech.listen(
          onResult: (val) => setState(() {
            _messageController.text = val.recognizedWords;
            if (val.finalResult) {
              _isListening = false;
              Future.delayed(
                const Duration(milliseconds: 500),
                () => _sendMessage(),
              );
            }
          }),
        );
      }
    } else {
      setState(() => _isListening = false);
      _speech.stop();
    }
  }

  void _sendMessage() async {
    if (_isTyping) return;

    String text = _messageController.text.trim();
    if (text.isEmpty && _selectedFiles.isEmpty) return;

    setState(() {
      _isTyping = true;
    });

    String currentDeviceId = ""; // تعريف المتغير خارج الـ try لاستخدامه تحت

    try {
      currentDeviceId = await DeviceHelper.getDeviceId();

      // فحص حظر الحساب
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user!.uid)
          .get();

      if (userDoc.exists && userDoc.data()?['isBlocked'] == true) {
        setState(() {
          _messages.add({
            "text": "🚫 عفواً، تم حظر حسابك الشخصي لمخالفة الشروط.",
            "isMe": false,
          });
          _isTyping = false;
        });
        _scrollToBottom();
        _messageController.clear();
        return;
      }

      // فحص الحظر اللحظي
      final blacklistDoc = await FirebaseFirestore.instance
          .collection('blacklist')
          .doc(currentDeviceId)
          .get();

      if (blacklistDoc.exists) {
        setState(() {
          _messages.add({
            "text":
                "🚫 عفواً، تم تقييد وصولك لخدماتنا بسبب مخالفة سياسات الاستخدام.",
            "isMe": false,
          });
          _isTyping = false;
        });
        _scrollToBottom();
        _messageController.clear();
        return;
      }

      // فحص النطاق الجغرافي
      _cachedInsideMansoura ??= await isUserInsideMansoura();
      if (_cachedInsideMansoura == false) {
        setState(() {
          _messages.add({
            "text":
                "🚫 معلش يافندم احنا اسفين الخدمه متاحه بس داخل المنصورة والقرى المجاوره . انت حاليا خارج النطاق تعالى المنصوره واحنا تحت أمرك",
            "isMe": false,
          });
          _isTyping = false;
        });
        _scrollToBottom();
        _messageController.clear();
        return;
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
        setState(() {
          _messages.add({"text": "🚫 $closedMsg", "isMe": false});
          _isTyping = false;
        });
        _scrollToBottom();
        _messageController.clear();
        return;
      }
    } catch (e) {
      dev.log("Error in initial checks: $e");
      setState(() => _isTyping = false);
      return;
    }

    // تجهيز الصور والرسالة
    List<File> imagesToSend = List.from(_selectedFiles);

    setState(() {
      _isTyping = true;
      if (imagesToSend.isNotEmpty) {
        _messages.add({
          "text": "📸 جاري رفع الصور ومراجعة طلبك...",
          "isMe": true,
        });
      } else {
        _messages.add({"text": text, "isMe": true});
      }
      _selectedFiles.clear();
    });

    _messageController.clear();
    _scrollToBottom();

    // 1. فحص الردود التلقائية أولاً
    if (imagesToSend.isEmpty && text.isNotEmpty) {
      try {
        final autoResponses = await FirebaseFirestore.instance
            .collection('auto_responses')
            .get();
        for (var doc in autoResponses.docs) {
          List keywords = doc.data()['keywords'] ?? [];
          String responseText = doc.data()['response'] ?? "";
          if (keywords.any(
            (k) => text.toLowerCase().contains(k.toString().toLowerCase()),
          )) {
            setState(() {
              _messages.add({"text": responseText, "isMe": false});
              _isTyping = false;
            });
            _scrollToBottom();
            return;
          }
        }
      } catch (e) {
        dev.log("AutoResponse Error: $e");
      }
    }

    // 2. إرسال الطلب لـ Cloud Functions
    try {
      List<String> base64Images = [];
      for (var file in imagesToSend) {
        base64Images.add(base64Encode(await file.readAsBytes()));
      }

      final result = await FirebaseFunctions.instance
          .httpsCallable('zedChat')
          .call({
            "userId": user!.uid,
            "deviceId": currentDeviceId,
            "sessionId": _currentSessionId,
            "images": base64Images,
            "message": text.isEmpty ? "حلل هذه الصور" : text,
          })
          .timeout(const Duration(seconds: 45));

      if (result.data != null && result.data['status'] == 'error') {
        throw Exception(result.data['uiMessage'] ?? "Server Error");
      }
    } on TimeoutException catch (_) {
      setState(() {
        _isTyping = false;
        _messages.add({
          "text": "⚠️ الشبكة ضعيفة والرد اتأخر، ممكن تتأكد من النت وتجرب تاني؟",
          "isMe": false,
        });
      });
    } catch (e) {
      dev.log("Error: $e");
      setState(() {
        _isTyping = false;
        _messages.add({
          "text": "❌ حصل مشكلة في الاتصال، حاول مرة تانية كمان شوية.",
          "isMe": false,
        });
      });
    } finally {
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted && _isTyping) setState(() => _isTyping = false);
      });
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

  DateTime? _lastBackPressTime;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;

        final now = DateTime.now();

        if (_lastBackPressTime == null ||
            now.difference(_lastBackPressTime!) > const Duration(seconds: 2)) {
          _lastBackPressTime = now;

          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                "اضغط مرة تانية للخروج من بِـنْجـز",
                textAlign: TextAlign.center,
              ),
              duration: Duration(seconds: 2),
              behavior: SnackBarBehavior.floating,
            ),
          );
        } else {
          await SystemNavigator.pop();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFF),
        appBar: AppBar(
          elevation: 0,
          backgroundColor: Colors.white,
          iconTheme: const IconThemeData(color: Colors.blueAccent),
          automaticallyImplyLeading: false,
          title: const Text(
            'زد - طلباتك أوامر',
            style: TextStyle(
              color: Colors.black87,
              fontWeight: FontWeight.bold,
            ),
          ),
          actions: [
            // زرار محادثة جديدة
            IconButton(
              tooltip: "محادثة جديدة",
              icon: const Icon(
                Icons.post_add_rounded,
                color: Colors.blueAccent,
                size: 28,
              ),
              onPressed: () {
                // تنبيه بسيط قبل ما يبدأ جلسة جديدة عشان ميروحش عليه الشات الحالي
                showDialog(
                  context: context,
                  builder: (context) => AlertDialog(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    title: const Text(
                      'بدء محادثة جديدة؟',
                      textAlign: TextAlign.right,
                    ),
                    content: const Text(
                      'المحادثة الحالية هتتحفظ في التاريخ وتقدر ترجع لها أي وقت.',
                      textAlign: TextAlign.right,
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('إلغاء'),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.blueAccent,
                          shape: const StadiumBorder(),
                        ),
                        onPressed: () {
                          Navigator.pop(context);
                          setState(() {
                            _currentSessionId = const Uuid()
                                .v4(); // توليد ID جديد تماماً
                            _messages = [
                              {
                                "text":
                                    "بدأنا محادثة جديدة يا فندم.. اتفضل اؤمرني. 😊",
                                "isMe": false,
                              },
                            ];
                          });
                          _startChatListener(); // نبدأ نراقب الجلسة الجديدة
                        },
                        child: const Text(
                          'تأكيد',
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),

            // زرار التاريخ (History)
            Builder(
              builder: (context) => IconButton(
                tooltip: "التاريخ",
                icon: const Icon(Icons.history_rounded, color: Colors.black54),
                onPressed: () => Scaffold.of(context).openEndDrawer(),
              ),
            ),
            const SizedBox(width: 8), // مسافة بسيطة من الطرف
          ],
        ),
        endDrawer: _buildDrawer(),
        body: Column(
          children: [
            Expanded(
              child: SelectionArea(
                child: ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 20,
                  ),
                  itemCount: _messages.length,
                  itemBuilder: (context, index) =>
                      _buildChatBubble(_messages[index]),
                ),
              ),
            ),
            if (_isTyping) _buildTypingIndicator(),
            _buildImagePreview(), // <--- ضيفه هنا
            _buildMessageInput(),
          ],
        ),
      ),
    );
  }

  Widget _buildChatBubble(Map<String, dynamic> msg) {
    bool isMe = msg['isMe'];
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: isMe
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.75,
            ),
            decoration: BoxDecoration(
              color: isMe ? Colors.blueAccent : Colors.white,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(20),
                topRight: const Radius.circular(20),
                bottomLeft: Radius.circular(isMe ? 20 : 4),
                bottomRight: Radius.circular(isMe ? 4 : 20),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha((0.04 * 255).round()),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Text(
              msg['text'],
              style: TextStyle(
                color: isMe ? Colors.white : Colors.black87,
                fontSize: 15,
                height: 1.4,
              ),
            ),
          ),
          if (msg['phone'] != null)
            _buildCallButton(msg['phone'], msg['agentName']),
        ],
      ),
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
              "زد بيكتب",
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(width: 8),
            const TypingIndicator(),
          ],
        ),
      ),
    );
  }

  Widget _buildCallButton(String? phone, String? agentName) {
    if (phone == null) return const SizedBox(); // لو مفيش رقم ميعرضش حاجة

    return Padding(
      padding: const EdgeInsets.only(top: 5, bottom: 10),
      child: InkWell(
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
                // هنا بنعرض الاسم لو موجود، لو مش موجود بنعرض الرقم بس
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
    );
  }

  Widget _buildMessageInput() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      child: SafeArea(
        child: Row(
          children: [
            // استبدلIconButton بتاع الكاميرا بده:
            _isTyping && _messageController.text.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.blueAccent,
                      ),
                    ),
                  )
                : IconButton(
                    icon: const Icon(
                      Icons.camera_alt,
                      color: Colors.blueAccent,
                    ),
                    onPressed: _isTyping
                        ? null
                        : _showPickImageOptions, // غيرنا دي من _pickImageAndSend لـ _showPickImageOptions
                  ),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F2F5),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: TextField(
                  controller: _messageController,
                  enabled: !_isTyping,
                  onChanged: (v) => setState(() {}),
                  minLines: 1, // أقل عدد سطور (سطر واحد)
                  maxLines:
                      5, // أقصى عدد سطور توصل له الخانة قبل ما تعمل سكرول داخلي
                  keyboardType: TextInputType.multiline, // عشان يدعم كذا سطر
                  decoration: const InputDecoration(
                    hintText: 'اطلب أي توصيل من زد...',
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(
                      vertical: 10,
                    ), // تظبيط المسافات
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            GestureDetector(
              onTap: _isTyping
                  ? null // تعطيل الزرار وقت التحميل عشان ميبعتش مرتين
                  : (_messageController.text.isNotEmpty ||
                        _selectedFiles.isNotEmpty)
                  ? _sendMessage
                  : _listen,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                height: 50,
                width: 50,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: _isTyping
                        ? [Colors.grey, Colors.blueGrey] // لون باهت وقت التحميل
                        : _isListening
                        ? [Colors.red, Colors.orange]
                        : (_messageController.text.isEmpty &&
                              _selectedFiles.isEmpty)
                        ? [Colors.blueGrey, Colors.grey]
                        : [Colors.blueAccent, Colors.blue],
                  ),
                ),
                child: _isTyping
                    ? const Padding(
                        padding: EdgeInsets.all(12.0),
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      ) // شكل اللودينج جوه الزرار
                    : Icon(
                        (_messageController.text.isEmpty &&
                                _selectedFiles.isEmpty)
                            ? (_isListening ? Icons.stop : Icons.mic)
                            : Icons.send,
                        color: Colors.white,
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
      child: SafeArea(
        child: Column(
          children: [
            // 1. رأس القائمة (Header) ثابت فوق
            UserAccountsDrawerHeader(
              accountName: Text(
                user?.displayName ?? "عميل زد المميز",
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              accountEmail: Text(user?.email ?? "لا يوجد إيميل مسجل"),
              currentAccountPicture: const CircleAvatar(
                backgroundColor: Colors.white,
                child: Icon(Icons.person, color: Colors.blueAccent, size: 40),
              ),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.blueAccent, Colors.lightBlue],
                ),
              ),
            ),

            // 2. الجزء القابل للسكرول (باقي الأزرار والمحادثات)
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: Column(
                  children: [
                    const Divider(),

                    const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          "المحادثات الأخيرة (امسحها لتوفير المساحة)",
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.grey,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),

                    _buildHistoryList(),
                  ],
                ),
              ),
            ),

            // 3. الجزء اللي تحت (ثابت ومرفوع عن زرار الرجوع)
            const Divider(),
            ListTile(
              leading: const Icon(Icons.delete_sweep, color: Colors.red),
              title: const Text(
                'مسح كل المحادثات',
                style: TextStyle(color: Colors.red, fontSize: 13),
              ),
              onTap: () async {
                await _deleteAllSessions();
                if (!mounted) return;
                Navigator.pop(context);
              },
            ),
            const Divider(),

            ListTile(
              leading: const Icon(
                Icons.settings_suggest,
                color: Colors.blueAccent,
              ),
              title: const Text('تعديل بياناتي (الاسم، العنوان)'),
              onTap: () {
                Navigator.pop(context);
                _showEditPreferencesDialog();
              },
            ),
            const Divider(),

            // --- باقي الأزرار المساعدة ---
            ListTile(
              leading: const Icon(Icons.support_agent, color: Colors.green),
              title: const Text('كلم خدمة العملاء'),
              onTap: () async {
                final uri = Uri.parse("https://wa.me/201556798005");
                if (await canLaunchUrl(uri)) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.privacy_tip_outlined,
                color: Colors.grey,
              ),
              title: const Text('سياسات وخصوصية زد'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const PrivacyPolicyPage(),
                  ),
                );
              },
            ),
            Padding(
              padding: const EdgeInsets.only(
                bottom: 25.0,
              ), // رفعة محترمة عشان زرار الرجوع
              child: ListTile(
                leading: const Icon(Icons.logout, color: Colors.redAccent),
                title: const Text(
                  'تسجيل الخروج',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                onTap: () async {
                  await FirebaseAuth.instance.signOut();
                  if (!mounted) return;
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                    (route) => false,
                  );
                },
              ),
            ),
          ],
        ),
      ),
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
          // هناخد كل الدوكيومنتس اللي بعد رقم 5 ونمسحها من السيرفر
          _deleteExtraSessions(docs.sublist(5));
        }

        if (docs.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(16.0),
            child: Text("مفيش محادثات سابقة"),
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
              leading: const Icon(Icons.chat_bubble_outline, size: 20),
              title: Text(
                data['title'] ?? "محادثة قديمة",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13),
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
    WriteBatch batch = FirebaseFirestore.instance.batch();
    for (var doc in extraDocs) {
      batch.delete(doc.reference);
    }
    await batch.commit();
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
            child: CircleAvatar(
              radius: 3,
              backgroundColor: Colors.blueAccent.withAlpha(150),
            ),
          ),
        ),
      ),
    );
  }
}
