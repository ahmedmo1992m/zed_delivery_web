import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

// --- الثوابت اللونية المستوحاة من اللوجو ---
const Color kPrimaryDark = Color(0xFF1B233A); // الكحلي الغامق
const Color kAccentOrange = Color(0xFFFF7A00); // البرتقالي المميز

class AgentOrdersHistoryPage extends StatelessWidget {
  final String agentId;
  final String agentName;
  final String currentCycleId;
  final int orderCount; // العدد المطلوب عرضه

  const AgentOrdersHistoryPage({
    super.key,
    required this.agentId,
    required this.agentName,
    required this.currentCycleId,
    required this.orderCount,
  });

  /// دالة لدمج أوردرات client_orders و orders في Stream واحد للطيار
  Stream<List<Map<String, dynamic>>> _getCombinedAgentOrders() {
    final clientStream = FirebaseFirestore.instance
        .collection('client_orders')
        .where('agentId', isEqualTo: agentId)
        .where('status', isEqualTo: 'completed')
        .snapshots();

    final storeStream = FirebaseFirestore.instance
        .collection('orders')
        .where('agentId', isEqualTo: agentId)
        .where('status', isEqualTo: 'completed')
        .snapshots();

    late StreamController<List<Map<String, dynamic>>> controller;
    StreamSubscription? sub1;
    StreamSubscription? sub2;

    List<Map<String, dynamic>> clientDocs = [];
    List<Map<String, dynamic>> storeDocs = [];

    void emitCombined() {
      if (!controller.isClosed) {
        List<Map<String, dynamic>> allOrders = [...clientDocs, ...storeDocs];

        // ترتيب الطلبات بالأحدث حسب تاريخ التسليم أو الوقت
        allOrders.sort((a, b) {
          Timestamp? t1 = (a['deliveredAt'] ?? a['timestamp']) as Timestamp?;
          Timestamp? t2 = (b['deliveredAt'] ?? b['timestamp']) as Timestamp?;
          if (t1 == null && t2 == null) return 0;
          if (t1 == null) return 1;
          if (t2 == null) return -1;
          return t2.compareTo(t1);
        });

        // تطبيق حد العدد المسموح به (orderCount)
        if (orderCount > 0 && allOrders.length > orderCount) {
          controller.add(allOrders.sublist(0, orderCount));
        } else {
          controller.add(allOrders);
        }
      }
    }

    controller = StreamController<List<Map<String, dynamic>>>(
      onListen: () {
        sub1 = clientStream.listen((snap) {
          clientDocs = snap.docs.map((doc) {
            var data = doc.data();
            data['source_collection'] = 'client_orders';
            return data;
          }).toList();
          emitCombined();
        });

        sub2 = storeStream.listen((snap) {
          storeDocs = snap.docs.map((doc) {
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

  Widget _buildStatCard(
    String title,
    String value,
    IconData icon,
    Color color,
  ) {
    return Expanded(
      child: Card(
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Icon(icon, color: color, size: 28),
              const SizedBox(height: 5),
              Text(
                title,
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 5),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: kPrimaryDark,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          "أوردرات المندوب: $agentName",
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: kPrimaryDark,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: orderCount == 0
          ? const Center(
              child: Text(
                "لا يوجد في هذه الدورة أوردرات",
                style: TextStyle(fontSize: 18, color: Colors.grey),
              ),
            )
          : StreamBuilder<List<Map<String, dynamic>>>(
              stream: _getCombinedAgentOrders(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(color: kAccentOrange),
                  );
                }

                if (!snapshot.hasData || snapshot.data!.isEmpty) {
                  return const Center(
                    child: Text("لا توجد أوردرات مكتملة لهذه الدورة"),
                  );
                }

                List<Map<String, dynamic>> orders = snapshot.data!;
                int totalOrders = orders.length;

                // حساب إجمالي أرباح التوصيل للمندوب من الكوليكشنين
                // حساب إجمالي الأرباح كفرق بين ما دفعه العميل (grandTotal) وما تم حسابه للمحل (totalStorePayout)
                double totalEarnings = orders.fold(0.0, (currentTotal, data) {
                  num profit = 0;
                  if (data['source_collection'] == 'orders') {
                    num grandTotal = data['grandTotal'] as num? ?? 0;
                    num storePayout = data['totalStorePayout'] as num? ?? 0;
                    profit =
                        grandTotal -
                        storePayout; // الفرق بين ما دفعه العميل وما للمحل
                  } else {
                    profit = data['deliveryPrice'] as num? ?? 0;
                  }
                  return currentTotal + profit.toDouble();
                });

                return Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      color: kPrimaryDark.withValues(alpha: 0.05),
                      child: Row(
                        children: [
                          _buildStatCard(
                            "عدد الأوردرات",
                            "$totalOrders",
                            Icons.list_alt,
                            kPrimaryDark,
                          ),
                          const SizedBox(width: 10),
                          _buildStatCard(
                            "إجمالي الأرباح",
                            "$totalEarnings ج.م",
                            Icons.attach_money,
                            kAccentOrange,
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        padding: const EdgeInsets.all(10),
                        itemCount: orders.length,
                        itemBuilder: (context, index) {
                          var data = orders[index];
                          bool isStoreOrder =
                              data['source_collection'] == 'orders';

                          String dateStr = "غير محدد";
                          Timestamp? deliveryTime =
                              (data['deliveredAt'] ?? data['timestamp'])
                                  as Timestamp?;
                          if (deliveryTime != null) {
                            dateStr = DateFormat(
                              'yyyy-MM-dd HH:mm',
                            ).format(deliveryTime.toDate());
                          }
                          // حساب الربح الخاص بهدا الأوردر
                          num orderProfit = 0;
                          num grandTotal = 0;
                          num storePayout = 0;

                          if (isStoreOrder) {
                            grandTotal = data['grandTotal'] as num? ?? 0;
                            storePayout = data['totalStorePayout'] as num? ?? 0;
                            orderProfit = grandTotal - storePayout; // الفرق هنا
                          } else {
                            grandTotal = data['deliveryPrice'] as num? ?? 0;
                            orderProfit = grandTotal;
                          }

                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: isStoreOrder
                                                  ? kAccentOrange.withValues(
                                                      alpha: 0.15,
                                                    )
                                                  : Colors.blue.withValues(
                                                      alpha: 0.15,
                                                    ),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              isStoreOrder
                                                  ? "طلب مطعم/محل"
                                                  : "طلب توصيل",
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                                color: isStoreOrder
                                                    ? kAccentOrange
                                                    : Colors.blue.shade800,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      Text(
                                        "الربح: $orderProfit ج.م",
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                          color: kAccentOrange,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),

                                  // تفاصيل طلبات المحلات (orders)
                                  if (isStoreOrder) ...[
                                    Text(
                                      "اسم المحل: ${data['storeName'] ?? 'غير معروف'}",
                                    ),
                                    Text(
                                      "اسم العميل: ${data['customerName'] ?? 'غير معروف'}",
                                    ),
                                    Text(
                                      "عنوان العميل: ${data['customerAddress'] ?? 'غير معروف'}",
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      "ما دفعه العميل: $grandTotal ج.م",
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey,
                                      ),
                                    ),
                                    Text(
                                      "المدفوع للمحل: $storePayout ج.م",
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.green.shade50,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        "الصافي (مع المندوب): $orderProfit ج.م",
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: Colors.green,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                  ]
                                  // تفاصيل طلبات التوصيل العادية (client_orders)
                                  else ...[
                                    Text(
                                      "مكان الاستلام: ${data['storeAddress'] ?? 'غير معروف'}",
                                    ),
                                    Text(
                                      "مكان التسليم: ${data['customerAddress'] ?? 'غير معروف'}",
                                    ),
                                  ],

                                  const SizedBox(height: 6),
                                  Text(
                                    "تاريخ التسليم: $dateStr",
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }
}
