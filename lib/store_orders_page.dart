// ignore_for_file: use_build_context_synchronously

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:intl/intl.dart';

// 🎨 الألوان الموحدة لهوية بنجز بناءً على الشعار الرسمي الجديد
class BngezTheme {
  static const Color primaryNavy = Color(0xFF0F172A); // كحلي غامق
  static const Color accentOrange = Color(0xFFFF6600); // برتقالي حيوي
  static const Color backgroundLight = Color(0xFFF8FAFC); // خلفية فاتحة ونظيفة
}

class StoreOrdersPage extends StatefulWidget {
  final String storeId;
  const StoreOrdersPage({super.key, required this.storeId});

  @override
  State<StoreOrdersPage> createState() => _StoreOrdersPageState();
}

class _StoreOrdersPageState extends State<StoreOrdersPage> {
  final AudioPlayer _audioPlayer = AudioPlayer();
  int _previousOrdersCount = 0;

  // دالة لمعرفة لون الحالة
  Color _statusColor(String status) {
    switch (status) {
      case 'pending':
        return BngezTheme.accentOrange;
      case 'accepted':
        return Colors.blue.shade600;
      case 'ready':
        return Colors.green.shade600;
      case 'canceled':
        return Colors.red.shade600;
      default:
        return Colors.grey.shade600;
    }
  }

  // دالة لمعرفة أيقونة الحالة
  IconData _statusIcon(String status) {
    switch (status) {
      case 'pending':
        return Icons.hourglass_top;
      case 'accepted':
        return Icons.check_circle_outline;
      case 'ready':
        return Icons.done_all;
      case 'canceled':
        return Icons.cancel_outlined;
      default:
        return Icons.info_outline;
    }
  }

  // تشغيل صوت التنبيه
  Future<void> _playOrderSound() async {
    await _audioPlayer.play(AssetSource('sounds/new_order_sound.mp3'));
  }

