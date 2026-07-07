import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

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
        title: Text("أوردرات المندوب: $agentName"),
        backgroundColor: Colors.deepPurple,
      ),
      body: orderCount == 0
          ? const Center(
              child: Text(
                "لا يوجد في هذه الدورة أوردرات",
                style: TextStyle(fontSize: 18, color: Colors.grey),
              ),
            )
          : StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('client_orders')
                  .where('agentId', isEqualTo: agentId)
                  .where('status', isEqualTo: 'completed')
                  .orderBy('deliveredAt', descending: true)
                  .limit(orderCount) // تحديد عدد الأوردرات بناءً على الرقم
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return const Center(
                    child: Text("لا توجد أوردرات مكتملة لهذه الدورة"),
                  );
                }

                // حساب الإحصائيات من النتائج المحدودة
                int totalOrders = snapshot.data!.docs.length;

                double totalEarnings = snapshot.data!.docs.fold(0.0, (
                  currentTotal, // غيرنا الاسم عشان يتجنب تعارض النوع
                  doc,
                ) {
                  var data = doc.data() as Map<String, dynamic>;
                  // بنجمع سعر التوصيل لكل أوردر في الخزان (currentTotal)
                  return currentTotal +
                      (data['deliveryPrice'] ?? 0.0).toDouble();
                });

                return Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      color: Colors.deepPurple.shade50,
                      child: Row(
                        children: [
                          _buildStatCard(
                            "عدد الأوردرات",
                            "$totalOrders",
                            Icons.list_alt,
                            Colors.deepPurple,
                          ),
                          const SizedBox(width: 10),
                          _buildStatCard(
                            "إجمالي الأرباح",
                            "$totalEarnings ج.م",
                            Icons.attach_money,
                            Colors.green,
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        padding: const EdgeInsets.all(10),
                        itemCount: snapshot.data!.docs.length,
                        itemBuilder: (context, index) {
                          var order = snapshot.data!.docs[index];
                          var data = order.data() as Map<String, dynamic>;

                          String dateStr = "غير محدد";
                          if (data['deliveredAt'] != null) {
                            dateStr = DateFormat('yyyy-MM-dd HH:mm').format(
                              (data['deliveredAt'] as Timestamp).toDate(),
                            );
                          }

                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: ListTile(
                              title: Text(
                                "نوع الأوردر: ${data['orderType'] ?? 'غير معروف'}",
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    " مكان الاستلام : ${data['storeAddress'] ?? 'غير معروف'}",
                                  ),
                                  Text(
                                    "مكان التسليم : ${data['customerAddress'] ?? 'غير معروف'}",
                                  ),
                                  Text("تاريخ التسليم: $dateStr"),
                                ],
                              ),
                              trailing: Text(
                                "${data['deliveryPrice'] ?? 0} ج.م",
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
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
