import 'dart:async';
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

  /// دالة لدمج البيانات من كوليكشن client_orders وكوليكشن orders في Stream واحد
  Stream<List<Map<String, dynamic>>> _getCombinedOrders({
    List<String>? statuses,
  }) {
    List<String> targetStatuses = statuses ?? ['completed', 'canceled'];

    final clientOrdersStream = FirebaseFirestore.instance
        .collection('client_orders')
        .where('manager_id', isEqualTo: widget.managerId)
        .where('status', whereIn: targetStatuses)
        .snapshots();

    final storeOrdersStream = FirebaseFirestore.instance
        .collection('orders')
        .where('manager_id', isEqualTo: widget.managerId)
        .where('status', whereIn: targetStatuses)
        .snapshots();

    late StreamController<List<Map<String, dynamic>>> controller;
    StreamSubscription? sub1;
    StreamSubscription? sub2;

    List<Map<String, dynamic>> clientDocs = [];
    List<Map<String, dynamic>> storeDocs = [];

    void emitCombined() {
      if (!controller.isClosed) {
        controller.add([...clientDocs, ...storeDocs]);
      }
    }

    controller = StreamController<List<Map<String, dynamic>>>(
      onListen: () {
        sub1 = clientOrdersStream.listen((snapshot) {
          clientDocs = snapshot.docs.map((doc) {
            var data = doc.data();
            data['source_collection'] = 'client_orders';
            return data;
          }).toList();
          emitCombined();
        });

        sub2 = storeOrdersStream.listen((snapshot) {
          storeDocs = snapshot.docs.map((doc) {
            var data = doc.data();
            data['source_collection'] = 'orders';
            return data;
          }).toList();
          emitCombined();
        });
      },
      onCancel: () {
        sub1?.cancel();
        sub2?.cancel();
      },
    );

    return controller.stream;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('تقرير الطلبات والأرباح'),
        backgroundColor: const Color(0xFFB39DDB),
      ),
      body: Column(
        children: [
          // صف التاريخ والبحث
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 5.0),
            child: Row(
              children: [
                // 1. زر اختيار التاريخ
                Expanded(
                  flex: 1,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                    ),
                    icon: const Icon(Icons.date_range, size: 16),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _selectedDateRange == null
                            ? 'الفترة'
                            : '${DateFormat('MM/dd').format(_selectedDateRange!.start)} - ${DateFormat('MM/dd').format(_selectedDateRange!.end)}',
                        style: const TextStyle(fontSize: 11),
                      ),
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
                const SizedBox(width: 8),
                // 2. خانة البحث
                Expanded(
                  flex: 2,
                  child: TextField(
                    decoration: const InputDecoration(
                      labelText: 'ابحث بالمندوب، المحل، العميل أو العنوان',
                      labelStyle: TextStyle(fontSize: 10),
                      prefixIcon: Icon(Icons.search, size: 18),
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(
                        vertical: 8,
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
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _getCombinedOrders(statuses: ['completed']),
      builder: (context, snapshot) {
        double totalEarnings = 0.0;
        if (snapshot.hasData && _selectedDateRange != null) {
          var docs = snapshot.data!.where((data) {
            if (data['timestamp'] == null || data['timestamp'] is! Timestamp) {
              return false;
            }
            DateTime date = (data['timestamp'] as Timestamp).toDate();

            bool isDateInRange =
                date.isAfter(
                  _selectedDateRange!.start.subtract(const Duration(days: 1)),
                ) &&
                date.isBefore(
                  _selectedDateRange!.end.add(const Duration(days: 1)),
                );

            String agentName = (data['agentName'] ?? '')
                .toString()
                .toLowerCase();
            String agentPhone = (data['agentPhone'] ?? '').toString();
            String storeAddress = (data['storeAddress'] ?? '')
                .toString()
                .toLowerCase();
            String storeName = (data['storeName'] ?? '')
                .toString()
                .toLowerCase();
            String customerName = (data['customerName'] ?? '')
                .toString()
                .toLowerCase();

            bool isMatch =
                _searchQuery.isEmpty ||
                agentName.contains(_searchQuery) ||
                agentPhone.contains(_searchQuery) ||
                storeAddress.contains(_searchQuery) ||
                storeName.contains(_searchQuery) ||
                customerName.contains(_searchQuery);

            return isDateInRange && isMatch;
          });

          // جمع الأرباح بناءً على نوع الكوليكشن (grandTotal من orders أو deliveryPrice من client_orders)
          totalEarnings = docs.fold(0.0, (total, data) {
            num fee = 0;
            if (data['source_collection'] == 'orders') {
              num grandTotal = data['grandTotal'] as num? ?? 0;
              num storePayout = data['totalStorePayout'] as num? ?? 0;
              fee = grandTotal - storePayout;
            } else {
              fee = data['deliveryPrice'] as num? ?? 0;
            }
            return total + fee.toDouble();
          });
        }

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 5.0),
          child: Row(
            children: [
              // 1. كارت الأرباح
              Expanded(
                flex: 3,
                child: Card(
                  color: Colors.deepPurple.shade50,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 8.0,
                      horizontal: 4.0,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            "أرباح التوصيل",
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
              const SizedBox(width: 4),
              _buildSmallStatCard('مكتمل', Colors.green, 'completed'),
              const SizedBox(width: 4),
              _buildSmallStatCard('ملغي', Colors.red, 'canceled'),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSmallStatCard(String title, Color color, String status) {
    return Expanded(
      child: StreamBuilder<List<Map<String, dynamic>>>(
        stream: _getCombinedOrders(statuses: [status]),
        builder: (context, snapshot) {
          int count = 0;
          if (snapshot.hasData && _selectedDateRange != null) {
            count = snapshot.data!.where((data) {
              if (data['timestamp'] == null ||
                  data['timestamp'] is! Timestamp) {
                return false;
              }
              DateTime date = (data['timestamp'] as Timestamp).toDate();

              String agentName = (data['agentName'] ?? '')
                  .toString()
                  .toLowerCase();
              String agentPhone = (data['agentPhone'] ?? '').toString();
              String storeAddress = (data['storeAddress'] ?? '')
                  .toString()
                  .toLowerCase();
              String storeName = (data['storeName'] ?? '')
                  .toString()
                  .toLowerCase();
              String customerName = (data['customerName'] ?? '')
                  .toString()
                  .toLowerCase();

              bool isMatch =
                  _searchQuery.isEmpty ||
                  agentName.contains(_searchQuery) ||
                  agentPhone.contains(_searchQuery) ||
                  storeAddress.contains(_searchQuery) ||
                  storeName.contains(_searchQuery) ||
                  customerName.contains(_searchQuery);

              bool isDateInRange =
                  date.isAfter(
                    _selectedDateRange!.start.subtract(const Duration(days: 1)),
                  ) &&
                  date.isBefore(
                    _selectedDateRange!.end.add(const Duration(days: 1)),
                  );
              return isDateInRange && isMatch;
            }).length;
          }
          return Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: 8.0,
                horizontal: 4.0,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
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
                        fontSize: 15,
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
    if (_selectedDateRange == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(16.0),
          child: Text(
            "يرجى اختيار فترة زمنية لعرض الطلبات والأرباح",
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, color: Colors.grey),
          ),
        ),
      );
    }

    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _getCombinedOrders(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        var docs = snapshot.data!.where((data) {
          if (data['timestamp'] == null || data['timestamp'] is! Timestamp) {
            return false;
          }
          DateTime date = (data['timestamp'] as Timestamp).toDate();

          bool isDateInRange =
              date.isAfter(
                _selectedDateRange!.start.subtract(const Duration(days: 1)),
              ) &&
              date.isBefore(
                _selectedDateRange!.end.add(const Duration(days: 1)),
              );

          String agentName = (data['agentName'] ?? '').toString().toLowerCase();
          String agentPhone = (data['agentPhone'] ?? '').toString();
          String storeAddress = (data['storeAddress'] ?? '')
              .toString()
              .toLowerCase();
          String storeName = (data['storeName'] ?? '').toString().toLowerCase();
          String customerName = (data['customerName'] ?? '')
              .toString()
              .toLowerCase();

          bool isMatch =
              _searchQuery.isEmpty ||
              agentName.contains(_searchQuery) ||
              agentPhone.contains(_searchQuery) ||
              storeAddress.contains(_searchQuery) ||
              storeName.contains(_searchQuery) ||
              customerName.contains(_searchQuery);

          return isDateInRange && isMatch;
        }).toList();

        // ترتيب الطلبات من الأحدث للأقدم
        docs.sort((a, b) {
          Timestamp t1 = a['timestamp'] as Timestamp;
          Timestamp t2 = b['timestamp'] as Timestamp;
          return t2.compareTo(t1);
        });

        if (docs.isEmpty) {
          return const Center(child: Text("لا توجد طلبات في هذه الفترة"));
        }

        return ListView.builder(
          itemCount: docs.length,
          itemBuilder: (context, index) {
            var orderData = docs[index];
            bool isCompleted = orderData['status'] == 'completed';
            bool isStoreOrder = orderData['source_collection'] == 'orders';

            Timestamp? t = (orderData['timestamp'] is Timestamp)
                ? orderData['timestamp'] as Timestamp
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
                title: Row(
                  children: [
                    Text(isCompleted ? 'طلب مكتمل' : 'طلب ملغي'),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: isStoreOrder
                            ? Colors.orange.shade100
                            : Colors.blue.shade100,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        isStoreOrder ? 'طلب مطعم/محل' : 'طلب توصيل',
                        style: TextStyle(
                          fontSize: 10,
                          color: isStoreOrder
                              ? Colors.orange.shade900
                              : Colors.blue.shade900,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // في حالة طلبات المحلات (orders)
                      if (isStoreOrder) ...[
                        Text(
                          'اسم المحل: ${orderData['storeName'] ?? 'غير محدد'}',
                        ),
                        Text(
                          'اسم العميل: ${orderData['customerName'] ?? 'غير محدد'}',
                        ),
                        Text(
                          'عنوان العميل: ${orderData['customerAddress'] ?? 'غير محدد'}',
                        ),
                        Text(
                          'المندوب: ${orderData['agentName'] ?? 'غير محدد'} (${orderData['agentPhone'] ?? 'بدون رقم'})',
                        ),
                        Text(
                          'المقبوض من العميل: ${orderData['grandTotal'] ?? 0} ج.م',
                        ),
                        Text(
                          'المدفوع للمحل: ${orderData['totalStorePayout'] ?? 0} ج.م',
                        ),
                        Text(
                          ' الصافي مع المندوب: ${((orderData['grandTotal'] as num? ?? 0) - (orderData['totalStorePayout'] as num? ?? 0))} ج.م',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.green,
                          ),
                        ),
                      ]
                      // في حالة طلبات العميل المباشرة (client_orders)
                      else ...[
                        Text(
                          'مكان الاستلام: ${orderData['storeAddress'] ?? 'غير محدد'}',
                        ),
                        Text(
                          'مكان التسليم: ${orderData['customerAddress'] ?? 'غير محدد'}',
                        ),
                        Text(
                          'المندوب: ${orderData['agentName'] ?? 'غير محدد'} (${orderData['agentPhone'] ?? ''})',
                        ),
                        Text(
                          'سعر التوصيل: ${orderData['deliveryPrice'] ?? 0} ج.م',
                        ),
                        if (orderData.containsKey('orderDescription') &&
                            orderData['orderDescription'].toString().isNotEmpty)
                          Text(
                            'الوصف: ${orderData['orderDescription']}',
                            style: const TextStyle(fontStyle: FontStyle.italic),
                          ),
                      ],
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
