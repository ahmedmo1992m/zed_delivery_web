// ignore_for_file: use_build_context_synchronously
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:logger/logger.dart';
import 'package:zed/agent_map_screen.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:rxdart/rxdart.dart';
import 'package:cloud_functions/cloud_functions.dart';

// 🎨 الألوان الموحدة لهوية بنجز بناءً على الشعار
class BngezTheme {
  static const Color primaryNavy = Color(0xFF0F172A); // كحلي غامق
  static const Color accentOrange = Color(0xFFFF6600); // برتقالي حيوي
  static const Color backgroundLight = Color(0xFFF8FAFC); // خلفية فاتحة
}

// 🛡️ ويدجت للاحتفاظ بحالة التبويب منعاً لإعادة البناء واختفاء العناصر أثناء التنقل
class KeepAliveWrapper extends StatefulWidget {
  final Widget child;
  const KeepAliveWrapper({super.key, required this.child});

  @override
  State<KeepAliveWrapper> createState() => _KeepAliveWrapperState();
}

class _KeepAliveWrapperState extends State<KeepAliveWrapper>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class OrderCountdownWidget extends StatefulWidget {
  final DateTime createdAt;
  final DateTime? acceptedAt;
  final String status;

  const OrderCountdownWidget({
    super.key,
    required this.createdAt,
    this.acceptedAt,
    required this.status,
  });

  @override
  State<OrderCountdownWidget> createState() => _OrderCountdownWidgetState();
}

class _OrderCountdownWidgetState extends State<OrderCountdownWidget> {
  Timer? _timer;
  String _displayText = '';

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      _updateCountdown();
    });
    _updateCountdown();
  }

  void _updateCountdown() {
    final now = DateTime.now();
    DateTime? startTime;

    if (widget.status == 'pending') {
      startTime = widget.createdAt;
      _displayText = 'انتظار منذ: ';
    } else if (widget.status == 'accepted' && widget.acceptedAt != null) {
      startTime = widget.acceptedAt!;
      _displayText = 'منذ القبول: ';
    } else {
      _timer?.cancel();
      _displayText = widget.status == 'completed' ? 'تم التسليم' : 'انتهى';
      if (mounted) setState(() {});
      return;
    }

    final elapsed = now.difference(startTime);

    if (mounted) {
      setState(() {
        _displayText =
            '${_displayText.split(':').first}: '
            '${elapsed.inMinutes.toString().padLeft(2, '0')}:'
            '${elapsed.inSeconds.remainder(60).toString().padLeft(2, '0')}';
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final startTime = widget.status == 'pending'
        ? widget.createdAt
        : (widget.acceptedAt ?? widget.createdAt);
    final elapsed = DateTime.now().difference(startTime);

    bool isLate = elapsed.inMinutes >= 20;
    Color countdownColor = isLate ? Colors.red : BngezTheme.accentOrange;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          isLate ? Icons.warning_amber_rounded : Icons.timer_outlined,
          color: countdownColor,
          size: 20,
        ),
        const SizedBox(width: 8),
        Text(
          _displayText,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: countdownColor,
          ),
        ),
      ],
    );
  }
}

class ManagerPendingOrdersPage extends StatefulWidget {
  final String managerId;

  const ManagerPendingOrdersPage({super.key, required this.managerId});

  @override
  State<ManagerPendingOrdersPage> createState() =>
      _ManagerPendingOrdersPageState();
}

class _ManagerPendingOrdersPageState extends State<ManagerPendingOrdersPage> {
  final Logger _logger = Logger();
  final TextEditingController _searchAgentController = TextEditingController();
  String _currentAgentSearchQuery = '';

  late Stream<List<QuerySnapshot>> _pendingOrdersStream;
  late Stream<List<QuerySnapshot>> _acceptedOrdersStream;
  late Stream<int> _pendingCountStream;
  late Stream<int> _acceptedCountStream;

  @override
  void initState() {
    super.initState();
    _pendingOrdersStream = _getOrderStream('pending');
    _acceptedOrdersStream = _getOrderStream('accepted');
    _pendingCountStream = _buildOrderCountStream('pending');
    _acceptedCountStream = _buildOrderCountStream('accepted');
  }

  @override
  void dispose() {
    _searchAgentController.dispose();
    super.dispose();
  }

  DateTime? _parseTimestamp(dynamic timestampData) {
    if (timestampData is Timestamp) {
      return timestampData.toDate();
    }
    return null;
  }

