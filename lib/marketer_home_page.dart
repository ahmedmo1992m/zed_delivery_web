// ignore_for_file: use_build_context_synchronously

import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'mandoob_login_page.dart';

class MarketerHomePage extends StatefulWidget {
  final String marketerId;
  final String marketerName;
  final String marketerPhone;

  const MarketerHomePage({
    super.key,
    required this.marketerId,
    required this.marketerName,
    required this.marketerPhone,
  });

  @override
  State<MarketerHomePage> createState() => _MarketerHomePageState();
}

class _MarketerHomePageState extends State<MarketerHomePage> {
  // 🎨 ثوابت الألوان المستوحاة من هوية Pngez (كحلي مع برتقالي)
  static const Color primaryColor = Color(0xFF0F172A); // كحلي غامق فخم
  static const Color accentOrange = Color(
    0xFFFF6600,
  ); // البرتقالي الحماسي للوجو
  static const Color lightBgColor = Color(0xFFF8FAFC);

  // ==============================================================================
  // 🛡️ أدوات تحويل البيانات الفائقة الأمان لمنع الأخطاء المفاجئة
  // ==============================================================================
  double _safeDouble(dynamic val, [double defaultVal = 0.0]) {
    if (val == null) return defaultVal;
    if (val is num) return val.toDouble();
    if (val is String) {
      final cleaned = val.trim().replaceAll(RegExp(r'[^0-9.]'), '');
      return double.tryParse(cleaned) ?? defaultVal;
    }
    return defaultVal;
  }

  DateTime? _safeDateTime(dynamic val) {
    if (val == null) return null;
    if (val is Timestamp) return val.toDate();
    if (val is DateTime) return val;
    if (val is int) return DateTime.fromMillisecondsSinceEpoch(val);
    if (val is String) return DateTime.tryParse(val.trim());
    return null;
  }

  String _safeString(dynamic val, [String defaultVal = '']) {
    if (val == null) return defaultVal;
    return val.toString().trim();
  }

