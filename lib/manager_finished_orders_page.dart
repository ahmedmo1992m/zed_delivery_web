import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

class ManagerFinishedOrdersPage extends StatefulWidget {
  final String managerId;

  const ManagerFinishedOrdersPage({super.key, required this.managerId});

  @override
  State<ManagerFinishedOrdersPage> createState() =>
      _ManagerFinishedOrdersPageState();
}

class _ManagerFinishedOrdersPageState extends State<ManagerFinishedOrdersPage> {
  DateTimeRange? _selectedDateRange;
  String _searchQuery = '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('تقرير الطلبات والأرباح'),
        backgroundColor: const Color(0xFFB39DDB),
      ),
      body: Column(
        children: [
          // جزء اختيار التاريخ
          // صف التاريخ والبحث (جنب بعض)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 5.0),
            child: Row(
              children: [
                // 1. زر اختيار التاريخ
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.date_range, size: 18),
                    label: Text(
                      _selectedDateRange == null
                          ? 'الفترة'
                          : '${DateFormat('MM/dd').format(_selectedDateRange!.start)} - ${DateFormat('MM/dd').format(_selectedDateRange!.end)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    onPressed: () async {
                      final picked = await showDateRangePicker(
                        context: context,
                        firstDate: DateTime(2023),
                        lastDate: DateTime.now(),
                      );
                      if (picked != null) {
                        setState(() => _selectedDateRange = picked);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8), // مسافة صغيرة بين الزر والبحث
                // 2. خانة البحث
                Expanded(
                  flex: 2, // البحث يأخذ مساحة أكبر من التاريخ
                  child: TextField(
                    decoration: const InputDecoration(
                      labelText: 'ابحث باسم المندوب او تليفونه',
                      prefixIcon: Icon(Icons.search, size: 18),
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: 8,
                      ),
                      isDense: true,
                    ),
                    onChanged: (value) {
                      setState(() {
                        _searchQuery = value.toLowerCase();
                      });
                    },
                  ),
                ),
              ],
            ),
          ),
          // عدادات الإحصائيات
          _buildSummarySection(),

          // القائمة
          Expanded(child: _buildOrdersList()),
        ],
      ),
    );
  }

  Widget _buildSummarySection() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('earnings_archive')
          .where('managerId', isEqualTo: widget.managerId)
          .snapshots(),
      builder: (context, snapshot) {
        double totalEarnings = 0.0;
        if (snapshot.hasData && _selectedDateRange != null) {
          var docs = snapshot.data!.docs.where((doc) {
            Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
            DateTime date = (data['timestamp'] as Timestamp).toDate();
            bool isDateInRange =
                date.isAfter(
                  _selectedDateRange!.start.subtract(const Duration(days: 1)),
                ) &&
                date.isBefore(
                  _selectedDateRange!.end.add(const Duration(days: 1)),
                );
            String agentName = (data['agentName'] ?? '').toLowerCase();
            String agentPhone = (data['agentPhone'] ?? '');
            return isDateInRange &&
                (agentName.contains(_searchQuery) ||
                    agentPhone.contains(_searchQuery));
          });
          totalEarnings = docs.fold(
            0.0,
            (total, doc) => total + (doc['amount'] as num).toDouble(),
          );
        }

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 5.0),
          child: Row(
            children: [
              // 1. كارت الأرباح
              Expanded(
                flex: 3, // زودينا المرونة هنا
                child: Card(
                  color: Colors.deepPurple.shade50,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 10.0,
                      horizontal: 2.0,
                    ),
                    child: FittedBox(
                      // 💡 دي بتصغر الخط أوتوماتيكياً لو الرقم كبير
                      fit: BoxFit.scaleDown,
                      child: Column(
                        children: [
                          const Text(
                            "الأرباح",
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            "${totalEarnings.toStringAsFixed(0)} ج.م",
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Colors.deepPurple,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // 2. كارت المكتمل
              _buildSmallStatCard('مكتمل', Colors.green, 'completed'),
              // 3. كارت الملغي
              _buildSmallStatCard('ملغي', Colors.red, 'canceled'),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSmallStatCard(String title, Color color, String status) {
    return Expanded(
      child: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('client_orders')
            .where('manager_id', isEqualTo: widget.managerId)
            .where('status', isEqualTo: status)
            .snapshots(),
        builder: (context, snapshot) {
          int count = 0;
          if (snapshot.hasData && _selectedDateRange != null) {
            count = snapshot.data!.docs.where((doc) {
              Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
              DateTime date = (data['timestamp'] as Timestamp).toDate();
              return date.isAfter(
                    _selectedDateRange!.start.subtract(const Duration(days: 1)),
                  ) &&
                  date.isBefore(
                    _selectedDateRange!.end.add(const Duration(days: 1)),
                  );
            }).length;
          }
          return Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10.0),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 11,
                        color: color,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '$count',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildOrdersList() {
    // 1. أضف هذا الشرط في البداية: إذا لم يختر التاريخ، لا تعرض شيئاً ولا تحمل بيانات
    if (_selectedDateRange == null) {
      return const Center(
        child: Text(
          "يرجى اختيار فترة زمنية لعرض الطلبات والأرباح",
          style: TextStyle(fontSize: 16, color: Colors.grey),
        ),
      );
    }

    // 2. الدالة الأصلية تبدأ فقط إذا تم اختيار تاريخ
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('client_orders')
          .where('manager_id', isEqualTo: widget.managerId)
          .where('status', whereIn: ['completed', 'canceled'])
          .orderBy('timestamp', descending: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        // 3. الفلترة هنا ستعمل فقط بعد تحميل البيانات
        var docs = snapshot.data!.docs.where((doc) {
          Map<String, dynamic> data = doc.data() as Map<String, dynamic>;

          // 1. فلترة التاريخ
          Timestamp? t = data.containsKey('timestamp')
              ? data['timestamp'] as Timestamp
              : null;
          DateTime date = t?.toDate() ?? DateTime.now();
          bool isDateInRange =
              date.isAfter(
                _selectedDateRange!.start.subtract(const Duration(days: 1)),
              ) &&
              date.isBefore(
                _selectedDateRange!.end.add(const Duration(days: 1)),
              );

          // 2. فلترة الاسم
          String agentName = (data['agentName'] ?? '').toString().toLowerCase();
          String agentPhone = (data['agentPhone'] ?? '')
              .toString(); // رقم التليفون
          bool isNameMatch = agentName.contains(_searchQuery);
          bool isPhoneMatch = agentPhone.contains(_searchQuery);

          return isDateInRange && (isNameMatch || isPhoneMatch);
        }).toList();

        if (docs.isEmpty) {
          return const Center(child: Text("لا توجد طلبات في هذه الفترة"));
        }

        return ListView.builder(
          itemCount: docs.length,
          itemBuilder: (context, index) {
            var order = docs[index];

            // تأكد من قراءة البيانات بأمان باستخدام ??
            bool isCompleted = order['status'] == 'completed';
            Timestamp? t =
                order.data() is Map &&
                    (order.data() as Map).containsKey('timestamp')
                ? order['timestamp'] as Timestamp
                : null;
            DateTime date = t?.toDate() ?? DateTime.now();

            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              child: ListTile(
                leading: Icon(
                  isCompleted ? Icons.check_circle : Icons.cancel,
                  color: isCompleted ? Colors.green : Colors.red,
                  size: 35,
                ),
                title: Text(isCompleted ? 'طلب مكتمل' : 'طلب ملغي'),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // استخدام ?? لتحويل القيمة إلى نص فارغ إذا كانت null
                      Text(
                        'مكان الاستلام: ${(order.data() as Map)['storeAddress'] ?? 'غير محدد'}',
                      ),
                      Text(
                        'مكان التسليم: ${(order.data() as Map)['customerAddress'] ?? 'غير محدد'}',
                      ),
                      Text(
                        'اسم الطيار: ${(order.data() as Map)['agentName'] ?? 'غير محدد'}',
                      ),
                      Text(
                        'سعر التوصيل: ${(order.data() as Map)['deliveryPrice'] ?? 0} ج.م',
                      ),

                      // هنا السر في المرونة: سيعرض الوصف فقط إذا كان موجوداً وغير فارغ
                      if ((order.data() as Map).containsKey(
                            'orderDescription',
                          ) &&
                          (order.data() as Map)['orderDescription']
                              .toString()
                              .isNotEmpty)
                        Text(
                          'الوصف: ${(order.data() as Map)['orderDescription']}',
                          style: const TextStyle(fontStyle: FontStyle.italic),
                        ),

                      const Divider(color: Colors.grey),
                      Text(
                        'التاريخ: ${DateFormat('yyyy/MM/dd - hh:mm a').format(date)}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.blueGrey,
                        ),
                      ),
                    ],
                  ),
                ),
                isThreeLine: true,
              ),
            );
          },
        );
      },
    );
  }
}