  // 🧮 دالة لتنسيق الأرقام والفلوس (رقمين عشريين كحد أقصى أو إخفاء الصفر الزائد)
  String _formatCurrency(dynamic value) {
    if (value == null || value is! num) return '0';
    double number = value.toDouble();

    // لو الرقم صحيح تماماً (بدون قروش)، اظهره بدون علامة عشرية (مثال: 100)
    if (number == number.truncateToDouble()) {
      return number.toInt().toString();
    }
    // لو فيه قروش أو كسور (زي .5 أو .75 أو .33)، اثبت على رقمين عشريين بدقة بدون تقريب يغير القيمة الحقيقية
    else {
      return number.toStringAsFixed(2);
    }
  }

  // 💳 دالة لعرض شارة طريقة الدفع (كاش أو أونلاين/فودافون كاش)
  Widget _buildPaymentStatusBadge(Map<String, dynamic> orderData) {
    final String paymentMethod = orderData['paymentMethod'] ?? 'cash';
    final String? vfCashNum = orderData['vodafoneCashNumber'];

    final bool isOnline =
        paymentMethod == 'vodafone_cash' || paymentMethod == 'online';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isOnline ? Colors.purple.shade50 : Colors.green.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isOnline ? Colors.purple.shade300 : Colors.green.shade300,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isOnline ? Icons.account_balance_wallet : Icons.payments,
                size: 18,
                color: isOnline ? Colors.purple : Colors.green,
              ),
              const SizedBox(width: 6),
              Text(
                isOnline
                    ? 'طريقة الدفع: فودافون كاش (أونلاين)'
                    : 'طريقة الدفع: كاش (عند الاستلام)',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: isOnline
                      ? Colors.purple.shade800
                      : Colors.green.shade800,
                ),
              ),
            ],
          ),
          if (isOnline && vfCashNum != null && vfCashNum.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '📱 رقم المحول منه: $vfCashNum',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.purple.shade900,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // 🌟 ديالوج احترافي ومرن لعرض تفاصيل الأصناف والطلبات للمحل
  void _showOrderDetailsDialog(
    BuildContext context,
    Map<String, dynamic> orderData,
    List<dynamic> orderItems,
  ) {
    final double profitPercentage = (orderData['profitPercentage'] is num)
        ? (orderData['profitPercentage'] as num).toDouble()
        : 0.0;

    final num totalStorePayout = orderData['totalStorePayout'] ?? 0;
    final num productsTotal =
        orderData['productsTotal'] ?? orderData['subtotal'] ?? 0;
    final num deliveryFee = orderData['deliveryFee'] ?? 0;
    final num finalTotal =
        orderData['finalTotal'] ?? (productsTotal + deliveryFee);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        titlePadding: EdgeInsets.zero,
        title: Container(
          padding: const EdgeInsets.all(16),
          decoration: const BoxDecoration(
            color: BngezTheme.primaryNavy,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
            ),
          ),
          child: Row(
            children: [
              const Icon(Icons.restaurant_menu, color: BngezTheme.accentOrange),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'تفاصيل الأصناف (${orderItems.length})',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (profitPercentage > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: BngezTheme.accentOrange,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'النسبة: ${(profitPercentage * 100).toStringAsFixed(0)}%',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
        ),
        content: SizedBox(
          width: MediaQuery.of(context).size.width * 0.85,
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...orderItems.map<Widget>((item) {
                  if (item is! Map<String, dynamic>) {
                    return const SizedBox.shrink();
                  }

                  final String name = item['name'] ?? 'صنف غير مسمى';
                  final String? size = item['size'];
                  final int quantity = (item['quantity'] is num)
                      ? (item['quantity'] as num).toInt()
                      : 1;

                  final double customerSubtotal = (item['subtotal'] is num)
                      ? (item['subtotal'] as num).toDouble()
                      : ((item['priceOriginal'] is num)
                            ? (item['priceOriginal'] as num).toDouble() *
                                  quantity
                            : 0.0);

                  final double storeSubtotal = profitPercentage > 0
                      ? customerSubtotal / (1 + profitPercentage)
                      : customerSubtotal;

                  final List<dynamic> addons = item['addons'] is List
                      ? item['addons']
                      : [];
                  final String? imageUrl = item['imageUrl'];

                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (imageUrl != null && imageUrl.isNotEmpty)
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.network(
                                  imageUrl,
                                  width: 55,
                                  height: 55,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => Container(
                                    width: 55,
                                    height: 55,
                                    color: Colors.grey.shade200,
                                    child: const Icon(
                                      Icons.fastfood,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ),
                              )
                            else
                              Container(
                                width: 55,
                                height: 55,
                                decoration: BoxDecoration(
                                  color: BngezTheme.accentOrange.withValues(
                                    alpha: 0.1,
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(
                                  Icons.fastfood,
                                  color: BngezTheme.accentOrange,
                                ),
                              ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14.5,
                                      color: BngezTheme.primaryNavy,
                                    ),
                                  ),
                                  if (size != null &&
                                      size.trim().isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Row(
                                      children: [
                                        const Icon(
                                          Icons.straighten,
                                          size: 13,
                                          color: Colors.blueGrey,
                                        ),
                                        const SizedBox(width: 4),
                                        Expanded(
                                          child: Text(
                                            'الحجم: ${size.trim()}',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: Colors.blueGrey,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: BngezTheme.accentOrange,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '× $quantity',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ],
                        ),

                        if (addons.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          const Text(
                            '➕ الإضافات:',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: Colors.black54,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Wrap(
                            spacing: 5,
                            runSpacing: 3,
                            children: addons.map<Widget>((addon) {
                              if (addon is! Map<String, dynamic>) {
                                return const SizedBox.shrink();
                              }
                              final addonName = addon['name'] ?? '';
                              final addonPrice = addon['price'] ?? 0;
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.orange.shade50,
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(
                                    color: Colors.orange.shade200,
                                  ),
                                ),
                                child: Text(
                                  '$addonName (+$addonPriceج.م)',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.orange.shade900,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ],

                        const SizedBox(height: 8),
                        const Divider(height: 1, color: Colors.black12),
                        const SizedBox(height: 6),

                        Container(
                          padding: const EdgeInsets.symmetric(
                            vertical: 6,
                            horizontal: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.grey.shade300),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              Column(
                                children: [
                                  const Text(
                                    '🏪 للمحل (قبل النسبة)',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: Colors.grey,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${_formatCurrency(storeSubtotal)} ج.م',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.blue,
                                    ),
                                  ),
                                ],
                              ),
                              Container(
                                height: 20,
                                width: 1,
                                color: Colors.grey.shade300,
                              ),
                              Column(
                                children: [
                                  const Text(
                                    '👤 للعميل (بعد النسبة)',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: Colors.grey,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${_formatCurrency(customerSubtotal)} ج.م',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.green,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }),

                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: BngezTheme.primaryNavy.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: BngezTheme.primaryNavy.withValues(alpha: 0.12),
                    ),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'إجمالي مستحق للمحل:',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '${_formatCurrency(totalStorePayout)} ج.م',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: Colors.blue,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'عمولة التطبيق (${(profitPercentage * 100).toStringAsFixed(0)}%):',
                            style: const TextStyle(fontSize: 12),
                          ),
                          Text(
                            '${_formatCurrency((productsTotal - totalStorePayout))} ج.م',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.orange,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'إجمالي المنتجات (للعميل):',
                            style: TextStyle(fontSize: 12),
                          ),
                          Text(
                            '${_formatCurrency(productsTotal)} ج.م',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'رسوم التوصيل:',
                            style: TextStyle(fontSize: 12),
                          ),
                          Text(
                            '${_formatCurrency(deliveryFee)} ج.م',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                      const Divider(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'المبلغ المطلوب من العميل:',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: BngezTheme.primaryNavy,
                            ),
                          ),
                          Text(
                            '${_formatCurrency(finalTotal)} ج.م',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Colors.green,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(
              backgroundColor: BngezTheme.accentOrange,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            ),
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'إغلاق',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ✏️ دالة تعديل الأوردر من قِبل المدير وحفظه في Cloud Firestore
  void _showEditOrderDialog(
    String orderId,
    String collection,
    Map<String, dynamic> orderData,
  ) {
    final bool isStoreOrder = (collection == 'orders');

    final TextEditingController customerPhoneCtrl = TextEditingController(
      text: orderData['customerPhone'] ?? '',
    );
    final TextEditingController customerNotesCtrl = TextEditingController(
      text: isStoreOrder
          ? (orderData['customerNotes'] ?? '')
          : (orderData['orderDescription'] ?? ''),
    );
    final TextEditingController storePhoneCtrl = TextEditingController(
      text: orderData['storePhone'] ?? '',
    );

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'تعديل بيانات الطلب',
          style: TextStyle(
            color: BngezTheme.primaryNavy,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: customerPhoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'رقم هاتف العميل',
                  focusedBorder: UnderlineInputBorder(
                    borderSide: BorderSide(color: BngezTheme.accentOrange),
                  ),
                ),
              ),
              if (isStoreOrder)
                TextField(
                  controller: storePhoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'رقم هاتف المحل',
                    focusedBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: BngezTheme.accentOrange),
                    ),
                  ),
                ),
              TextField(
                controller: customerNotesCtrl,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: isStoreOrder
                      ? 'ملاحظات العميل'
                      : 'وصف/ملاحظات الطلب',
                  focusedBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: BngezTheme.accentOrange),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: BngezTheme.accentOrange,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () async {
              try {
                Map<String, dynamic> updateData = {
                  'customerPhone': customerPhoneCtrl.text.trim(),
                };

                if (isStoreOrder) {
                  updateData['customerNotes'] = customerNotesCtrl.text.trim();
                  updateData['storePhone'] = storePhoneCtrl.text.trim();
                } else {
                  updateData['orderDescription'] = customerNotesCtrl.text
                      .trim();
                }

                await FirebaseFirestore.instance
                    .collection(collection)
                    .doc(orderId)
                    .update(updateData);

                if (!mounted) return;
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('✅ تم تحديث بيانات الطلب بنجاح!'),
                  ),
                );
              } catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text('❌ خطأ في التعديل: $e')));
              }
            },
            child: const Text(
              'حفظ التعديلات',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPhoneTextWithIcon(String label, String? phone) {
    final String phoneStr = phone?.toString().trim() ?? '';
    if (phoneStr.isEmpty || phoneStr == 'غير متاح') {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4.0),
        child: Text('$label: غير متاح'),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$label: $phoneStr'),
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.phone, color: Colors.green, size: 22),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            tooltip: 'اتصال عبر الهاتف',
            onPressed: () async {
              final Uri launchUri = Uri(scheme: 'tel', path: phoneStr);
              if (await canLaunchUrl(launchUri)) {
                await launchUrl(launchUri);
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSmartDescription(
    BuildContext context,
    String label,
    String? text,
  ) {
    final String content = text ?? 'لا يوجد';
    final RegExp phoneRegExp = RegExp(r'\b01[0125]\d{8}\b');
    final defaultStyle = DefaultTextStyle.of(context).style;

    if (!phoneRegExp.hasMatch(content)) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2.0),
        child: Text('$label: $content'),
      );
    }

    List<InlineSpan> spans = [];
    int lastMatchEnd = 0;

    for (final match in phoneRegExp.allMatches(content)) {
      if (match.start > lastMatchEnd) {
        spans.add(TextSpan(text: content.substring(lastMatchEnd, match.start)));
      }

      final phoneNumber = match.group(0)!;
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: InkWell(
            onTap: () async {
              final Uri launchUri = Uri(scheme: 'tel', path: phoneNumber);
              if (await canLaunchUrl(launchUri)) {
                await launchUrl(launchUri);
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.green.shade300),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.phone, size: 14, color: Colors.green),
                  const SizedBox(width: 4),
                  Text(
                    phoneNumber,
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
        ),
      );

      lastMatchEnd = match.end;
    }

    if (lastMatchEnd < content.length) {
      spans.add(TextSpan(text: content.substring(lastMatchEnd)));
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.0),
      child: RichText(
        text: TextSpan(
          style: defaultStyle.copyWith(fontSize: 14),
          children: [
            TextSpan(
              text: '$label: ',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            ...spans,
          ],
        ),
      ),
    );
  }

  Stream<int> _buildOrderCountStream(String status) {
    return Rx.combineLatest2(
      FirebaseFirestore.instance
          .collection('orders')
          .where('status', isEqualTo: status)
          .where('manager_id', isEqualTo: widget.managerId)
          .snapshots(),
      FirebaseFirestore.instance
          .collection('client_orders')
          .where('status', isEqualTo: status)
          .where('manager_id', isEqualTo: widget.managerId)
          .snapshots(),
      (QuerySnapshot orders, QuerySnapshot clientOrders) {
        return orders.docs.length + clientOrders.docs.length;
      },
    ).asBroadcastStream();
  }

  Widget _buildTabWithCount(String title, String status) {
    return StreamBuilder<int>(
      stream: status == 'pending' ? _pendingCountStream : _acceptedCountStream,
      builder: (context, snapshot) {
        final count = snapshot.data ?? 0;
        final color = count > 0 ? BngezTheme.accentOrange : Colors.white24;
        final textColor = count > 0 ? Colors.white : Colors.white70;

        return Tab(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
              if (count > 0)
                Container(
                  margin: const EdgeInsets.only(left: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    count.toString(),
                    style: TextStyle(
                      color: textColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _assignOrderToAgent(
    String orderId,
    String orderCollection,
    String newAgentId,
    String newAgentName,
    String newAgentPhone,
  ) async {
    try {
      DocumentReference orderRef = FirebaseFirestore.instance
          .collection(orderCollection)
          .doc(orderId);
      DocumentSnapshot orderSnapshot = await orderRef.get();

      if (!orderSnapshot.exists || orderSnapshot.data() == null) {
        throw Exception('بيانات الطلب غير موجودة أو غير صالحة.');
      }

      final orderData = orderSnapshot.data() as Map<String, dynamic>;
      final String? oldAgentId = orderData['agentId'];

      WriteBatch batch = FirebaseFirestore.instance.batch();

      if (oldAgentId != null && oldAgentId != newAgentId) {
        DocumentReference oldAgentRef = FirebaseFirestore.instance
            .collection('agents')
            .doc(oldAgentId);
        batch.update(oldAgentRef, {
          'active_orders_count': FieldValue.increment(-1),
        });
      }

      batch.update(orderRef, {
        'status': 'accepted',
        'agentId': newAgentId,
        'agentName': newAgentName,
        'agentPhone': newAgentPhone,
        'assignedAgentPhone': newAgentPhone,
        'acceptedAt': FieldValue.serverTimestamp(),
        'isManagerAssigned': true,
      });

      DocumentReference newAgentRef = FirebaseFirestore.instance
          .collection('agents')
          .doc(newAgentId);
      batch.update(newAgentRef, {
        'active_orders_count': FieldValue.increment(1),
      });

      await batch.commit();

      DocumentSnapshot agentSnapshot = await newAgentRef.get();
      if (agentSnapshot.exists) {
        String? fcmToken = agentSnapshot.get('fcmToken');
        if (fcmToken != null && fcmToken.isNotEmpty) {
          try {
            await FirebaseFunctions.instance
                .httpsCallable('sendAssignedNotification')
                .call({'agentToken': fcmToken, 'orderId': orderId});
          } catch (e) {
            _logger.e('خطأ في إرسال الإشعار: $e');
          }
        }
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('✅ تم إسناد الطلب بنجاح للمندوب $newAgentName!'),
        ),
      );
    } catch (e) {
      _logger.e('Error assigning order: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('❌ حدث خطأ أثناء إسناد الطلب: $e')),
      );
    }
  }

  Future<void> _cancelOrder(String orderId, String orderCollection) async {
    bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('تأكيد الإلغاء'),
        content: const Text('هل أنت متأكد من رغبتك في إلغاء هذا الطلب؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('لا', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('نعم', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await FirebaseFirestore.instance
            .collection(orderCollection)
            .doc(orderId)
            .update({
              'status': 'canceled',
              'canceledAt': FieldValue.serverTimestamp(),
            });

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('✅ تم إلغاء الطلب بنجاح!')),
        );
      } catch (e) {
        _logger.e('Error canceling order: $e');
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('❌ حدث خطأ أثناء إلغاء الطلب: $e')),
        );
      }
    }
  }

  void _showAssignAgentDialog(
    String orderId,
    String orderCollection,
    String orderTitle,
  ) {
    _searchAgentController.clear();
    _currentAgentSearchQuery = '';

    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              title: Text(
                'إسناد الطلب: $orderTitle',
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: BngezTheme.primaryNavy,
                ),
              ),
              content: SizedBox(
                width: double.maxFinite,
                height: MediaQuery.of(context).size.height * 0.6,
                child: Column(
                  children: [
                    TextField(
                      controller: _searchAgentController,
                      onChanged: (value) {
                        setDialogState(() {
                          _currentAgentSearchQuery = value.toLowerCase().trim();
                        });
                      },
                      decoration: InputDecoration(
                        labelText: 'ابحث عن مندوب بالاسم أو التليفون',
                        prefixIcon: const Icon(
                          Icons.search,
                          color: BngezTheme.accentOrange,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: BngezTheme.accentOrange,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: StreamBuilder<QuerySnapshot>(
                        stream: FirebaseFirestore.instance
                            .collection('agents')
                            .where('manager_id', isEqualTo: widget.managerId)
                            .where('isOnline', isEqualTo: true)
                            .snapshots(),
                        builder: (context, snapshot) {
                          if (snapshot.connectionState ==
                              ConnectionState.waiting) {
                            return const Center(
                              child: CircularProgressIndicator(
                                color: BngezTheme.accentOrange,
                              ),
                            );
                          }
                          if (snapshot.hasError) {
                            return Center(
                              child: Text(
                                'خطأ في تحميل المناديب: ${snapshot.error}',
                              ),
                            );
                          }
                          if (!snapshot.hasData ||
                              snapshot.data!.docs.isEmpty) {
                            return const Center(
                              child: Text('لا يوجد مناديب متاحون حالياً.'),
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
                            final agentId = doc.id.toLowerCase();

                            return agentName.contains(
                                  _currentAgentSearchQuery,
                                ) ||
                                agentPhone.contains(_currentAgentSearchQuery) ||
                                agentId.contains(_currentAgentSearchQuery);
                          }).toList();

                          if (filteredAgents.isEmpty) {
                            return const Center(
                              child: Text('لا يوجد مناديب مطابقون للبحث.'),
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
                              bool isOnline = agentData['isOnline'] ?? false;
                              final int activeOrdersCount =
                                  (agentData['active_orders_count'] as num?)
                                      ?.toInt() ??
                                  0;

                              return Card(
                                margin: const EdgeInsets.symmetric(
                                  vertical: 4.0,
                                ),
                                elevation: 2,
                                child: ListTile(
                                  title: Text(
                                    '$agentName (ID: ${agent.id})',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _buildPhoneTextWithIcon(
                                        'رقم الهاتف',
                                        agentPhone,
                                      ),
                                      Text(
                                        'الحالة: ${isOnline ? 'متصل' : 'غير متصل'} ${isOnline ? (activeOrdersCount > 0 ? '(أوردرات نشطة: $activeOrdersCount)' : '(بدون أوردر)') : ''}',
                                        style: TextStyle(
                                          color: isOnline
                                              ? (activeOrdersCount > 0
                                                    ? Colors.orange
                                                    : Colors.green)
                                              : Colors.red,
                                        ),
                                      ),
                                    ],
                                  ),
                                  onTap: () async {
                                    bool confirmAssign =
                                        await showDialog<bool>(
                                          context: context,
                                          builder: (confirmCtx) => AlertDialog(
                                            title: const Text(
                                              'تأكيد إسناد الطلب',
                                            ),
                                            content: Text(
                                              'هل أنت متأكد من إسناد الطلب هذا للمندوب $agentName؟',
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed: () => Navigator.pop(
                                                  confirmCtx,
                                                  false,
                                                ),
                                                child: const Text('إلغاء'),
                                              ),
                                              ElevatedButton(
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor:
                                                      BngezTheme.accentOrange,
                                                ),
                                                onPressed: () => Navigator.pop(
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
                                      await _assignOrderToAgent(
                                        orderId,
                                        orderCollection,
                                        agent.id,
                                        agentName,
                                        agentPhone,
                                      );
                                      if (!mounted) return;
                                      Navigator.pop(dialogContext);
                                    }
                                  },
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
                    style: TextStyle(color: Colors.grey),
                  ),
                  onPressed: () => Navigator.of(dialogContext).pop(),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: BngezTheme.backgroundLight,
        appBar: AppBar(
          title: const Text(
            'إدارة الطلبات',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          backgroundColor: BngezTheme.primaryNavy,
          elevation: 0,
          actions: [
            IconButton(
              icon: const Icon(Icons.map, color: Colors.white),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) =>
                        AgentMapScreen(managerId: widget.managerId),
                  ),
                );
              },
              tooltip: 'عرض المناديب على الخريطة',
            ),
          ],
          bottom: TabBar(
            indicatorColor: BngezTheme.accentOrange,
            indicatorWeight: 4,
            labelStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            tabs: [
              _buildTabWithCount('الطلبات المعلقة ⏳', 'pending'),
              _buildTabWithCount('الطلبات المقبولة 🛵', 'accepted'),
            ],
          ),
        ),
        body: Directionality(
          textDirection: TextDirection.rtl,
          child: TabBarView(
            children: [
              KeepAliveWrapper(child: _buildMergedOrderList('pending')),
              KeepAliveWrapper(
                child: _buildMergedOrderList('accepted', showAgent: true),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMergedOrderList(String status, {bool showAgent = false}) {
    return StreamBuilder<List<QuerySnapshot>>(
      stream: status == 'pending'
          ? _pendingOrdersStream
          : _acceptedOrdersStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: BngezTheme.accentOrange),
          );
        }
        if (snapshot.hasError) {
          return Center(child: Text('خطأ: ${snapshot.error}'));
        }
        if (!snapshot.hasData) return const SizedBox();

        // 1. تجميع كل الـ documents من الـ streams المختلفة
        List<QueryDocumentSnapshot> allDocs = [];
        for (var querySnapshot in snapshot.data!) {
          allDocs.addAll(querySnapshot.docs);
        }

        // 2. فلترة العناصر للتأكد من عدم وجود عناصر تالفة أو غير صالحة
        allDocs = allDocs.where((doc) {
          return doc.exists && doc.data() != null;
        }).toList();

        // 3. الترتيب (Sorting)
        allDocs.sort((a, b) {
          var dataA = a.data() as Map<String, dynamic>? ?? {};
          var dataB = b.data() as Map<String, dynamic>? ?? {};
          Timestamp? timeA = dataA['timestamp'] is Timestamp
              ? dataA['timestamp']
              : null;
          Timestamp? timeB = dataB['timestamp'] is Timestamp
              ? dataB['timestamp']
              : null;

          if (timeA == null && timeB == null) return 0;
          if (timeA == null) return 1;
          if (timeB == null) return -1;
          return timeB.compareTo(timeA);
        });

        if (allDocs.isEmpty) {
          return Center(child: Text('لا توجد طلبات $status حاليًا.'));
        }

        return ListView.builder(
          key: PageStorageKey('list_$status'),
          physics: const AlwaysScrollableScrollPhysics(),
          itemCount: allDocs.length,
          itemBuilder: (context, index) {
            // 🛡️ حماية إضافية: التأكد أن الـ index في النطاق الصحيح تماماً للقائمة الحالية
            if (index >= allDocs.length) {
              return const SizedBox.shrink();
            }

            var order = allDocs[index];

            // تأكيد إضافي أن الـ document موجودة وصالحة
            if (!order.exists) {
              return const SizedBox.shrink();
            }

            var orderData = order.data() as Map<String, dynamic>?;
            if (orderData == null) {
              return const SizedBox.shrink();
            }

            String collection = order.reference.parent.id;

            String title;
            double deliveryPrice;
            List<Widget> destinationsWidgets = [];

            DateTime? createdAt = _parseTimestamp(orderData['timestamp']);
            DateTime? acceptedAt = _parseTimestamp(orderData['acceptedAt']);
            String orderStatus = orderData['status'] ?? 'pending';

            if (collection == 'orders') {
              String sourceName = orderData['storeName'] ?? 'غير معروف';
              String sourceRegion = orderData['storeRegion'] ?? 'غير معروف';
              List<dynamic> orderItems = orderData['items'] ?? [];
              deliveryPrice = (orderData['deliveryFee'] is num)
                  ? orderData['deliveryFee'].toDouble()
                  : 0.0;

              title = 'طلب محل: $sourceName - $sourceRegion';

              destinationsWidgets.add(
                ExpansionTile(
                  title: const Text(
                    'بيانات المحل',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4.0),
                      child: Text('اسم المحل: $sourceName ($sourceRegion)'),
                    ),
                    _buildPhoneTextWithIcon(
                      'هاتف المحل',
                      orderData['storePhone'],
                    ),
                    _buildSmartDescription(
                      context,
                      'عنوان المحل',
                      orderData['storeAddress'],
                    ),
                  ],
                ),
              );

              destinationsWidgets.add(
                ExpansionTile(
                  title: const Text(
                    'بيانات العميل',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4.0),
                      child: Text(
                        'اسم العميل: ${orderData['customerName'] ?? 'غير معروف'}',
                      ),
                    ),
                    _buildPhoneTextWithIcon(
                      'رقم الهاتف',
                      orderData['customerPhone'],
                    ),
                    _buildSmartDescription(
                      context,
                      'عنوان التوصيل',
                      orderData['customerAddress'],
                    ),
                    _buildSmartDescription(
                      context,
                      'ملاحظات العميل',
                      orderData['customerNotes'],
                    ),
                  ],
                ),
              );

              // 🚀 زر "تفاصيل الاوردر" الاحترافي لفتح الديالوج بدلاً من العرض المباشر
              destinationsWidgets.add(
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 8.0,
                    horizontal: 4.0,
                  ),
                  child: ElevatedButton.icon(
                    onPressed: () =>
                        _showOrderDetailsDialog(context, orderData, orderItems),
                    icon: const Icon(
                      Icons.receipt_long,
                      color: Colors.white,
                      size: 20,
                    ),
                    label: Text(
                      'تفاصيل الاوردر (${orderItems.length} أصناف)',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: BngezTheme.primaryNavy,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 45),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              );
            } else {
              deliveryPrice = (orderData['deliveryPrice'] is num)
                  ? orderData['deliveryPrice'].toDouble()
                  : 0.0;

              title =
                  'طلب توصيل: ${orderData['storeAddress'] ?? 'عنوان غير معروف'}';

              destinationsWidgets.add(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildSmartDescription(
                      context,
                      'الراسل',
                      orderData['storeAddress'],
                    ),
                    _buildSmartDescription(
                      context,
                      'المستلم',
                      orderData['customerAddress'],
                    ),
                    _buildSmartDescription(
                      context,
                      'وصف الطلب',
                      orderData['orderDescription'],
                    ),
                    Text(
                      '💰 سعر التوصيل: ${deliveryPrice.toInt()} جنيه',
                      style: const TextStyle(
                        color: BngezTheme.accentOrange,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              );
            }

            return Card(
              margin: const EdgeInsets.symmetric(
                vertical: 8.0,
                horizontal: 12.0,
              ),
              elevation: 4,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // 🏷️ تفعيل ظهور رقم الأوردر في أعلى الكارت
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: BngezTheme.accentOrange.withValues(
                              alpha: 0.1,
                            ),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: BngezTheme.accentOrange),
                          ),
                          child: Text(
                            'أوردر #${orderData['orderNumber'] ?? '---'}',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: BngezTheme.accentOrange,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.edit_note,
                            color: BngezTheme.accentOrange,
                            size: 28,
                          ),
                          tooltip: 'تعديل بيانات الطلب',
                          onPressed: () => _showEditOrderDialog(
                            order.id,
                            collection,
                            orderData,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: BngezTheme.primaryNavy,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _buildPaymentStatusBadge(orderData),
                    const SizedBox(height: 10),

                    ...destinationsWidgets,

                    const SizedBox(height: 8),
                    if (createdAt != null)
                      OrderCountdownWidget(
                        createdAt: createdAt,
                        acceptedAt: acceptedAt,
                        status: orderStatus,
                      ),
                    const SizedBox(height: 10),
                    if (showAgent &&
                        orderStatus == 'accepted' &&
                        orderData['agentName'] != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.green.shade50,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.delivery_dining,
                                color: Colors.green,
                              ),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  'المندوب: ${orderData['agentName']}',
                                  style: const TextStyle(
                                    color: Colors.green,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.phone,
                                  color: Colors.green,
                                ),
                                tooltip: 'اتصال بالمندوب',
                                onPressed: () async {
                                  final phone = orderData['agentPhone'] ?? '';
                                  if (phone.isNotEmpty) {
                                    final Uri launchUri = Uri(
                                      scheme: 'tel',
                                      path: phone,
                                    );
                                    if (await canLaunchUrl(launchUri)) {
                                      await launchUrl(launchUri);
                                    }
                                  }
                                },
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.message,
                                  color: Colors.teal,
                                ),
                                tooltip: 'مراسلة واتساب',
                                onPressed: () async {
                                  String phone = orderData['agentPhone'] ?? '';
                                  phone = phone.replaceAll(RegExp(r'\D'), '');

                                  if (phone.startsWith('0')) {
                                    phone = '20${phone.substring(1)}';
                                  } else if (!phone.startsWith('20')) {
                                    phone = '20$phone';
                                  }

                                  final Uri whatsappUrl = Uri.parse(
                                    "https://wa.me/$phone",
                                  );

                                  if (await canLaunchUrl(whatsappUrl)) {
                                    await launchUrl(
                                      whatsappUrl,
                                      mode: LaunchMode.externalApplication,
                                    );
                                  } else {
                                    if (!mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'تعذر فتح واتساب، تأكد من تثبيت التطبيق',
                                        ),
                                      ),
                                    );
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                      ),

                    const SizedBox(height: 8),

                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: ElevatedButton.icon(
                            onPressed: () => _showAssignAgentDialog(
                              order.id,
                              collection,
                              title,
                            ),
                            icon: const Icon(
                              Icons.person_add_alt_1,
                              color: Colors.white,
                              size: 18,
                            ),
                            label: Text(
                              status == 'pending'
                                  ? 'إسناد لمندوب'
                                  : 'تغيير المندوب',
                              style: const TextStyle(fontSize: 13),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: BngezTheme.accentOrange,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 1,
                          child: ElevatedButton.icon(
                            onPressed: () => _cancelOrder(order.id, collection),
                            icon: const Icon(
                              Icons.cancel_outlined,
                              color: Colors.white,
                              size: 18,
                            ),
                            label: const Text(
                              'إلغاء',
                              style: TextStyle(fontSize: 13),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.red,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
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
      },
    );
  }

  Stream<List<QuerySnapshot>> _getOrderStream(String status) {
    return Rx.combineLatest2(
      FirebaseFirestore.instance
          .collection('orders')
          .where('status', isEqualTo: status)
          .where('manager_id', isEqualTo: widget.managerId)
          .snapshots(),
      FirebaseFirestore.instance
          .collection('client_orders')
          .where('status', isEqualTo: status)
          .where('manager_id', isEqualTo: widget.managerId)
          .snapshots(),
      (QuerySnapshot orders, QuerySnapshot clientOrders) => [
        orders,
        clientOrders,
      ],
    ).asBroadcastStream();
  }
}
