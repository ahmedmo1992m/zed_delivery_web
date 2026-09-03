// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'rating_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'pages/marketplace_page.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'agent_tracking_map_page.dart';

class OrderTrackingPage extends StatefulWidget {
  final String orderId;

  const OrderTrackingPage({super.key, required this.orderId});

  @override
  State<OrderTrackingPage> createState() => _OrderTrackingPageState();
}

class _OrderTrackingPageState extends State<OrderTrackingPage> {
  bool _isOrderRated = false;

  // ألوان الهوية الرئيسية
  static const Color primaryDark = Color(0xFF1B233A);
  static const Color accentOrange = Color(0xFFFF7A00);
  static const Color bgGrey = Color(0xFFF7F9FC);

  @override
  void initState() {
    super.initState();
    _checkRatingStatus();
  }

  Future<void> _checkRatingStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final ratedOrders = prefs.getStringList('rated_orders') ?? [];
    setState(() {
      _isOrderRated = ratedOrders.contains(widget.orderId);
    });
  }

  int _getStatusStep(String status) {
    switch (status) {
      case 'pending':
        return 0;
      case 'accepted':
        return 1;
      case 'on_the_way':
        return 2;
      case 'completed':
        return 3;
      default:
        return 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgGrey,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text(
          'تتبع الفاتورة والطلب',
          style: TextStyle(
            color: primaryDark,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new,
            color: primaryDark,
            size: 20,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance
            .collection('orders')
            .doc(widget.orderId)
            .snapshots(),
        builder: (context, orderSnapshot) {
          if (orderSnapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: accentOrange),
            );
          }
          if (!orderSnapshot.hasData || !orderSnapshot.data!.exists) {
            return const Center(child: Text('الأوردر غير موجود.'));
          }

          final orderData = orderSnapshot.data!.data() as Map<String, dynamic>;

          final agentId = orderData['agentId'] as String?;
          final status = orderData['status'] ?? 'pending';
          final isTracking = agentId != null && status != 'completed';
          final isCancelled = status == 'canceled' || status == 'cancelled';
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(
                left: 16.0,
                right: 16.0,
                top: 16.0,
                bottom:
                    40.0, // زيادة الحافة السفلية لرفع العناصر عن أزرار النظام
              ),
              child: Column(
                children: [
                  // 1. كارت ملخص الطلب ورقم الفاتورة
                  _buildOrderHeaderCard(orderData, isCancelled),
                  const SizedBox(height: 16),

                  // 2. مؤشر حالة الطلب (Stepper)
                  if (!isCancelled) _buildStatusStepper(status),
                  if (!isCancelled) const SizedBox(height: 16),

                  if (status == 'on_the_way')
                    Padding(
                      padding: const EdgeInsets.only(top: 16.0),
                      child: _buildMapTrackingButton(context, orderData),
                    ),

                  if (!isCancelled) const SizedBox(height: 16),
                  // 3. كارت بيانات المندوب للاتصال المباشر
                  if (isTracking) _buildAgentCard(orderData),
                  if (isTracking) const SizedBox(height: 16),

                  // 4. الأصناف المطلوبة
                  _buildOrderItemsCard(orderData),
                  const SizedBox(height: 16),

                  // 5. تفاصيل الحساب والإجمالي (الفاتورة)
                  _buildBillSummaryCard(orderData),
                  const SizedBox(height: 28),

                  // 6. زر تقييم وإنهاء الخدمة
                  if (status == 'completed' && !_isOrderRated)
                    _buildRatingButton(context, orderData),
                  const SizedBox(height: 40), // مسافة أمان إضافية من الأسفل
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // --- كارت هيدر الطلب ---
  Widget _buildOrderHeaderCard(
    Map<String, dynamic> orderData,
    bool isCancelled,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'طلب #${orderData['orderNumber'] ?? 'N/A'}',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: primaryDark,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(
                        Icons.storefront,
                        size: 16,
                        color: Colors.grey,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          orderData['storeName'] ?? 'غير معروف',
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey.shade700,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: isCancelled
                      ? Colors.red.shade50
                      : accentOrange.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  isCancelled ? 'ملغي' : 'نشط',
                  style: TextStyle(
                    color: isCancelled ? Colors.red : accentOrange,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 24),
          Row(
            children: [
              const Icon(
                Icons.location_on_outlined,
                size: 18,
                color: accentOrange,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'عنوان التسليم: ${orderData['customerAddress'] ?? 'غير محدد'}',
                  style: const TextStyle(fontSize: 13, color: primaryDark),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // --- مؤشر مراحل التوصيل التفاعلي ---
  Widget _buildStatusStepper(String currentStatus) {
    int currentStep = _getStatusStep(currentStatus);

    List<Map<String, dynamic>> steps = [
      {'title': 'تم استلام الطلب', 'icon': Icons.receipt_long},
      {'title': 'جاري التجهيز', 'icon': Icons.soup_kitchen},
      {'title': 'في الطريق', 'icon': Icons.delivery_dining},
      {'title': 'تم التوصيل', 'icon': Icons.check_circle_outline},
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'حالة الطلب الحالية',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: primaryDark,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(steps.length, (index) {
              bool isPassed = index <= currentStep;
              bool isCurrent = index == currentStep;

              return Expanded(
                child: Column(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isPassed ? accentOrange : Colors.grey.shade200,
                        boxShadow: isCurrent
                            ? [
                                BoxShadow(
                                  color: accentOrange.withValues(alpha: 0.4),
                                  blurRadius: 8,
                                  spreadRadius: 2,
                                ),
                              ]
                            : [],
                      ),
                      child: Icon(
                        steps[index]['icon'] as IconData,
                        size: 20,
                        color: isPassed ? Colors.white : Colors.grey.shade500,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      steps[index]['title'] as String,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: isCurrent
                            ? FontWeight.bold
                            : FontWeight.normal,
                        color: isPassed ? primaryDark : Colors.grey.shade400,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildMapTrackingButton(
    BuildContext context,
    Map<String, dynamic> orderData,
  ) {
    final expectedTime = orderData['expectedDeliveryTime'] as Timestamp?;
    String etaText = "غير محدد";

    if (expectedTime != null) {
      final date = expectedTime.toDate();
      int hour = date.hour;
      final minute = date.minute.toString().padLeft(2, '0');
      final amPm = hour >= 12 ? 'م' : 'ص';
      hour = hour > 12 ? hour - 12 : (hour == 0 ? 12 : hour);
      etaText = '$hour:$minute $amPm';
    }

    return SizedBox(
      width: double.infinity,
      height: 55,
      child: ElevatedButton(
        onPressed: () {
          final storeGeo = orderData['storeLocation'] as GeoPoint?;
          final customerGeo = orderData['customerLocation'] as GeoPoint?;
          // في ملف OrderTrackingPage عند ضغط الزر:
          final agentIdentifier =
              orderData['agentPhone'] ?? orderData['agentId'];

          if (storeGeo != null &&
              customerGeo != null &&
              agentIdentifier != null) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => AgentTrackingMapPage(
                  orderId: widget.orderId,
                  agentId: agentIdentifier.toString(),
                  storeLat: storeGeo.latitude,
                  storeLng: storeGeo.longitude,
                  customerLat: customerGeo.latitude,
                  customerLng: customerGeo.longitude,
                  expectedDeliveryTime: expectedTime,
                ),
              ),
            );
          }
        },
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryDark,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          elevation: 4,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.map, color: accentOrange, size: 24),
            const SizedBox(width: 12),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'تتبع المندوب على الخريطة',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                Text(
                  'الوقت المتوقع: $etaText',
                  style: TextStyle(
                    color: Colors.white.withAlpha(200),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // --- كارت المندوب والتواصل ---
  Widget _buildAgentCard(Map<String, dynamic> orderData) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.blue.shade100),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: primaryDark.withValues(alpha: 0.08),
            child: const Icon(Icons.person, color: primaryDark, size: 28),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'مندوب التوصيل',
                  style: TextStyle(fontSize: 11, color: Colors.grey),
                ),
                Text(
                  orderData['agentName'] ?? 'غير متاح',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: primaryDark,
                  ),
                ),
              ],
            ),
          ),
          if (orderData['agentPhone'] != null &&
              (orderData['agentPhone'] as String).isNotEmpty)
            Row(
              children: [
                IconButton.filledTonal(
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.green.shade50,
                  ),
                  icon: const Icon(Icons.call, color: Colors.green, size: 20),
                  onPressed: () async {
                    final phone = orderData['agentPhone'];
                    final uri = Uri(scheme: 'tel', path: phone);
                    if (await canLaunchUrl(uri)) {
                      await launchUrl(uri);
                    }
                  },
                ),
                const SizedBox(width: 6),
                IconButton.filledTonal(
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.green.shade50,
                  ),
                  icon: const FaIcon(
                    FontAwesomeIcons.whatsapp,
                    color: Colors.green,
                    size: 20,
                  ),
                  onPressed: () async {
                    String phone = orderData['agentPhone']
                        .toString()
                        .replaceAll('+', '')
                        .replaceAll(' ', '')
                        .trim();

                    if (!phone.startsWith('20')) {
                      phone = '20$phone';
                    }

                    final whatsappUrl = Uri.parse('https://wa.me/$phone');

                    if (await canLaunchUrl(whatsappUrl)) {
                      await launchUrl(
                        whatsappUrl,
                        mode: LaunchMode.externalApplication,
                      );
                    }
                  },
                ),
              ],
            ),
        ],
      ),
    );
  }

  // --- كارت أصناف الطلب ---
  Widget _buildOrderItemsCard(Map<String, dynamic> orderData) {
    final items = orderData['items'] as List<dynamic>? ?? [];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'الأصناف المطلوبة',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: primaryDark,
            ),
          ),
          const SizedBox(height: 12),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: items.length,
            separatorBuilder: (context, index) => const Divider(height: 20),
            itemBuilder: (context, index) {
              final item = items[index];
              final itemPrice = (item['priceOriginal'] ?? 0.0).toDouble();
              final itemQuantity = (item['quantity'] ?? 0).toInt();
              final itemSubtotal = itemPrice * itemQuantity;
              final itemSize = item['size'] ?? 'عادي';
              final itemAddons = item['addons'] as List<dynamic>? ?? [];

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: bgGrey,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${itemQuantity}x',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: accentOrange,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item['name'] ?? '',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: primaryDark,
                          ),
                        ),
                        Text(
                          'الحجم: $itemSize | السعر: ${itemPrice.toStringAsFixed(2)} ج.م',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        if (itemAddons.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              'إضافات: ${itemAddons.map((e) => e['name']).join(', ')}',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.indigo.shade400,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Text(
                    '${itemSubtotal.toStringAsFixed(2)} ج.م',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: primaryDark,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  // --- كارت الفاتورة والملخص المالي ---
  Widget _buildBillSummaryCard(Map<String, dynamic> orderData) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'تفاصيل الفاتورة',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: primaryDark,
            ),
          ),
          const SizedBox(height: 12),
          _buildBillRow(
            'مجموع الأصناف',
            '${(orderData['totalItemsPrice'] ?? 0.0).toStringAsFixed(2)} ج.م',
          ),
          const SizedBox(height: 8),
          _buildBillRow(
            'رسوم التوصيل',
            '${(orderData['deliveryFee'] ?? 0.0).toStringAsFixed(2)} ج.م',
          ),
          const Divider(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'المبلغ الإجمالي',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: primaryDark,
                ),
              ),
              Text(
                '${(orderData['grandTotal'] ?? 0.0).toStringAsFixed(2)} ج.م',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                  color: Colors.green,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBillRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
        ),
        Text(value, style: const TextStyle(fontSize: 13, color: primaryDark)),
      ],
    );
  }

  // --- زر إنهاء الخدمة والتقييم ---
  Widget _buildRatingButton(
    BuildContext context,
    Map<String, dynamic> orderData,
  ) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: ElevatedButton.icon(
        onPressed: () async {
          await showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (_) => RatingDialog(
              storeId: orderData['store_id'],
              orderId: widget.orderId,
            ),
          );

          final prefs = await SharedPreferences.getInstance();
          final ratedOrders = prefs.getStringList('rated_orders') ?? [];
          if (!ratedOrders.contains(widget.orderId)) {
            ratedOrders.add(widget.orderId);
            await prefs.setStringList('rated_orders', ratedOrders);
          }
          await prefs.remove('active_order_id');
          await prefs.remove('active_store_id');

          if (mounted) {
            setState(() {
              _isOrderRated = true;
            });
          }
          if (context.mounted) {
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(builder: (context) => const MarketplacePage()),
              (Route<dynamic> route) => false,
            );
          }
        },
        icon: const Icon(Icons.star_rate_rounded, color: Colors.white),
        label: const Text(
          'تقييم الخدمة وإغلاق الفاتورة',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.green,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          elevation: 2,
        ),
      ),
    );
  }
}
