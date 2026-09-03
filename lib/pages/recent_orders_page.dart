import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../order_tracking_page.dart';

class RecentOrdersPage extends StatelessWidget {
  final String customerId;
  const RecentOrdersPage({super.key, required this.customerId});

  Color _getStatusColor(String? status) {
    switch (status) {
      case 'pending':
        return Colors.blue;
      case 'accepted':
      case 'on_the_way':
        return Colors.orange;
      case 'completed':
        return Colors.green;
      case 'canceled':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  String _mapStatusText(String? status) {
    switch (status) {
      case 'pending':
        return 'معلق';
      case 'accepted':
        return 'مقبول';
      case 'on_the_way':
        return 'في الطريق';
      case 'completed':
        return 'مكتمل';
      case 'canceled':
        return 'ملغي';
      default:
        return 'غير معروف';
    }
  }

  String _safeText(dynamic value, {String fallback = 'غير متاح'}) {
    if (value == null) return fallback;
    final text = value.toString().trim();
    return text.isEmpty ? fallback : text;
  }

  double _safeDouble(dynamic value, {double fallback = 0.0}) {
    try {
      if (value == null) return fallback;
      if (value is num) return value.toDouble();
      return double.tryParse(value.toString()) ?? fallback;
    } catch (_) {
      return fallback;
    }
  }

  DateTime? _safeTimestamp(dynamic ts) {
    if (ts == null) return null;
    if (ts is Timestamp) return ts.toDate();
    if (ts is DateTime) return ts;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الفواتير الأخيرة'), centerTitle: true),
      // 🟢 استخدام StreamBuilder للتحديث اللحظي المباشر فور تغير الحالة في قاعدة البيانات
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('orders')
            .where('customer_id', isEqualTo: customerId)
            .orderBy('timestamp', descending: true)
            .limit(5) // جلب آخر 5 أوردرات فقط مباشرة من الاستعلام لأداء أسرع
            .snapshots(),
        builder: (context, snapshot) {
          // 1. حالة وجود خطأ (مثل نقص الفهرسة Composite Index)
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Text(
                  '❌ حدث خطأ في جلب البيانات:\n${snapshot.error}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            );
          }

          // 2. حالة جاري التحميل لأول مرة
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data?.docs ?? [];

          // 3. حالة عدم وجود أوردرات
          if (docs.isEmpty) {
            return const Center(child: Text('لا توجد أوردرات سابقة.'));
          }

          // 4. عرض الأوردرات والتحديث اللحظي لها
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final doc = docs[index];
              final data = doc.data() as Map<String, dynamic>;
              final orderId = doc.id;

              final orderNumber = _safeText(data['orderNumber'] ?? orderId);
              final storeName = _safeText(data['storeName']);
              final agentName = _safeText(data['agentName']);
              final status = _safeText(data['status'], fallback: 'غير معروف');
              final grandTotal = _safeDouble(data['grandTotal']);

              final ts = _safeTimestamp(data['timestamp']);
              final timeText = ts != null
                  ? DateFormat('yyyy-MM-dd – kk:mm').format(ts)
                  : '---';

              return Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                elevation: 4,
                margin: const EdgeInsets.symmetric(vertical: 8),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: _getStatusColor(
                              status,
                            ).withAlpha((0.2 * 255).toInt()),
                            child: Icon(
                              Icons.receipt_long,
                              color: _getStatusColor(status),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'أوردر #$orderNumber',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 18,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: _getStatusColor(
                                status,
                              ).withAlpha((0.1 * 255).toInt()),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              _mapStatusText(status),
                              style: TextStyle(
                                color: _getStatusColor(status),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        runSpacing: 6,
                        children: [
                          _infoChip(Icons.store, 'المحل: $storeName'),
                          _infoChip(Icons.person, 'المندوب: $agentName'),
                          _infoChip(Icons.access_time, timeText),
                          _infoChip(
                            Icons.monetization_on,
                            'الإجمالي: ${grandTotal.toStringAsFixed(2)} ج.م',
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Align(
                        alignment: Alignment.centerRight,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.teal,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    OrderTrackingPage(orderId: orderId),
                              ),
                            );
                          },
                          icon: const Icon(Icons.receipt_long),
                          label: const Text("تفاصيل الفاتورة"),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _infoChip(IconData icon, String text) {
    return Chip(
      avatar: Icon(icon, size: 18, color: Colors.teal),
      label: Text(
        text,
        style: const TextStyle(fontSize: 13),
        overflow: TextOverflow.ellipsis,
      ),
      backgroundColor: Colors.grey.shade100,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    );
  }
}
