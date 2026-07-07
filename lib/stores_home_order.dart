// ignore_for_file: use_build_context_synchronously

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart';

class StoresHomeOrder extends StatefulWidget {
  final String storeId;
  const StoresHomeOrder({super.key, required this.storeId});

  @override
  State<StoresHomeOrder> createState() => _StoresHomeOrderState();
}

class _StoresHomeOrderState extends State<StoresHomeOrder> {
  DateTimeRange? _selectedDateRange;
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            "طلبات المحل",
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: Colors.blueAccent,
          bottom: const TabBar(
            // تحديد اللون للنص والأيقونة في الحالة العادية (غير النشطة)
            unselectedLabelColor: Colors.white70,
            // تحديد اللون للنص والأيقونة في الحالة النشطة
            labelColor: Colors.white,
            // تخصيص المؤشر (الخط أسفل التبويب)
            indicator: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: Colors
                      .orangeAccent, // لون الخط البرتقالي يظهر بشكل ممتاز مع الأزرق
                  width: 3.0,
                ),
              ),
            ),
            labelStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
            tabs: [
              Tab(icon: Icon(Icons.delivery_dining), text: "قيد التوصيل"),
              Tab(icon: Icon(Icons.check_circle), text: "المكتملة"),
            ],
          ),
        ),
        body: TabBarView(
          children: [_buildAcceptedOrders(), _buildCompletedOrders()],
        ),
      ),
    );
  }

  // قائمة المقبولة مع عداد وقت حي
  Widget _buildAcceptedOrders() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('client_orders')
          .where('manager_store_id', isEqualTo: widget.storeId)
          .where('status', isEqualTo: 'accepted')
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.data!.docs.isEmpty) {
          return const Center(
            child: Text(
              "لا يوجد أوردرات قيد التوصيل حالياً",
              style: TextStyle(fontSize: 16, color: Colors.grey),
            ),
          );
        }
        var docs = snapshot.data!.docs;
        return ListView.builder(
          itemCount: docs.length,
          itemBuilder: (context, index) => OrderCard(
            data: docs[index].data() as Map<String, dynamic>,
            isCompleted: false,
          ),
        );
      },
    );
  }

  // قائمة المكتملة مع بحث بالتاريخ
  Widget _buildCompletedOrders() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(8.0),
          child: ListTile(
            title: Text(
              _selectedDateRange == null
                  ? "اختر فترة للتصفية"
                  : "${DateFormat('yyyy-MM-dd').format(_selectedDateRange!.start)} إلى ${DateFormat('yyyy-MM-dd').format(_selectedDateRange!.end)}",
            ),
            trailing: IconButton(
              icon: const Icon(Icons.date_range),
              onPressed: _pickDateRange, // استدعاء الدالة الجديدة
            ),
          ),
        ),
        Expanded(
          child: StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('client_orders')
                .where('manager_store_id', isEqualTo: widget.storeId)
                .where('status', isEqualTo: 'completed')
                .snapshots(),
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              var docs = snapshot.data!.docs.where((doc) {
                if (_selectedDateRange == null) return true;

                Timestamp? t = doc['deliveredAt'] as Timestamp?;
                if (t == null) return false;

                DateTime orderDate = t.toDate();

                // التأكد أن تاريخ الطلب أكبر من أو يساوي البداية، وأصغر من أو يساوي النهاية
                return orderDate.isAfter(
                      _selectedDateRange!.start.subtract(
                        const Duration(days: 1),
                      ),
                    ) &&
                    orderDate.isBefore(
                      _selectedDateRange!.end.add(const Duration(days: 1)),
                    );
              }).toList();
              return ListView.builder(
                itemCount: docs.length,
                itemBuilder: (context, index) => OrderCard(
                  data: docs[index].data() as Map<String, dynamic>,
                  isCompleted: true,
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _pickDateRange() async {
    DateTimeRange? picked = await showDateRangePicker(
      context: context,
      initialDateRange:
          _selectedDateRange ??
          DateTimeRange(start: DateTime.now(), end: DateTime.now()),
      firstDate: DateTime(2023),
      lastDate: DateTime(2030),
    );

    if (picked != null) {
      setState(() => _selectedDateRange = picked);
    }
  }
}

class OrderCard extends StatefulWidget {
  final Map<String, dynamic> data;
  final bool isCompleted;
  const OrderCard({super.key, required this.data, required this.isCompleted});

  @override
  State<OrderCard> createState() => _OrderCardState();
}

class _OrderCardState extends State<OrderCard> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (!widget.isCompleted) {
      _timer = Timer.periodic(
        const Duration(seconds: 1),
        (t) => setState(() {}),
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _cancelOrder(BuildContext context) async {
    // 1. طلب التأكيد
    bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("تأكيد الإلغاء"),
        content: const Text("هل أنت متأكد من إلغاء هذا الأوردر؟"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("رجوع"),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text("نعم، إلغاء"),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      // 2. عملية البحث والتحديث (بدون await طويلة قبل الـ SnackBar)
      var querySnapshot = await FirebaseFirestore.instance
          .collection('client_orders')
          .where('timestamp', isEqualTo: widget.data['timestamp'])
          .where('manager_store_id', isEqualTo: widget.data['manager_store_id'])
          .get();

      for (var doc in querySnapshot.docs) {
        await doc.reference.update({
          'status': 'canceled',
          'cancelledAt': FieldValue.serverTimestamp(),
        });
      }
    } catch (e) {
      // 3. الحل: استخدم 'if (!mounted) return;' قبل أي استخدام للـ context
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('حدث خطأ أثناء الإلغاء: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    Timestamp time = (widget.data['acceptedAt'] is Timestamp)
        ? widget.data['acceptedAt']
        : Timestamp.now();
    Duration diff = DateTime.now().difference(time.toDate());

    return Card(
      elevation: 4,
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: ListTile(
        leading: CircleAvatar(
          child: Icon(widget.isCompleted ? Icons.check : Icons.delivery_dining),
        ),
        title: Text("العنوان: ${widget.data['customerAddress'] ?? 'غير محدد'}"),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("المندوب: ${widget.data['agentName'] ?? 'غير معروف'}"),
            Text(
              widget.isCompleted
                  ? "وقت التسليم: ${widget.data['deliveredAt'] != null ? DateFormat('HH:mm a').format((widget.data['deliveredAt'] as Timestamp).toDate()) : 'غير محدد'}"
                  : "مع المندوب منذ: ${diff.inHours}س ${diff.inMinutes.remainder(60)}د",
            ),
          ],
        ),
        // هذا هو الجزء الذي تم استبداله بالـ Row الجديد:
        trailing: widget.isCompleted
            ? IconButton(
                icon: const Icon(Icons.phone, color: Colors.green),
                onPressed: () {
                  String? phone =
                      widget.data['agentPhone'] ??
                      widget.data['assignedAgentPhone'];
                  if (phone != null && phone.isNotEmpty) {
                    launchUrl(Uri.parse("tel:$phone"));
                  }
                },
              )
            : Row(
                mainAxisSize:
                    MainAxisSize.min, // مهم جداً لجعل الـ Row يأخذ مساحة قليلة
                children: [
                  // زر الإلغاء
                  IconButton(
                    icon: const Icon(Icons.cancel, color: Colors.red),
                    onPressed: () => _cancelOrder(context),
                  ),
                  // زر الاتصال
                  IconButton(
                    icon: const Icon(Icons.phone, color: Colors.green),
                    onPressed: () {
                      String? phone =
                          widget.data['agentPhone'] ??
                          widget.data['assignedAgentPhone'];
                      if (phone != null && phone.isNotEmpty) {
                        launchUrl(Uri.parse("tel:$phone"));
                      }
                    },
                  ),
                ],
              ),
      ),
    );
  }
}
