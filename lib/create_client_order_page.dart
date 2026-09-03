import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart'; // تم إضافة الحزمة
import 'agent_map_screen.dart';

// --- الثوابت اللونية الخاصة بالهوية البصرية ---
const Color kPrimaryDark = Color(0xFF1B233A); // الكحلي الغامق للوجو
const Color kAccentOrange = Color(0xFFFF7A00); // البرتقالي المميز للوجو
const Color kScaffoldBg = Color(0xFFF8FAFC); // خلفية عصرية فاتحة

class CreateClientOrderPage extends StatefulWidget {
  final String managerId;
  const CreateClientOrderPage({super.key, required this.managerId});
  @override
  State<CreateClientOrderPage> createState() => _CreateClientOrderPageState();
}

class _CreateClientOrderPageState extends State<CreateClientOrderPage> {
  // 📝 متحكمات حقول الإدخال
  final TextEditingController _fromController = TextEditingController();
  final TextEditingController _toController = TextEditingController();
  final TextEditingController _mapLinkController = TextEditingController();
  final TextEditingController _detailsController = TextEditingController();
  final TextEditingController _deliveryPriceController =
      TextEditingController();

  final TextEditingController _searchAgentController = TextEditingController();
  String _currentAgentSearchQuery = '';

  bool _isLoading = false;

  @override
  void dispose() {
    _fromController.dispose();
    _toController.dispose();
    _mapLinkController.dispose();
    _detailsController.dispose();
    _deliveryPriceController.dispose();
    _searchAgentController.dispose();
    super.dispose();
  }

  // 📞 دوال التواصل (اتصال وواتساب)
  Future<void> _makePhoneCall(String phoneNumber) async {
    final Uri launchUri = Uri(scheme: 'tel', path: phoneNumber);
    await launchUrl(launchUri);
  }

  Future<void> _openWhatsApp(String phoneNumber) async {
    final String formattedPhone = phoneNumber.startsWith('0')
        ? phoneNumber.replaceFirst('0', '+20')
        : phoneNumber;
    final Uri whatsappUri = Uri.parse("https://wa.me/$formattedPhone");
    if (await canLaunchUrl(whatsappUri)) {
      await launchUrl(whatsappUri, mode: LaunchMode.externalApplication);
    }
  }

  // 🗺️ دالة استخراج خطوط الطول والعرض من رابط جوجل مابس
  Map<String, double>? _extractLatLongFromUrl(String url) {
    try {
      final regexQuery = RegExp(r'query=(-?\d+\.\d+),(-?\d+\.\d+)');
      final matchQuery = regexQuery.firstMatch(url);
      if (matchQuery != null && matchQuery.groupCount >= 2) {
        return {
          'latitude': double.parse(matchQuery.group(1)!),
          'longitude': double.parse(matchQuery.group(2)!),
        };
      }

      final regexAt = RegExp(r'@(-?\d+\.\d+),(-?\d+\.\d+)');
      final matchAt = regexAt.firstMatch(url);
      if (matchAt != null && matchAt.groupCount >= 2) {
        return {
          'latitude': double.parse(matchAt.group(1)!),
          'longitude': double.parse(matchAt.group(2)!),
        };
      }
    } catch (e) {
      debugPrint("Error parsing map link: $e");
    }
    return null;
  }

