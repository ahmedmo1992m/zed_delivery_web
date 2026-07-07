import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

class OrderDetailsPage extends StatelessWidget {
  final Map<String, dynamic> orderData;

  const OrderDetailsPage({super.key, required this.orderData});

  String _formatTimestamp(dynamic timestamp) {
    if (timestamp is Timestamp) {
      return DateFormat('yyyy-MM-dd – hh:mm a').format(timestamp.toDate());
    }
    return 'غير محدد';
  }

  // دالة الاتصال الهاتفي
  Future<void> _makeCall(String phoneNumber) async {
    if (phoneNumber.isEmpty) return;
    final Uri launchUri = Uri(scheme: 'tel', path: phoneNumber);
    if (await canLaunchUrl(launchUri)) {
      await launchUrl(launchUri);
    }
  }

  // دالة تحديث الحالة في قاعدة البيانات
  // دالة تحديث الحالة مع معالجة الحسابات وتسجيل العمليات
  Future<void> _updateStatus(BuildContext context, String newStatus) async {
    try {
      String collection = orderData.containsKey('storeName')
          ? 'orders'
          : 'client_orders';
      String docId = orderData['orderId'] ?? '';
      String currentStatus = orderData['status'] ?? '';
      String agentId = orderData['agentId'] ?? '';
      String agentName = orderData['agentName'] ?? 'غير معروف';
      double deliveryFee =
          double.tryParse(
            (orderData['deliveryPrice'] ?? orderData['deliveryFee'] ?? 0)
                .toString(),
          ) ??
          0;

      if (docId.isEmpty) throw 'لم يتم العثور على معرف الطلب';

      // 1. تحديث حالة الأوردر نفسه
      await FirebaseFirestore.instance.collection(collection).doc(docId).update(
        {
          'status': newStatus,
          'lastUpdate': Timestamp.now(), // توثيق وقت التعديل
        },
      );

      // 2. لو الأوردر اتلغى وهو كان "مكتمل" -> نخصم من المندوب
      if (currentStatus == 'completed' &&
          newStatus == 'canceled' &&
          agentId.isNotEmpty) {
        DocumentReference agentRef = FirebaseFirestore.instance
            .collection('agents')
            .doc(agentId);

        await FirebaseFirestore.instance.runTransaction((transaction) async {
          DocumentSnapshot agentSnap = await transaction.get(agentRef);
          if (agentSnap.exists) {
            transaction.update(agentRef, {
              'totalEarnings': FieldValue.increment(-deliveryFee),
              'completedOrdersCount': FieldValue.increment(-1),
            });
          }
        });

        // 3. إضافة سجل (Log) للعملية عشان لو المندوب سأل "فلوسي نقصت ليه؟"
        await FirebaseFirestore.instance.collection('admin_logs').add({
          'action': 'إلغاء أوردر مكتمل وخصم أرباح',
          'orderId': docId,
          'agentName': agentName,
          'agentId': agentId,
          'amountDeducted': deliveryFee,
          'timestamp': Timestamp.now(),
          'details':
              'قام الأدمن بإلغاء الطلب بعد اكتماله وتم خصم $deliveryFee ج.م من محفظة المندوب',
        });
      }

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تم الإجراء بنجاح وتسجيل العملية في السجلات'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('خطأ في النظام: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // دالة لإظهار رسالة تأكيد قبل أي إجراء
  void _confirmAction(
    BuildContext context,
    String title,
    String actionStatus,
    Color color,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(title, textAlign: TextAlign.right),
        content: const Text(
          'هل أنت متأكد من تنفيذ هذا الإجراء؟',
          textAlign: TextAlign.right,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: color),
            onPressed: () {
              Navigator.pop(context);
              _updateStatus(context, actionStatus);
            },
            child: const Text('تأكيد', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    bool isClientOrder = orderData.containsKey('orderDescription');
    String status = orderData['status'] ?? 'unknown';

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'تفاصيل الأوردر الكاملة',
          style: TextStyle(color: Colors.white),
        ),
        backgroundColor: Colors.indigo,
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildStatusHeader(status),
            const SizedBox(height: 20),

            _buildSectionTitle('بيانات الطلب'),
            _buildDetailRow(
              'نوع الطلب',
              isClientOrder ? 'طلب خاص (توصيل)' : 'طلب من محل',
            ),

            // إضافة عنوان المحل
            if (orderData['storeAddress'] != null)
              _buildDetailRow('مكان الاستلام', orderData['storeAddress']),
            // أضف هذا الجزء في دالة الـ build داخل الـ Column
            if (orderData['customerAddress'] != null)
              _buildDetailRow('مكان التسليم', orderData['customerAddress']),
            // إضافة أوقات الاستلام والتسليم
            if (orderData['acceptedAt'] != null)
              _buildDetailRow(
                'وقت الاستلام (قبول المندوب)',
                _formatTimestamp(orderData['acceptedAt']),
              ),

            if (orderData['deliveredAt'] != null)
              _buildDetailRow(
                'وقت التسليم',
                _formatTimestamp(orderData['deliveredAt']),
              ),

            if (isClientOrder)
              _buildDetailRow(
                'الوصف',
                orderData['orderDescription'] ?? 'لا يوجد وصف',
              ),

            // بيانات المندوب (بتظهر فقط لو مقبول أو مكتمل)
            if (status == 'accepted' || status == 'completed') ...[
              _buildSectionTitle('بيانات المندوب المسؤول'),
              _buildAgentCard(),
              const SizedBox(height: 20),
            ],

            // تفاصيل الحسابات
            _buildSectionTitle('الحسابات'),
            _buildDetailRow(
              'سعر التوصيل',
              "${orderData['deliveryPrice'] ?? orderData['deliveryFee'] ?? 0} ج.م",
            ),
            if (!isClientOrder)
              _buildDetailRow(
                'إجمالي الأصناف',
                "${orderData['totalItemsPrice'] ?? 0} ج.م",
              ),
            _buildDetailRow(
              'الإجمالي النهائي',
              "${orderData['grandTotal'] ?? orderData['totalPrice'] ?? 'حسب الفاتورة'} ج.م",
            ),

            const SizedBox(height: 30),

            // لوحة تحكم الأدمن
            _buildAdminControls(context, status),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildAdminControls(BuildContext context, String status) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'إجراءات الإدارة (التحكم)',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.red,
          ),
        ),
        const SizedBox(height: 15),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            // زرار الإلغاء (يظهر في كل الحالات ماعدا الملغي أصلاً)
            if (status != 'canceled')
              _adminButton(
                context,
                'إلغاء الأوردر',
                Icons.cancel,
                Colors.red,
                () => _confirmAction(
                  context,
                  'إلغاء الطلب',
                  'canceled',
                  Colors.red,
                ),
              ),

            // زرار إرجاع الأوردر للمندوب لو اتسلم غلط
            if (status == 'completed')
              _adminButton(
                context,
                'إرجاع لـ مقبول (نشط)',
                Icons.settings_backup_restore,
                Colors.orange,
                () => _confirmAction(
                  context,
                  'إعادة تنشيط الطلب',
                  'accepted',
                  Colors.orange,
                ),
              ),

            // زرار إرجاع الأوردر للبحث عن مندوب (معلق)
            if (status == 'accepted' || status == 'canceled')
              _adminButton(
                context,
                'إرجاع للبحث (Pending)',
                Icons.search,
                Colors.blueGrey,
                () => _confirmAction(
                  context,
                  'إرجاع الطلب للبحث',
                  'pending',
                  Colors.blueGrey,
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _adminButton(
    BuildContext context,
    String label,
    IconData icon,
    Color color,
    VoidCallback onPressed,
  ) {
    return ElevatedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, color: Colors.white, size: 20),
      label: Text(label, style: const TextStyle(color: Colors.white)),
      style: ElevatedButton.styleFrom(
        backgroundColor: color,
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  Widget _buildStatusHeader(String status) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: _getStatusColor(status).withValues(alpha: 26),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: _getStatusColor(status), width: 2),
      ),
      child: Text(
        "حالة الأوردر الآن: ${status.toUpperCase()}",
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: _getStatusColor(status),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: Colors.indigo,
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "$label: ",
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.black54,
            ),
          ),
          Expanded(
            child: Text(value, style: const TextStyle(color: Colors.black87)),
          ),
        ],
      ),
    );
  }

  Widget _buildAgentCard() {
    String agentName = orderData['agentName'] ?? 'غير معروف';
    String agentPhone =
        orderData['agentPhone'] ?? orderData['assignedAgentPhone'] ?? '';

    return Card(
      color: Colors.blue.shade50,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      child: ListTile(
        leading: const CircleAvatar(
          backgroundColor: Colors.blue,
          child: Icon(Icons.delivery_dining, color: Colors.white),
        ),
        title: Text(
          agentName,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(agentPhone),
        trailing: IconButton(
          icon: const Icon(Icons.call, color: Colors.green, size: 30),
          onPressed: () => _makeCall(agentPhone),
        ),
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'pending':
        return Colors.orange;
      case 'accepted':
        return Colors.blue;
      case 'completed':
        return Colors.green;
      case 'canceled':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }
}