  // 🖼️ أداة عرض الصور الآمنة
  Widget _buildSafeAvatar(
    String logoUrl, {
    double radius = 22,
    IconData defaultIcon = Icons.store,
  }) {
    final cleanUrl = _safeString(logoUrl);
    if (cleanUrl.isEmpty || !cleanUrl.startsWith('http')) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: accentOrange.withValues(alpha: 0.15),
        child: Icon(defaultIcon, color: accentOrange, size: radius * 1.1),
      );
    }
    return ClipOval(
      child: Image.network(
        cleanUrl,
        width: radius * 2,
        height: radius * 2,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          return CircleAvatar(
            radius: radius,
            backgroundColor: accentOrange.withValues(alpha: 0.15),
            child: Icon(defaultIcon, color: accentOrange, size: radius * 1.1),
          );
        },
      ),
    );
  }

  // 💡 رفع صورة اللوجو إلى ImageKit
  Future<String?> _uploadImageToImageKit(File imageFile) async {
    try {
      const String privateKey = "private_XVb2nRDWt1k6eOf1UB306WjwIoY=";

      var request = http.MultipartRequest(
        'POST',
        Uri.parse('https://upload.imagekit.io/api/v1/files/upload'),
      );

      String basicAuth = 'Basic ${base64Encode(utf8.encode('$privateKey:'))}';
      request.headers['Authorization'] = basicAuth;

      request.fields['fileName'] =
          'store_logo_${DateTime.now().millisecondsSinceEpoch}.jpg';
      request.files.add(
        await http.MultipartFile.fromPath('file', imageFile.path),
      );

      var streamedResponse = await request.send();
      var response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200 || response.statusCode == 201) {
        var jsonResponse = jsonDecode(response.body);
        return jsonResponse['url'];
      } else {
        return null;
      }
    } catch (e) {
      debugPrint("Error uploading to ImageKit: $e");
      return null;
    }
  }

  // 📋 نافذة عرض تفاصيل الطلبات المعلقة
  void _showPendingOrdersDetailsSheet(
    BuildContext context,
    List<Map<String, dynamic>> orders,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          maxChildSize: 0.9,
          minChildSize: 0.4,
          builder: (context, scrollController) {
            return Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                children: [
                  Container(
                    width: 40,
                    height: 5,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'تفاصيل الطلبات غير المحسوبة (${orders.length})',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: primaryColor,
                    ),
                  ),
                  const Divider(height: 20),
                  Expanded(
                    child: orders.isEmpty
                        ? const Center(
                            child: Text(
                              'لا توجد طلبات غير محسوبة حالياً 👍',
                              style: TextStyle(
                                fontSize: 15,
                                color: Colors.grey,
                              ),
                            ),
                          )
                        : ListView.builder(
                            controller: scrollController,
                            itemCount: orders.length,
                            itemBuilder: (context, index) {
                              final item = orders[index];
                              final storeAddr = _safeString(
                                item['storeAddress'],
                                'غير محدد',
                              );
                              final customerAddr = _safeString(
                                item['customerAddress'],
                                'غير محدد',
                              );
                              final deliveryFee = _safeDouble(
                                item['deliveryPrice'] ?? item['deliveryFee'],
                              );
                              final agentName = _safeString(
                                item['agentName'],
                                'غير محدد',
                              );
                              final agentPhone = _safeString(
                                item['agentPhone'] ??
                                    item['assignedAgentPhone'],
                                'بدون رقم',
                              );

                              return Card(
                                margin: const EdgeInsets.symmetric(vertical: 6),
                                elevation: 2,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(12.0),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            '💵 سعر التوصيل: $deliveryFee ج.م',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 15,
                                              color: accentOrange,
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: accentOrange.withValues(
                                                alpha: 0.1,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              '#${index + 1}',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: accentOrange,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const Divider(height: 16),
                                      Row(
                                        children: [
                                          const Icon(
                                            Icons.storefront,
                                            size: 18,
                                            color: primaryColor,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              'مكان الاستلام: $storeAddr',
                                              style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Row(
                                        children: [
                                          const Icon(
                                            Icons.location_on,
                                            size: 18,
                                            color: accentOrange,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              'مكان التسليم: $customerAddr',
                                              style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Row(
                                        children: [
                                          const Icon(
                                            Icons.two_wheeler,
                                            size: 18,
                                            color: primaryColor,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              'المندوب: $agentName ($agentPhone)',
                                              style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w500,
                                                color: Colors.black87,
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
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // 🔹 نافذة إضافة محل جديد (معدلة بستايل احترافي مع ظهور زر الحفظ والإلغاء بوضوح)
  Future<void> _showAddStoreDialog() async {
    final TextEditingController phoneCtrl = TextEditingController();
    final TextEditingController nameCtrl = TextEditingController();
    final TextEditingController passCtrl = TextEditingController();
    final TextEditingController addressCtrl = TextEditingController();

    File? selectedImage;
    bool isUploading = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Container(
            width: MediaQuery.of(context).size.width * 0.9,
            constraints: const BoxConstraints(maxWidth: 450, maxHeight: 600),
            padding: const EdgeInsets.all(20.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // رأس النافذة
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'إضافة محل جديد لحسابك',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: primaryColor,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.grey),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const Divider(height: 15),

                // محتوى الحقول القابل للتمرير
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      children: [
                        const SizedBox(height: 5),
                        Center(
                          child: Stack(
                            children: [
                              CircleAvatar(
                                radius: 45,
                                backgroundColor: Colors.grey.shade200,
                                backgroundImage: selectedImage != null
                                    ? FileImage(selectedImage!)
                                    : null,
                                child: selectedImage == null
                                    ? const Icon(
                                        Icons.store,
                                        size: 45,
                                        color: Colors.grey,
                                      )
                                    : null,
                              ),
                              Positioned(
                                bottom: 0,
                                right: 0,
                                child: InkWell(
                                  onTap: () async {
                                    final picker = ImagePicker();
                                    final pickedFile = await picker.pickImage(
                                      source: ImageSource.gallery,
                                    );
                                    if (pickedFile != null) {
                                      setDialogState(() {
                                        selectedImage = File(pickedFile.path);
                                      });
                                    }
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: const BoxDecoration(
                                      color: accentOrange,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.camera_alt,
                                      size: 16,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                        TextField(
                          controller: phoneCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'رقم الهاتف (اسم المستخدم)',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.phone, color: primaryColor),
                            focusedBorder: OutlineInputBorder(
                              borderSide: BorderSide(
                                color: accentOrange,
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: nameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'اسم المحل',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.store, color: primaryColor),
                            focusedBorder: OutlineInputBorder(
                              borderSide: BorderSide(
                                color: accentOrange,
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: passCtrl,
                          decoration: const InputDecoration(
                            labelText: 'كلمة السر للمحل',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.lock, color: primaryColor),
                            focusedBorder: OutlineInputBorder(
                              borderSide: BorderSide(
                                color: accentOrange,
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: addressCtrl,
                          decoration: const InputDecoration(
                            labelText: 'العنوان',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(
                              Icons.location_on,
                              color: primaryColor,
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderSide: BorderSide(
                                color: accentOrange,
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                        if (isUploading) ...[
                          const SizedBox(height: 15),
                          const LinearProgressIndicator(color: accentOrange),
                        ],
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 15),

                // أزرار الحفظ والإلغاء (بشكل متناسق واحترافي)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          side: BorderSide(color: Colors.grey.shade400),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: isUploading
                            ? null
                            : () => Navigator.pop(context),
                        child: const Text(
                          'إلغاء',
                          style: TextStyle(
                            color: Colors.grey,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: accentOrange,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          elevation: 2,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: isUploading
                            ? null
                            : () async {
                                final phone = phoneCtrl.text.trim();
                                final name = nameCtrl.text.trim();
                                final pass = passCtrl.text.trim();

                                if (phone.isEmpty ||
                                    name.isEmpty ||
                                    pass.isEmpty) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'الرجاء كتابة الهاتف واسم المحل وكلمة السر!',
                                      ),
                                    ),
                                  );
                                  return;
                                }

                                setDialogState(() => isUploading = true);

                                try {
                                  final existingDoc = await FirebaseFirestore
                                      .instance
                                      .collection('pnges_stores')
                                      .doc(phone)
                                      .get();

                                  if (existingDoc.exists) {
                                    setDialogState(() => isUploading = false);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          '⚠️ رقم الهاتف مسجل بالفعل لمحل آخر!',
                                        ),
                                      ),
                                    );
                                    return;
                                  }

                                  String? logoUrl;
                                  if (selectedImage != null) {
                                    logoUrl = await _uploadImageToImageKit(
                                      selectedImage!,
                                    );
                                    if (logoUrl == null) {
                                      setDialogState(() => isUploading = false);
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            '⚠️ فشل رفع الصورة، يرجى المحاولة مرة أخرى.',
                                          ),
                                        ),
                                      );
                                      return;
                                    }
                                  }

                                  await FirebaseFirestore.instance
                                      .collection('pnges_stores')
                                      .doc(phone)
                                      .set({
                                        'phone': phone,
                                        'storeName': name,
                                        'password': pass,
                                        'address': addressCtrl.text.trim(),
                                        'manager_id': '',
                                        'isActive': true,
                                        'logo': logoUrl ?? '',
                                        'marketerId': widget.marketerId,
                                        'createdAt':
                                            FieldValue.serverTimestamp(),
                                      });

                                  if (mounted) {
                                    Navigator.pop(context);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          '✅ تم إضافة المحل بنجاح!',
                                        ),
                                      ),
                                    );
                                  }
                                } catch (e) {
                                  setDialogState(() => isUploading = false);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('حدث خطأ: $e')),
                                  );
                                }
                              },
                        child: const Text(
                          'حفظ',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // 🔹 تسجيل الخروج
  Future<void> _logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const MandoobLoginPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: lightBgColor,
      appBar: AppBar(
        title: Text(
          'حساب المسوق: ${_safeString(widget.marketerName, "مسوق")}',
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'تسجيل الخروج',
            onPressed: _logout,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddStoreDialog,
        backgroundColor: accentOrange,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text(
          'إضافة محل',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: StreamBuilder<DocumentSnapshot>(
            stream: FirebaseFirestore.instance
                .collection('marketers')
                .doc(widget.marketerId)
                .snapshots(),
            builder: (context, marketerSnapshot) {
              if (marketerSnapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: CircularProgressIndicator(color: accentOrange),
                );
              }

              final marketerData =
                  marketerSnapshot.data?.data() as Map<String, dynamic>? ?? {};
              final double commissionRate = _safeDouble(
                marketerData['commissionRate'],
                2.0,
              );
              final DateTime? lastSettlementDate = _safeDateTime(
                marketerData['lastSettlementDate'],
              );

              return SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 📊 كارت الإحصائيات والأرباح
                    StreamBuilder<QuerySnapshot>(
                      stream: FirebaseFirestore.instance
                          .collection('client_orders')
                          .where('marketerId', isEqualTo: widget.marketerId)
                          .where(
                            'status',
                            whereIn: [
                              'delivered',
                              'completed',
                              'تم التوصيل',
                              'مكتمل',
                            ],
                          )
                          .snapshots(),
                      builder: (context, ordersSnapshot) {
                        int pendingSettlementOrdersCount = 0;
                        double currentUnpaidDeliveryFees = 0.0;
                        double totalLifetimeCommission = 0.0;

                        List<Map<String, dynamic>> pendingOrdersList = [];

                        if (ordersSnapshot.hasData) {
                          final docs = ordersSnapshot.data!.docs;

                          for (var doc in docs) {
                            final data =
                                doc.data() as Map<String, dynamic>? ?? {};

                            double fee = _safeDouble(
                              data['deliveryPrice'] ?? data['deliveryFee'],
                            );

                            double orderCommission =
                                data.containsKey('commissionValue')
                                ? _safeDouble(data['commissionValue'])
                                : fee * (commissionRate / 100.0);

                            totalLifetimeCommission += orderCommission;

                            final orderDate = _safeDateTime(
                              data['timestamp'] ??
                                  data['createdAt'] ??
                                  data['deliveredAt'],
                            );

                            if (lastSettlementDate == null ||
                                (orderDate != null &&
                                    orderDate.isAfter(lastSettlementDate))) {
                              pendingSettlementOrdersCount++;
                              currentUnpaidDeliveryFees += fee;
                              pendingOrdersList.add(data);
                            }
                          }
                        }

                        final double currentUnpaidCommission =
                            currentUnpaidDeliveryFees *
                            (commissionRate / 100.0);

                        return Column(
                          children: [
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [primaryColor, Color(0xFF1E293B)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(15),
                                boxShadow: [
                                  BoxShadow(
                                    color: primaryColor.withValues(alpha: 0.2),
                                    blurRadius: 8,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Column(
                                children: [
                                  const Text(
                                    '💰 المستحقات الحالية (غير المصروفة)',
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      '${currentUnpaidCommission.toStringAsFixed(1)} ج.م',
                                      style: const TextStyle(
                                        color: accentOrange,
                                        fontSize: 28,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    alignment: WrapAlignment.center,
                                    spacing: 20,
                                    runSpacing: 5,
                                    children: [
                                      Text(
                                        '🏷️ النسبة: $commissionRate%',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 13,
                                        ),
                                      ),
                                      Text(
                                        '📦 طلبيات غير محسوبة: $pendingSettlementOrdersCount',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),

                            Row(
                              children: [
                                Expanded(
                                  child: Card(
                                    elevation: 2,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(10),
                                      onTap: () {
                                        _showPendingOrdersDetailsSheet(
                                          context,
                                          pendingOrdersList,
                                        );
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.all(12.0),
                                        child: Column(
                                          children: [
                                            const Text(
                                              'طلبات لم تُحسب',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: Colors.grey,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                '$pendingSettlementOrdersCount',
                                                style: const TextStyle(
                                                  fontSize: 18,
                                                  fontWeight: FontWeight.bold,
                                                  color: accentOrange,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            const Text(
                                              '(اضغط للتفاصيل)',
                                              style: TextStyle(
                                                fontSize: 10,
                                                color: primaryColor,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Card(
                                    elevation: 2,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.all(12.0),
                                      child: Column(
                                        children: [
                                          const Text(
                                            'الأرباح الكلية (السابقة)',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.grey,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              '${totalLifetimeCommission.toStringAsFixed(1)} ج.م',
                                              style: const TextStyle(
                                                fontSize: 18,
                                                fontWeight: FontWeight.bold,
                                                color: primaryColor,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          const Text(
                                            ' ',
                                            style: TextStyle(fontSize: 10),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 20),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'المحلات المضافة بواسطتك:',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: primaryColor,
                          ),
                        ),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: accentOrange,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: _showAddStoreDialog,
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('إضافة محل'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    StreamBuilder<QuerySnapshot>(
                      stream: FirebaseFirestore.instance
                          .collection('pnges_stores')
                          .where('marketerId', isEqualTo: widget.marketerId)
                          .snapshots(),
                      builder: (context, storesSnapshot) {
                        if (storesSnapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Center(
                            child: CircularProgressIndicator(
                              color: accentOrange,
                            ),
                          );
                        }

                        final storesDocs = storesSnapshot.data?.docs ?? [];

                        if (storesDocs.isEmpty) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 30),
                            child: Center(
                              child: Text(
                                'لم تقم بإضافة أي محلات بعد.\nإضغط على "إضافة محل" للبدء!',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 15,
                                  color: Colors.grey,
                                ),
                              ),
                            ),
                          );
                        }

                        return ListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: storesDocs.length,
                          itemBuilder: (context, index) {
                            final store =
                                storesDocs[index].data()
                                    as Map<String, dynamic>? ??
                                {};
                            final String storeName = _safeString(
                              store['storeName'],
                              'بدون اسم',
                            );
                            final String phone = _safeString(store['phone']);
                            final String address = _safeString(
                              store['address'],
                              'بدون عنوان',
                            );
                            final String logo = _safeString(store['logo']);

                            return Card(
                              margin: const EdgeInsets.symmetric(vertical: 6),
                              elevation: 2,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 4,
                                ),
                                leading: _buildSafeAvatar(logo, radius: 24),
                                title: Text(
                                  storeName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: primaryColor,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const SizedBox(height: 3),
                                    Text(
                                      phone.isNotEmpty
                                          ? '📱 $phone'
                                          : '📱 بدون رقم',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      '📍 $address',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