  // 🚀 دالة إرسال الطلب العام
  Future<void> _submitOrder({String? assignedAgentId}) async {
    if (!mounted) return;
    if (_fromController.text.isEmpty ||
        _toController.text.isEmpty ||
        _deliveryPriceController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'من فضلك املأ الحقول الأساسية (مكان الاستلام، التسليم، السعر)!',
          ),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final double deliveryPrice = double.parse(_deliveryPriceController.text);

      Map<String, double>? customerLocation;
      if (_mapLinkController.text.trim().isNotEmpty) {
        customerLocation = _extractLatLongFromUrl(
          _mapLinkController.text.trim(),
        );
      }

      Map<String, dynamic> orderData = {
        'manager_id': widget.managerId,
        'orderType': 'اوردر توصيل',
        'customerAddress': _toController.text.trim(),
        'storeAddress': _fromController.text.trim(),
        'orderDescription': _detailsController.text.trim(),
        'deliveryPrice': deliveryPrice,
        'status': assignedAgentId != null ? 'accepted' : 'pending',
        'timestamp': FieldValue.serverTimestamp(),
        'agentId': assignedAgentId,
        'isManagerAssigned': assignedAgentId != null,
      };

      if (customerLocation != null) {
        orderData['customerLocation'] = {
          'latitude': customerLocation['latitude'],
          'longitude': customerLocation['longitude'],
        };
      }

      DocumentReference docRef = await FirebaseFirestore.instance
          .collection('client_orders')
          .add(orderData);

      if (assignedAgentId != null) {
        await FirebaseFirestore.instance
            .collection('agents')
            .doc(assignedAgentId)
            .update({
              'status': 'delivering',
              'hasActiveOrder': true,
              'activeOrderId': docRef.id,
              'active_orders_count': FieldValue.increment(1),
            });
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              assignedAgentId != null
                  ? 'تم إسناد الطلب للمندوب بنجاح!'
                  : 'تم إنشاء أوردر التوصيل العام بنجاح!',
            ),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('حدث خطأ: تأكد من أن سعر التوصيل رقم صحيح. $e'),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // 📝 تصميم الحقول بستايل احترافي موحد
  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        maxLines: maxLines,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: kPrimaryDark,
        ),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: TextStyle(color: Colors.blueGrey.shade600, fontSize: 14),
          prefixIcon: Icon(icon, color: kAccentOrange, size: 22),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: Colors.grey.shade300),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: Colors.grey.shade300),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: kAccentOrange, width: 2),
          ),
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 14,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kScaffoldBg,
      appBar: AppBar(
        title: const Text(
          'إنشاء أوردر توصيل جديد',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        centerTitle: true,
        backgroundColor: kPrimaryDark,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: SafeArea(
        child: GestureDetector(
          onTap: () => FocusScope.of(
            context,
          ).unfocus(), // لإخفاء الكيبورد عند الضغط خارج الحقول
          child: Stack(
            children: [
              // محتوى الصفحة القابل للتمرير (اسكرول)
              SingleChildScrollView(
                physics:
                    const AlwaysScrollableScrollPhysics(), // ضمان عمل الاسكرول دائماً حتى لو المحتوى قصير
                padding: const EdgeInsets.fromLTRB(
                  16,
                  20,
                  16,
                  120,
                ), // مسافة سفلية كافية لكي لا يختفي شيء وراء الأزرار
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 45),

                    // 📦 بطاقة عناوين التوصيل (الاستلام والتسليم)
                    Card(
                      elevation: 2,
                      shadowColor: Colors.black.withValues(alpha: 0.05),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '📍 مسار الرحلة والعناوين',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: kPrimaryDark,
                              ),
                            ),
                            const SizedBox(height: 12),
                            _buildTextField(
                              controller: _fromController,
                              label: 'من أين (عنوان الاستلام + رقم الهاتف)',
                              icon: Icons.storefront,
                            ),
                            _buildTextField(
                              controller: _toController,
                              label: 'إلى أين (عنوان التسليم + رقم الهاتف)',
                              icon: Icons.location_on,
                            ),
                            _buildTextField(
                              controller: _mapLinkController,
                              label: 'رابط موقع العميل من واتساب (اختياري)',
                              icon: Icons.map_outlined,
                              keyboardType: TextInputType.url,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 📝 بطاقة تفاصيل الأوردر والماليات
                    Card(
                      elevation: 2,
                      shadowColor: Colors.black.withValues(alpha: 0.05),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '💵 تفاصيل الأوردر والتكلفة',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: kPrimaryDark,
                              ),
                            ),
                            const SizedBox(height: 12),
                            _buildTextField(
                              controller: _deliveryPriceController,
                              label: 'سعر التوصيل (بالجنيه)',
                              icon: Icons.payments_outlined,
                              keyboardType: TextInputType.number,
                            ),
                            _buildTextField(
                              controller: _detailsController,
                              label: 'ملاحظات ( تعليمات للطيار...)',
                              icon: Icons.note_alt_outlined,
                              maxLines: 2,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // زر إرسال الطلب العام
                    SizedBox(
                      height: 54,
                      child: ElevatedButton.icon(
                        onPressed: _isLoading ? null : () => _submitOrder(),
                        icon: _isLoading
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2.5,
                                ),
                              )
                            : const Icon(
                                Icons.send_rounded,
                                color: Colors.white,
                                size: 22,
                              ),
                        label: Text(
                          _isLoading
                              ? 'جاري الإرسال...'
                              : 'إرسال الطلب العام (بدون إسناد)',
                          style: const TextStyle(
                            fontSize: 16,
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: kPrimaryDark,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: 3,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // زر إسناد مباشر للمندوب
                    SizedBox(
                      height: 54,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          if (_fromController.text.isEmpty ||
                              _toController.text.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'برجاء إدخال عناوين الاستلام والتسليم أولاً',
                                ),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                            return;
                          }
                          _showAssignAgentDialog(
                            null,
                            'client_orders',
                            'طلب جديد',
                          );
                        },
                        icon: const Icon(
                          Icons.person_search_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                        label: const Text(
                          'إسناد مباشر لمندوب محدد',
                          style: TextStyle(
                            fontSize: 16,
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: kAccentOrange,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: 3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // زر رصد أماكن الطيارين العلوي
              Positioned(
                top: 10,
                right: 16,
                child: Material(
                  color: kPrimaryDark,
                  borderRadius: BorderRadius.circular(30),
                  elevation: 4,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(30),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) =>
                              AgentMapScreen(managerId: widget.managerId),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Icon(Icons.radar, color: kAccentOrange, size: 20),
                          SizedBox(width: 8),
                          Text(
                            "خريطة الطيارين",
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                              fontSize: 13,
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
    );
  }

  void _showAssignAgentDialog(
    String? orderId,
    String orderCollection,
    String orderTitle,
  ) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            bool isProcessing = false;
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: Row(
                children: const [
                  Icon(Icons.delivery_dining, color: kAccentOrange),
                  SizedBox(width: 8),
                  Text(
                    'اختر المندوب المناسب',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: kPrimaryDark,
                      fontSize: 17,
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: MediaQuery.of(context).size.width * 0.85,
                height: MediaQuery.of(context).size.height * 0.55,
                child: Column(
                  children: [
                    TextField(
                      controller: _searchAgentController,
                      decoration: InputDecoration(
                        labelText: 'بحث بالاسم أو رقم الهاتف...',
                        labelStyle: const TextStyle(fontSize: 13),
                        prefixIcon: const Icon(
                          Icons.search,
                          color: kAccentOrange,
                          size: 20,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: kAccentOrange,
                            width: 2,
                          ),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                      onChanged: (value) {
                        setState(() {
                          _currentAgentSearchQuery = value.toLowerCase();
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: StreamBuilder<QuerySnapshot>(
                        stream: widget.managerId == 'all'
                            ? FirebaseFirestore.instance
                                  .collection('agents')
                                  .where('isOnline', isEqualTo: true)
                                  .snapshots()
                            : FirebaseFirestore.instance
                                  .collection('agents')
                                  .where(
                                    'manager_id',
                                    isEqualTo: widget.managerId,
                                  )
                                  .where('isOnline', isEqualTo: true)
                                  .snapshots(),
                        builder: (context, snapshot) {
                          if (snapshot.connectionState ==
                              ConnectionState.waiting) {
                            return const Center(
                              child: CircularProgressIndicator(
                                color: kAccentOrange,
                              ),
                            );
                          }
                          if (snapshot.hasError) {
                            return Center(
                              child: Text(
                                'خطأ: ${snapshot.error}',
                                style: const TextStyle(fontSize: 13),
                              ),
                            );
                          }
                          if (!snapshot.hasData ||
                              snapshot.data!.docs.isEmpty) {
                            return const Center(
                              child: Text(
                                'لا يوجد مناديب متاحون (Online) حالياً.',
                                style: TextStyle(color: Colors.grey),
                              ),
                            );
                          }

                          final filteredAgents = snapshot.data!.docs.where((
                            doc,
                          ) {
                            final agentData =
                                doc.data() as Map<String, dynamic>;
                            final agentName = (agentData['agentName'] ?? '')
                                .toLowerCase();
                            final agentPhone = (agentData['agentPhone'] ?? '')
                                .toLowerCase();
                            return agentName.contains(
                                  _currentAgentSearchQuery,
                                ) ||
                                agentPhone.contains(_currentAgentSearchQuery);
                          }).toList();

                          if (filteredAgents.isEmpty) {
                            return const Center(
                              child: Text(
                                'لا يوجد نتائج مطابقة للبحث.',
                                style: TextStyle(color: Colors.grey),
                              ),
                            );
                          }

                          return ListView.builder(
                            itemCount: filteredAgents.length,
                            itemBuilder: (context, index) {
                              var agent = filteredAgents[index];
                              var agentData =
                                  agent.data() as Map<String, dynamic>;
                              String agentName =
                                  agentData['agentName'] ?? 'غير معروف';
                              String agentPhone =
                                  agentData['agentPhone'] ?? 'غير متاح';
                              final num totalRating = agentData['rating'] ?? 0;
                              final num ratingCount =
                                  agentData['ratingCount'] ?? 0;
                              final double avgRating = ratingCount > 0
                                  ? (totalRating / ratingCount)
                                  : 0.0;
                              final int activeOrdersCount =
                                  (agentData['active_orders_count'] as num?)
                                      ?.toInt() ??
                                  0;

                              return Card(
                                margin: const EdgeInsets.symmetric(
                                  vertical: 5.0,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                elevation: 1,
                                child: ListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 4,
                                  ),
                                  title: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          agentName,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            color: kPrimaryDark,
                                            fontSize: 14,
                                          ),
                                        ),
                                      ),
                                      // --- أيقونات الاتصال والواتساب المضافة ---
                                      IconButton(
                                        icon: const Icon(
                                          Icons.phone,
                                          color: Colors.teal,
                                          size: 20,
                                        ),
                                        onPressed: () =>
                                            _makePhoneCall(agentPhone),
                                        constraints: const BoxConstraints(),
                                        padding: const EdgeInsets.all(4),
                                        tooltip: 'اتصال',
                                      ),
                                      const SizedBox(width: 8),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.chat,
                                          color: Colors.green,
                                          size: 20,
                                        ),
                                        onPressed: () =>
                                            _openWhatsApp(agentPhone),
                                        constraints: const BoxConstraints(),
                                        padding: const EdgeInsets.all(4),
                                        tooltip: 'واتساب',
                                      ),
                                    ],
                                  ),
                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'هاتف: $agentPhone',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Row(
                                        children: [
                                          const Icon(
                                            Icons.star,
                                            color: Colors.amber,
                                            size: 14,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            '${avgRating.toStringAsFixed(1)} ($ratingCount)',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Text(
                                            activeOrdersCount > 0
                                                ? 'نشط ($activeOrdersCount)'
                                                : 'متاح للطلب',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              color: activeOrdersCount > 0
                                                  ? kAccentOrange
                                                  : Colors.green,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                  trailing: ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: kAccentOrange,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 6,
                                      ),
                                      minimumSize: Size.zero,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                    onPressed: isProcessing
                                        ? null
                                        : () async {
                                            setState(() {
                                              isProcessing = true;
                                            });

                                            bool confirmAssign =
                                                await showDialog<bool>(
                                                  context: context,
                                                  builder: (confirmCtx) => AlertDialog(
                                                    shape: RoundedRectangleBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            15,
                                                          ),
                                                    ),
                                                    title: const Text(
                                                      'تأكيد الإسناد',
                                                      style: TextStyle(
                                                        fontSize: 16,
                                                      ),
                                                    ),
                                                    content: Text(
                                                      'هل أنت متأكد من إسناد الطلب للمندوب $agentName؟',
                                                    ),
                                                    actions: [
                                                      TextButton(
                                                        onPressed: () =>
                                                            Navigator.pop(
                                                              confirmCtx,
                                                              false,
                                                            ),
                                                        child: const Text(
                                                          'إلغاء',
                                                          style: TextStyle(
                                                            color: Colors.grey,
                                                          ),
                                                        ),
                                                      ),
                                                      ElevatedButton(
                                                        style:
                                                            ElevatedButton.styleFrom(
                                                              backgroundColor:
                                                                  kAccentOrange,
                                                            ),
                                                        onPressed: () =>
                                                            Navigator.pop(
                                                              confirmCtx,
                                                              true,
                                                            ),
                                                        child: const Text(
                                                          'تأكيد',
                                                          style: TextStyle(
                                                            color: Colors.white,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ) ??
                                                false;

                                            if (confirmAssign) {
                                              await _assignOrderToAgentDirectly(
                                                agent.id,
                                                agentName,
                                                agentPhone,
                                              );

                                              if (dialogContext.mounted) {
                                                Navigator.pop(dialogContext);
                                              }
                                            } else {
                                              if (mounted) {
                                                setState(() {
                                                  isProcessing = false;
                                                });
                                              }
                                            }
                                          },
                                    child: const Text(
                                      'إسناد',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              actions: <Widget>[
                TextButton(
                  child: const Text(
                    'إغلاق',
                    style: TextStyle(
                      color: kPrimaryDark,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  onPressed: () {
                    Navigator.of(dialogContext).pop();
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _assignOrderToAgentDirectly(
    String agentId,
    String agentName,
    String agentPhone,
  ) async {
    try {
      final double deliveryPrice = double.parse(_deliveryPriceController.text);

      Map<String, double>? customerLocation;
      if (_mapLinkController.text.trim().isNotEmpty) {
        customerLocation = _extractLatLongFromUrl(
          _mapLinkController.text.trim(),
        );
      }

      Map<String, dynamic> orderData = {
        'manager_id': widget.managerId,
        'orderType': 'اوردر توصيل',
        'customerAddress': _toController.text.trim(),
        'storeAddress': _fromController.text.trim(),
        'orderDescription': _detailsController.text.trim(),
        'deliveryPrice': deliveryPrice,
        'status': 'accepted',
        'agentId': agentId,
        'agentName': agentName,
        'agentPhone': agentPhone,
        'assignedAgentPhone': agentPhone,
        'isManagerAssigned': true,
        'timestamp': FieldValue.serverTimestamp(),
        'acceptedAt': FieldValue.serverTimestamp(),
      };

      if (customerLocation != null) {
        orderData['customerLocation'] = {
          'latitude': customerLocation['latitude'],
          'longitude': customerLocation['longitude'],
        };
      }

      DocumentReference newDoc = await FirebaseFirestore.instance
          .collection('client_orders')
          .add(orderData);

      await FirebaseFirestore.instance
          .collection('agents')
          .doc(agentId)
          .update({
            'hasActiveOrder': true,
            'activeOrderId': newDoc.id,
            'active_orders_count': FieldValue.increment(1),
            'status': 'delivering',
          });

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تم إسناد الطلب للمندوب $agentName بنجاح!'),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('خطأ أثناء الإسناد: $e'),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }
}
