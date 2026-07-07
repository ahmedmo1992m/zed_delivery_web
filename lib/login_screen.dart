import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:flutter_tts/flutter_tts.dart'; // مكتبة الصوت
import 'dart:async';
import 'package:device_info_plus/device_info_plus.dart';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _visible = false;
  final FlutterTts _flutterTts = FlutterTts();

  @override
  void initState() {
    super.initState();
    _setupTts(); // تجهيز محرك الصوت

    // تشغيل الأنميشن والصوت بعد نص ثانية من فتح الصفحة
    Future.delayed(const Duration(milliseconds: 500), () {
      if (mounted) {
        setState(() => _visible = true);
        _speakWelcome();
      }
    });
  }

  Future<String> getDeviceId() async {
    final deviceInfo = DeviceInfoPlugin();

    if (Platform.isAndroid) {
      final androidInfo = await deviceInfo.androidInfo;
      return androidInfo.id; // ثابت لكل جهاز
    } else if (Platform.isIOS) {
      final iosInfo = await deviceInfo.iosInfo;
      return iosInfo.identifierForVendor ?? "unknown_ios";
    } else {
      return "unknown_device";
    }
  }

  Future<void> _setupTts() async {
    await _flutterTts.setLanguage("ar-EG");

    await _flutterTts.setSpeechRate(0.5);

    await _flutterTts.setPitch(1.0);

    await _flutterTts.setVolume(1.0);
  }

  // زد بيتكلم
  Future<void> _speakWelcome() async {
    await _flutterTts.speak("أَهْلَنْ بيك في زِد. 'طلباتكْ .أوامرْ'");
  }

  Future<void> signInWithGoogle(BuildContext context) async {
    try {
      final GoogleSignInAccount? googleUser = await GoogleSignIn().signIn();
      final GoogleSignInAuthentication? googleAuth =
          await googleUser?.authentication;

      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth?.accessToken,
        idToken: googleAuth?.idToken,
      );

      await FirebaseAuth.instance.signInWithCredential(credential);

      // 👇 التعديل جوه دالة signInWithGoogle بعد الـ signIn وقبل الـ Navigate
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      // 🔴 1️⃣ فحص الحظر من خلال كولكشن الـ blacklist (الجديد) والـ users
      final deviceId = await getDeviceId();

      // فحص هل الجهاز ده "متصنف" في القائمة السوداء
      final blacklistCheck = await FirebaseFirestore.instance
          .collection('blacklist')
          .doc(deviceId)
          .get();

      // فحص هل الحساب ده نفسه محظور
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();

      // لو الجهاز في البلاك ليست OR الحساب محظور
      if (blacklistCheck.exists ||
          (userDoc.exists && userDoc.data()?['isBlocked'] == true)) {
        await FirebaseAuth.instance.signOut();
        if (!context.mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "عذراً، هذا الجهاز (أو الحساب) محظور نهائياً من استخدام بِـنْجـز 🚫",
            ),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      // 🟢 2️⃣ لو الدنيا تمام، سجل البيانات أو حدثها
      await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
        "email": user.email,
        "name": user.displayName,
        "deviceId": deviceId, // تسجيل التوكين بتاع الجهاز
        "lastLogin": FieldValue.serverTimestamp(),
        "isBlocked": false,
      }, SetOptions(merge: true));
      if (!context.mounted) return;

      Navigator.pushReplacementNamed(context, '/chat');
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("حصلت مشكلة في الدخول يا فندم: $e")),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white, // خلفية بيضاء عشان اللوجو يظهر بوضوح
      body: Center(
        child: SingleChildScrollView(
          // عشان لو الموبايل صغير الكلام ميضربش
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 30),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // 1. لوجو التطبيق
                Hero(
                  tag: 'logo',
                  child: Image.asset('assets/logo.png', height: 180),
                ),

                const SizedBox(height: 30),

                // 2. الجزء اللي بيظهر بالأنميشن (الرسائل والزرار)
                AnimatedOpacity(
                  opacity: _visible ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 1000),
                  child: AnimatedPadding(
                    duration: const Duration(milliseconds: 1000),
                    padding: EdgeInsets.only(top: _visible ? 0 : 40),
                    child: Column(
                      children: [
                        // رسالة الترحيب الرئيسية
                        const Text(
                          "أهلاً بيك في عالم السرعة ⚡",
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                          ),
                        ),

                        const SizedBox(height: 15),

                        // النص التسويقي الاحترافي
                        RichText(
                          textAlign: TextAlign.center,
                          text: const TextSpan(
                            style: TextStyle(
                              fontSize: 17,
                              color: Colors.grey,
                              height: 1.5,
                              fontFamily: 'Cairo', // لو مستخدم خط كايرو
                            ),
                            children: [
                              TextSpan(
                                text:
                                    "ابعت أوردراتك، خلص مشاويرك، ودلع عملائك..\n",
                              ),
                              TextSpan(
                                text: "كل ده في مكان واحد مع ",
                                style: TextStyle(fontWeight: FontWeight.w400),
                              ),
                              TextSpan(
                                text: "زِد ✨",
                                style: TextStyle(
                                  color: Color(
                                    0xFF1976D2,
                                  ), // لون البراند الأزرق
                                  fontWeight: FontWeight.bold,
                                  fontSize: 20,
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 60),

                        // 3. زرار تسجيل الدخول بجوجل بتصميم مودرن
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            icon: const Icon(Icons.g_mobiledata, size: 35),
                            label: const Text(
                              "دخول سريع بواسطة جوجل",
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            onPressed: () => signInWithGoogle(context),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(
                                0xFFF1F5F9,
                              ), // لون فاتح شيك
                              foregroundColor: Colors.black87,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15),
                                side: const BorderSide(color: Colors.black12),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 15),
                            ),
                          ),
                        ),

                        const SizedBox(height: 25),

                        // جملة ختامية هادية
                        const Text(
                          "بضغطة واحدة، بِـنْجـز هيقوم بالواجب 🤝",
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.blueGrey,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                    ),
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
