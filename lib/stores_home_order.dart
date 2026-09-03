// ignore_for_file: use_build_context_synchronously

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart';

// --- الثوابت اللونية الخاصة باللوجو ---
const Color kPrimaryDark = Color(0xFF1B233A); // الكحلي الغامق للوجو
const Color kAccentOrange = Color(0xFFFF7A00); // البرتقالي المميز للوجو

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
            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
          ),
          backgroundColor: kPrimaryDark,
          iconTheme: const IconThemeData(color: Colors.white),
          bottom: const TabBar(
            // تحديد اللون للنص والأيقونة في الحالة العادية (غير النشطة)
            unselectedLabelColor: Colors.white70,
            // تحديد اللون للنص والأيقونة في الحالة النشطة
            labelColor: kAccentOrange,
            // تخصيص المؤشر (الخط أسفل التبويب)
            indicator: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: kAccentOrange, // لون الخط البرتقالي ليتناسب مع اللوجو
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
          return const Center(
            child: CircularProgressIndicator(color: kAccentOrange),
          );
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
              style: const TextStyle(
                color: kPrimaryDark,
                fontWeight: FontWeight.bold,
              ),
            ),
            trailing: IconButton(
              icon: const Icon(Icons.date_range, color: kAccentOrange),
              onPressed: _pickDateRange,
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
                return const Center(
                  child: CircularProgressIndicator(color: kAccentOrange),
                );
              }
              var docs = snapshot.data!.docs.where((doc) {
                if (_selectedDateRange == null) return true;

                Timestamp? t = doc['deliveredAt'] as Timestamp?;
                if (t == null) return false;

                DateTime orderDate = t.toDate();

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
      builder: (context, child) {
        return Theme(
          data: ThemeData.light().copyWith(
            colorScheme: const ColorScheme.light(
              primary: kPrimaryDark,
              onPrimary: Colors.white,
              onSurface: kPrimaryDark,
            ),
          ),
          child: child!,
        );
      },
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
    bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          "تأكيد الإلغاء",
          style: TextStyle(color: kPrimaryDark),
        ),
        content: const Text("هل أنت متأكد من إلغاء هذا الأوردر؟"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("رجوع", style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text(
              "نعم، إلغاء",
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: kPrimaryDark,
          child: Icon(
            widget.isCompleted ? Icons.check : Icons.delivery_dining,
            color: kAccentOrange,
          ),
        ),
        title: Text(
          "العنوان: ${widget.data['customerAddress'] ?? 'غير محدد'}",
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: kPrimaryDark,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text("المندوب: ${widget.data['agentName'] ?? 'غير معروف'}"),
            const SizedBox(height: 2),
            Text(
              widget.isCompleted
                  ? "وقت التسليم: ${widget.data['deliveredAt'] != null ? DateFormat('HH:mm a').format((widget.data['deliveredAt'] as Timestamp).toDate()) : 'غير محدد'}"
                  : "مع المندوب منذ: ${diff.inHours}س ${diff.inMinutes.remainder(60)}د",
              style: TextStyle(
                color: widget.isCompleted ? Colors.grey[700] : kAccentOrange,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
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
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.cancel, color: Colors.red),
                    onPressed: () => _cancelOrder(context),
                  ),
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
