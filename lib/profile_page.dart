// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import './previous_orders_page.dart';
import './mandoob_login_page.dart';
import 'package:url_launcher/url_launcher.dart';
import 'privacy_policy_page.dart';
import 'package:zed/pages/client_auth_screen.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _auth = FirebaseAuth.instance;
  final _firestore = FirebaseFirestore.instance;

  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  int clientPoints = 0; // النقاط المتوفرة للعميل

  // 📱 متغير رقم واتساب الدعم المجلوب من فيربيس
  String whatsappNumber = '201556798005';

  User? get user => _auth.currentUser;
  bool _loading = false;

  // ألوان الهوية البصرية الموحدة
  static const Color primaryOrange = Color(0xFFFF6600);
  static const Color darkNavy = Color(0xFF1A1F2C);
  static const Color bgLight = Color(0xFFF8FAFC);

  @override
  void initState() {
    super.initState();
    _loadUserData();
    _loadAppConfig();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  // 📡 جلب إعدادات التطبيق ورقم الواتساب من settings/app_config
  Future<void> _loadAppConfig() async {
    try {
      final doc = await _firestore
          .collection('settings')
          .doc('app_config')
          .get();

      if (doc.exists && doc.data() != null) {
        final data = doc.data()!;
        final fetchedWhatsapp = data['delivery_whatsapp'] ?? '201556798005';
        setState(() {
          whatsappNumber = fetchedWhatsapp.toString();
        });
      }
    } catch (e) {
      debugPrint('Error loading app config: $e');
    }
  }

  Future<void> _loadUserData() async {
    if (user == null) return;

    try {
      final doc = await _firestore.collection('clients').doc(user!.uid).get();
      if (doc.exists) {
        final data = doc.data() ?? {};
        _nameController.text = data['name']?.toString() ?? '';
        _phoneController.text = data['phone']?.toString() ?? '';
        _addressController.text = data['address']?.toString() ?? '';
        clientPoints = data['points'] != null
            ? int.tryParse(data['points'].toString()) ?? 0
            : 0;
        setState(() {});
      }
    } catch (e) {
      debugPrint("خطأ في تحميل البيانات: $e");
    }
  }

  Future<void> _saveUserData() async {
    if (user == null) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _loading = true);

    try {
      await _firestore.collection('clients').doc(user!.uid).set({
        'name': _nameController.text.trim().isEmpty
            ? "غير متوفر"
            : _nameController.text.trim(),
        'phone': _phoneController.text.trim(),
        'address': _addressController.text.trim(),
        'email': user?.email ?? "غير متوفر",
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("تم حفظ التعديلات بنجاح"),
          backgroundColor: primaryOrange,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("خطأ في الحفظ: $e")));
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isLoggedIn', false);
    await prefs.remove('userType');
    await FirebaseAuth.instance.signOut();

    if (context.mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const ClientAuthScreen()),
        (route) => false,
      );
    }
  }

  Future<void> _openWhatsAppSupport() async {
    final message = Uri.encodeComponent('انا عميل بنجز ومحتاج مساعده');
    final whatsappSchemeUrl =
        'whatsapp://send?phone=$whatsappNumber&text=$message';
    final Uri whatsappUri = Uri.parse(whatsappSchemeUrl);

    if (await canLaunchUrl(whatsappUri)) {
      await launchUrl(whatsappUri, mode: LaunchMode.externalApplication);
    } else {
      final Uri fallbackUri = Uri.parse(
        'https://wa.me/$whatsappNumber?text=$message',
      );
      if (await canLaunchUrl(fallbackUri)) {
        await launchUrl(fallbackUri, mode: LaunchMode.externalApplication);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('الرجاء التأكد من تثبيت تطبيق واتساب.')),
        );
      }
    }
  }

  // 🌟 عنصر النقاط المصغر داخل كارت معلومات الحساب
  Widget _buildPointsWidget() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: darkNavy,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: primaryOrange.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.stars_rounded,
              color: primaryOrange,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'إنجازاتك ونقاط الولاء 🎁',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'رصيد النقاط المتاح',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: primaryOrange,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '$clientPoints نقطة',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 📝 تنسيق موحد لكل حقول الإدخال
  InputDecoration _buildInputDecoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(color: Colors.grey.shade600, fontSize: 14),
      prefixIcon: Icon(icon, color: primaryOrange, size: 22),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade200),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: primaryOrange, width: 1.8),
      ),
      filled: true,
      fillColor: Colors.grey.shade50,
    );
  }

  // 📌 عناوين الأقسام داخل الكروت
  Widget _buildCardHeader(String title, IconData icon, Color color) {
    return Row(
      children: [
        Icon(icon, color: color, size: 22),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: darkNavy,
          ),
        ),
      ],
    );
  }

  // 🔲 كروت الإجراءات والأزرار الفرعية
  Widget _buildActionTile({
    required String title,
    required IconData icon,
    required Color iconColor,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: iconColor, size: 22),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14,
            color: darkNavy,
          ),
        ),
        trailing: const Icon(
          Icons.arrow_forward_ios_rounded,
          size: 15,
          color: Colors.grey,
        ),
        onTap: onTap,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgLight,
      appBar: AppBar(
        title: const Text(
          'حسابي الشخصي',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        centerTitle: true,
        backgroundColor: darkNavy,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1️⃣ كارت معلومات الحساب + النقاط
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildCardHeader(
                      'معلومات الحساب',
                      Icons.person_outline_rounded,
                      primaryOrange,
                    ),
                    const SizedBox(height: 16),

                    // إظهار النقاط تحت العنوان أو في الكارت بشكل مرتب
                    if (clientPoints >= 1) ...[
                      _buildPointsWidget(),
                      const SizedBox(height: 16),
                    ],

                    TextFormField(
                      controller: _nameController,
                      decoration: _buildInputDecoration(
                        'الاسم بالكامل',
                        Icons.badge_outlined,
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? "الرجاء إدخال الاسم"
                          : null,
                    ),
                    const SizedBox(height: 12),

                    TextFormField(
                      controller: _phoneController,
                      decoration: _buildInputDecoration(
                        'رقم الهاتف',
                        Icons.phone_android_rounded,
                      ),
                      keyboardType: TextInputType.phone,
                    ),
                    const SizedBox(height: 12),

                    TextFormField(
                      controller: _addressController,
                      decoration: _buildInputDecoration(
                        'العنوان بالتفصيل',
                        Icons.location_on_outlined,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // زر حفظ التعديلات
                    ElevatedButton.icon(
                      onPressed: _loading ? null : _saveUserData,
                      icon: _loading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  Colors.white,
                                ),
                              ),
                            )
                          : const Icon(
                              Icons.check_circle_outline_rounded,
                              size: 20,
                            ),
                      label: const Text(
                        "حفظ التعديلات",
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 48),
                        backgroundColor: primaryOrange,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // 2️⃣ كارت الإجراءات والخدمات
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildCardHeader(
                      'الإجراءات',
                      Icons.grid_view_rounded,
                      darkNavy,
                    ),
                    const SizedBox(height: 14),

                    _buildActionTile(
                      title: 'الإدارة ',
                      icon: Icons.admin_panel_settings_outlined,
                      iconColor: primaryOrange,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) => const MandoobLoginPage(),
                          ),
                        );
                      },
                    ),

                    _buildActionTile(
                      title: 'سجل الطلبات السابقة',
                      icon: Icons.history_rounded,
                      iconColor: darkNavy,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) => const PreviousOrdersPage(),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // 3️⃣ كارت الدعم والمعلومات
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildCardHeader(
                      'الدعم والمعلومات',
                      Icons.help_outline_rounded,
                      primaryOrange,
                    ),
                    const SizedBox(height: 14),

                    _buildActionTile(
                      title: 'الدعم والمساعدة عبر واتساب',
                      icon: Icons.support_agent_rounded,
                      iconColor: Colors.green,
                      onTap: _openWhatsAppSupport,
                    ),

                    _buildActionTile(
                      title: 'السياسات وشروط الخصوصية',
                      icon: Icons.privacy_tip_outlined,
                      iconColor: darkNavy,
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const PrivacyPolicyPage(),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // 4️⃣ كارت تسجيل الخروج المنفصل
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: OutlinedButton.icon(
                  onPressed: _logout,
                  icon: const Icon(
                    Icons.logout_rounded,
                    color: Colors.redAccent,
                  ),
                  label: const Text(
                    "تسجيل الخروج",
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Colors.redAccent,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48),
                    side: const BorderSide(color: Colors.redAccent, width: 1.2),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),

              // مسافة آمنة وواسعة أسفل زر تسجيل الخروج
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }
}