  // تحديث حالة الطلب
  void _updateOrderStatus(
    String orderId,
    String status,
    BuildContext context,
  ) async {
    try {
      final orderRef = FirebaseFirestore.instance
          .collection('stores')
          .doc(widget.storeId)
          .collection('orders')
          .doc(orderId);

      Map<String, dynamic> updateData = {'status': status};

      if (status == 'accepted') {
        updateData.addAll({
          'agentName': 'احمد عزب',
          'agentPhone': '01500083403',
          'assignedAgentPhone': '01500083403',
          'agentId': '01500083403',
          'acceptedAt': FieldValue.serverTimestamp(),
        });
      } else if (status == 'completed') {
        updateData['deliveredAt'] = FieldValue.serverTimestamp();
      }

      await orderRef.update(updateData);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم تحديث حالة الطلب إلى: $status'),
          backgroundColor: status == 'completed'
              ? Colors.green
              : status == 'accepted'
              ? Colors.blue
              : Colors.red,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('خطأ أثناء التحديث: $e')));
    }
  }

  // دالة لإظهار مربع حوار التأكيد
  void _confirmCancellation(String orderId) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
          title: const Text(
            'تأكيد إلغاء الطلب',
            style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
          ),
          content: const Text(
            'هل أنت متأكد من رغبتك في إلغاء هذا الطلب؟ لا يمكن التراجع عن هذا الإجراء.',
            textAlign: TextAlign.right,
          ),
          actions: <Widget>[
            TextButton(
              child: const Text(
                'تراجع',
                style: TextStyle(color: BngezTheme.primaryNavy),
              ),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () {
                Navigator.of(context).pop();
                _updateOrderStatus(orderId, 'canceled', context);
              },
              child: const Text('نعم، إلغاء الطلب'),
            ),
          ],
        );
      },
    );
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [BngezTheme.primaryNavy, Color(0xFF1E293B)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        title: const Text(
          'طلبات المتجر',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [BngezTheme.backgroundLight, Colors.white],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('stores')
              .doc(widget.storeId)
              .collection('orders')
              .where('status', whereIn: ['pending', 'accepted', 'ready'])
              .orderBy('timestamp', descending: true)
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(20.0),
                  child: Text(
                    'حدث خطأ في جلب البيانات: ${snapshot.error}.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.red, fontSize: 16),
                  ),
                ),
              );
            }
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: CircularProgressIndicator(
                  color: BngezTheme.accentOrange,
                ),
              );
            }

            final orders = snapshot.data?.docs ?? [];

            if (orders.isNotEmpty && orders.length > _previousOrdersCount) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _playOrderSound();
              });
            }
            _previousOrdersCount = orders.length;

            if (orders.isEmpty) {
              return Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.inbox,
                      size: 80,
                      color: BngezTheme.primaryNavy.withAlpha(100),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'لا توجد طلبات حالياً.',
                      style: TextStyle(
                        color: BngezTheme.primaryNavy,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              );
            }

            return ListView.builder(
              padding: const EdgeInsets.all(10),
              itemCount: orders.length,
              itemBuilder: (context, index) {
                final orderDoc = orders[index];
                final orderData = orderDoc.data() as Map<String, dynamic>?;

                if (orderData == null) {
                  return const SizedBox.shrink();
                }

                final items =
                    (orderData['items'] as List?)
                        ?.cast<Map<String, dynamic>>() ??
                    [];

                final timestamp =
                    (orderData['timestamp'] as Timestamp?)?.toDate() ??
                    DateTime.now();
                final status = orderData['status'] as String? ?? 'pending';
                final orderNumber =
                    orderData['orderNumber']?.toString() ?? orderDoc.id;
                final orderId = orderDoc.id;
                final customerNotes = orderData['customerNotes'] as String?;

                return Card(
                  elevation: 4,
                  margin: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 5,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                    side: BorderSide(
                      color: _statusColor(status).withAlpha(120),
                      width: 1.5,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // --- رأس الطلب (الحالة والإجمالي ورقم الطلب) ---
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Row(
                                children: [
                                  Icon(
                                    _statusIcon(status),
                                    color: _statusColor(status),
                                    size: 24,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'طلب رقم: ${orderNumber.length > 5 ? orderNumber.substring(0, 5) : orderNumber}',
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                      color: BngezTheme.primaryNavy,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _statusColor(status),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      status.toUpperCase(),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              '${(orderData['totalStorePayout'] as num?)?.toStringAsFixed(2) ?? '0.00'} ج.م',
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: BngezTheme.accentOrange,
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 20, thickness: 1),

                        // --- ملاحظات الطلب (في حال وجودها) ---
                        if (customerNotes != null &&
                            customerNotes.trim().isNotEmpty) ...[
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.note,
                                size: 18,
                                color: BngezTheme.accentOrange,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'ملاحظات: $customerNotes',
                                  style: const TextStyle(
                                    color: BngezTheme.accentOrange,
                                    fontStyle: FontStyle.italic,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 15),
                        ],

                        // --- تفاصيل الأصناف ---
                        const Text(
                          'تفاصيل الأصناف:',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: BngezTheme.primaryNavy,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Column(
                          children: items.map<Widget>((item) {
                            final name =
                                item['name'] as String? ?? 'منتج غير معروف';
                            final quantity =
                                (item['quantity'] as num?)?.toInt() ?? 1;
                            final imageUrl =
                                item['imageUrl'] as String? ??
                                'https://via.placeholder.com/150';
                            final size = item['size'] as String?;
                            final addons =
                                (item['addons'] as List?)
                                    ?.cast<Map<String, dynamic>>() ??
                                [];
                            final hasSizeOrAddons =
                                size != null || addons.isNotEmpty;

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(
                                          8.0,
                                        ),
                                        child: Image.network(
                                          imageUrl,
                                          width: 50,
                                          height: 50,
                                          fit: BoxFit.cover,
                                          errorBuilder:
                                              (context, error, stackTrace) =>
                                                  Container(
                                                    width: 50,
                                                    height: 50,
                                                    decoration: BoxDecoration(
                                                      color:
                                                          Colors.grey.shade200,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            8.0,
                                                          ),
                                                    ),
                                                    child: const Icon(
                                                      Icons.broken_image,
                                                      size: 25,
                                                      color: Colors.grey,
                                                    ),
                                                  ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              name,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                color: BngezTheme.primaryNavy,
                                              ),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              'الكمية: $quantity',
                                              style: const TextStyle(
                                                color: Colors.black87,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (hasSizeOrAddons)
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        right: 60.0,
                                        top: 5,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (size != null && size.isNotEmpty)
                                            Text(
                                              'الحجم: ${size.trim()}',
                                              style: TextStyle(
                                                color: Colors.blueGrey.shade700,
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          if (addons.isNotEmpty)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                top: 5.0,
                                              ),
                                              child: Text(
                                                'الإضافات: ${addons.map((addon) => addon['name']).join(', ')}',
                                                style: TextStyle(
                                                  color:
                                                      BngezTheme.accentOrange,
                                                  fontSize: 13,
                                                  fontStyle: FontStyle.italic,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  const Divider(
                                    height: 10,
                                    color: Colors.black12,
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                        const Divider(height: 20),

                        // --- التاريخ والأزرار ---
                        Text(
                          'تم الطلب في: ${DateFormat('yyyy-MM-dd – kk:mm').format(timestamp)}',
                          style: const TextStyle(
                            color: Colors.black54,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 10),

                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            if (status == 'ready')
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: null,
                                  icon: const Icon(Icons.done_all),
                                  label: const Text('جاهز للتسليم'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.grey,
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                  ),
                                ),
                              ),
                            if (status != 'canceled' && status != 'ready')
                              const SizedBox(width: 10),
                            if (status != 'canceled' && status != 'ready')
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: () =>
                                      _confirmCancellation(orderId),
                                  icon: const Icon(Icons.cancel),
                                  label: const Text('إلغاء الطلب'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.red,
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(20),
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
        ),
      ),
    );
  }
}
