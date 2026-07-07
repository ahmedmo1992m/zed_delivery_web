// ignore_for_file: use_build_context_synchronously
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:logger/logger.dart';
import 'package:zed_delivery/agent_map_screen.dart'; // تأكد إن المسار ده صح عندك
import 'package:url_launcher/url_launcher.dart';
import 'package:rxdart/rxdart.dart';
import 'package:cloud_functions/cloud_functions.dart';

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
    // تشغيل العداد لتحديث النص كل ثانية
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      _updateCountdown();
    });
    _updateCountdown(); // تحديث فوري عند البداية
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
    // تحديد وقت البداية للحساب
    final startTime = widget.status == 'pending'
        ? widget.createdAt
        : (widget.acceptedAt ?? widget.createdAt);
    final elapsed = DateTime.now().difference(startTime);

    // التنبيه البصري: أحمر إذا تجاوز 20 دقيقة
    bool isLate = elapsed.inMinutes >= 20;
    Color countdownColor = isLate ? Colors.red : Colors.blueAccent;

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
  // دالة لجلب عدد الطلبات بناءً على المجموعة والحالة
  Stream<int> _buildOrderCountStream(String collection, String status) {
    // دمج الطلبات من 'orders' و 'client_orders'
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
        // نجمع عدد الوثائق من الكولكشن الأول + الثاني
        return orders.docs.length + clientOrders.docs.length;
      },
    );
  }

  // Widget مساعد لعرض العداد في التبويب
  Widget _buildTabWithCount(String title, String status) {
    return StreamBuilder<int>(
      // هنا التعديل: نستخدم دالة الدمج الجديدة
      stream: _buildOrderCountStream('all', status),
      builder: (context, snapshot) {
        final count = snapshot.data ?? 0;

        // نفس الألوان والتصميم الذي اعتدت عليه
        final color = count > 0 ? Colors.yellow.shade200 : Colors.white;
        final textColor = count > 0 ? Colors.black : Colors.white70;

        return Tab(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
              if (count > 0)
                Container(
                  margin: const EdgeInsets.only(left: 4),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(10),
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

  final Logger _logger = Logger();
  final TextEditingController _searchAgentController = TextEditingController();
  String _currentAgentSearchQuery = '';

  @override
  void initState() {
    super.initState();
    _searchAgentController.addListener(() {
      setState(() {
        _currentAgentSearchQuery = _searchAgentController.text.toLowerCase();
      });
    });
  }

  @override
  void dispose() {
    _searchAgentController.dispose();
    super.dispose();
  }

  Future<void> _assignOrderToAgent(
    String orderId,
    String orderCollection,
    String newAgentId, // تم تغيير الاسم لتوضيح أنه الجديد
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
      final String? oldAgentId =
          orderData['agentId']; // 1. بنجيب الـ ID بتاع المندوب القديم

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
      DocumentSnapshot agentSnapshot = await FirebaseFirestore.instance
          .collection('agents')
          .doc(newAgentId)
          .get();
      String? fcmToken = agentSnapshot.get('fcmToken');

      if (fcmToken != null && fcmToken.isNotEmpty) {
        // 2. إرسال الإشعار باستخدام Firebase Cloud Functions
        try {
          await FirebaseFunctions.instance
              .httpsCallable('sendAssignedNotification')
              .call({'agentToken': fcmToken, 'orderId': orderId});
        } catch (e) {
          _logger.e('خطأ في إرسال الإشعار: $e');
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

  // دالة جديدة لإلغاء الطلب
  Future<void> _cancelOrder(String orderId, String orderCollection) async {
    bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تأكيد الإلغاء'),
        content: const Text('هل أنت متأكد من رغبتك في إلغاء هذا الطلب؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('لا'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('نعم'),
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
    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            return AlertDialog(
              title: Text(
                'إسناد الطلب: $orderTitle',
                textAlign: TextAlign.right,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              content: SizedBox(
                width: double.maxFinite,
                height: MediaQuery.of(context).size.height * 0.6,
                child: Column(
                  children: [
                    TextField(
                      controller: _searchAgentController,
                      decoration: InputDecoration(
                        labelText:
                            'ابحث عن مندوب بالاسم أو رقم الهاتف أو الـ ID',
                        hintText: 'اكتب اسم أو رقم أو ID المندوب',
                        prefixIcon: const Icon(Icons.search),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onChanged: (value) {
                        setState(() {
                          _currentAgentSearchQuery = value.toLowerCase();
                        });
                      },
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
                              child: CircularProgressIndicator(),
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
                              // ⚠️ التعديل هنا: قراءة العداد الجديد
                              final int activeOrdersCount =
                                  (agentData['active_orders_count'] as num?)
                                      ?.toInt() ??
                                  0;
                              // bool hasActiveOrder = agentData['hasActiveOrder'] ?? false; // ❌ ما بقتش محتاجينها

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
                                      Text('رقم الهاتف: $agentPhone'),
                                      // ⚠️ التعديل هنا: عرض عدد الأوردرات النشطة
                                      Text(
                                        'الحالة: ${isOnline ? 'متصل' : 'غير متصل'} ${isOnline ? (activeOrdersCount > 0 ? '(أوردرات نشطة: $activeOrdersCount)' : '(بدون أوردر)') : ''}',
                                        style: TextStyle(
                                          color: isOnline
                                              ? (activeOrdersCount > 0
                                                    ? Colors
                                                          .orange // برتقالي لو معاه أوردرات
                                                    : Colors
                                                          .green) // أخضر لو بدون أوردر
                                              : Colors.red, // أحمر لو غير متصل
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
                                                onPressed: () => Navigator.pop(
                                                  confirmCtx,
                                                  true,
                                                ),
                                                child: const Text('تأكيد'),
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
                  child: const Text('إغلاق'),
                  onPressed: () {
                    Navigator.of(dialogContext).pop();
                  },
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
    // 1. استخدام DefaultTabController للتبويب الأفقي
    return DefaultTabController(
      length: 4, // 4 تبويبات
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            'إدارة الطلبات ',
            style: TextStyle(color: Color.fromARGB(255, 240, 236, 236)),
          ),
          backgroundColor: const Color.fromARGB(255, 27, 102, 4),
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
          // 2. إضافة الـ TabBar في أسفل الـ AppBar
          bottom: TabBar(
            isScrollable: false,
            indicatorColor: Colors.white,
            indicatorWeight: 4,
            labelStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            tabs: [
              // هنا سنستخدم دالة تجلب العدد المدمج
              _buildTabWithCount('الطلبات المعلقة ⏳', 'pending'),
              _buildTabWithCount('الطلبات المقبولة 🛵', 'accepted'),
            ],
          ),
        ),
        // 3. إضافة الـ TabBarView في الـ body
        body: Directionality(
          textDirection: TextDirection.rtl,
          child: TabBarView(
            children: [
              // التبويب الأول: كل الطلبات المعلقة (محلات + عملاء)
              _buildMergedOrderList('pending'),

              // التبويب الثاني: كل الطلبات المقبولة (محلات + عملاء)
              _buildMergedOrderList('accepted', showAgent: true),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMergedOrderList(String status, {bool showAgent = false}) {
    // لاحظ هنا: استخدمنا الدالة المنفصلة فوق بدل تعريف الـ Stream جوه
    return StreamBuilder<List<QuerySnapshot>>(
      stream: _getOrderStream(status),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('خطأ: ${snapshot.error}'));
        }
        if (!snapshot.hasData) return const SizedBox();

        List<QueryDocumentSnapshot> allDocs = [];
        for (var querySnapshot in snapshot.data!) {
          allDocs.addAll(querySnapshot.docs);
        }

        if (allDocs.isEmpty) {
          return Center(child: Text('لا توجد طلبات $status حاليًا.'));
        }

        return ListView.builder(
          // 2. أهم إضافة: وضع Key لتمييز كل قائمة عن الأخرى أثناء السحب
          key: PageStorageKey('list_$status'),
          shrinkWrap: true,
          physics: const AlwaysScrollableScrollPhysics(),
          itemCount: allDocs.length,
          itemBuilder: (context, index) {
            var order = allDocs[index];
            var orderData = order.data() as Map<String, dynamic>;
            String collection = order.reference.parent.id;
            // المتغيرات العامة
            String title;
            double deliveryPrice;
            String sourceName;
            String sourceRegion;
            List<Widget> destinationsWidgets = [];
            DateTime? createdAt = (orderData['timestamp'] as Timestamp?)
                ?.toDate();
            DateTime? acceptedAt = (orderData['acceptedAt'] as Timestamp?)
                ?.toDate();
            String orderStatus = orderData['status'] ?? 'pending';

            if (collection == 'orders') {
              sourceName = orderData['storeName'] ?? 'غير معروف';
              sourceRegion = orderData['storeRegion'] ?? 'غير معروف';
              List<dynamic> orderItems = orderData['items'] ?? [];
              deliveryPrice = (orderData['deliveryFee'] is num)
                  ? orderData['deliveryFee'].toDouble()
                  : 0.0;

              title = 'طلب محل: $sourceName - $sourceRegion';

              destinationsWidgets.add(
                ExpansionTile(
                  title: const Text(
                    'بيانات العميل',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  children: [
                    Text(
                      'اسم العميل: ${orderData['customerName'] ?? 'غير معروف'}',
                    ),
                    Text(
                      'رقم الهاتف: ${orderData['customerPhone'] ?? 'غير متاح'}',
                    ),
                    Text(
                      'عنوان التوصيل: ${orderData['customerAddress'] ?? 'غير محدد'}',
                    ),
                  ],
                ),
              );

              destinationsWidgets.add(
                ExpansionTile(
                  title: const Text(
                    'المنتجات',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  children: orderItems.map<Widget>((item) {
                    if (item is Map<String, dynamic> &&
                        item.containsKey('name')) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2.0),
                        child: Text(
                          ' - ${item['name']} (${item['quantity'] ?? 1}x) - السعر: ${item['subtotal'] ?? 0}',
                        ),
                      );
                    }
                    return const SizedBox.shrink();
                  }).toList(),
                ),
              );
            } else {
              String orderDescription =
                  orderData['orderDescription'] ?? 'لا يوجد وصف';

              sourceName = orderDescription;
              sourceRegion = 'غير محدد';
              deliveryPrice = (orderData['deliveryPrice'] is num)
                  ? orderData['deliveryPrice'].toDouble()
                  : 0.0;

              title =
                  'طلب توصيل: ${orderData['storeAddress'] ?? 'عنوان غير معروف'}';

              destinationsWidgets.add(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('الراسل: ${orderData['storeAddress'] ?? 'غير معروف'}'),
                    Text(
                      'المستلم: ${orderData['customerAddress'] ?? 'غير معروف'}',
                    ),
                    Text(
                      'وصف الطلب: ${orderData['orderDescription'] ?? 'لا يوجد'}',
                    ),
                    Text(
                      '💰 سعر التوصيل: ${deliveryPrice.toInt()} جنيه',
                      style: const TextStyle(
                        color: Colors.blue,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              );
            }
            return Card(
              margin: const EdgeInsets.symmetric(vertical: 8.0),
              elevation: 4,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              child: InkWell(
                onTap: () =>
                    _showAssignAgentDialog(order.id, collection, title),
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 10),

                      // 1. البيانات (الراسل، المستلم، السعر، الوصف) بتظهر هنا مرة واحدة بس
                      ...destinationsWidgets,

                      // 2. العداد التنازلي
                      if (createdAt != null)
                        OrderCountdownWidget(
                          createdAt: createdAt,
                          acceptedAt: acceptedAt,
                          status: orderStatus,
                        ),

                      const SizedBox(height: 10),

                      // 3. بيانات المندوب (بتظهر في المقبول بس)
                      if (orderStatus == 'accepted' &&
                          orderData['agentName'] != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.green.shade50,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: // داخل الـ Row في بيانات المندوب:
                            Row(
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

                                // زر الاتصال
                                IconButton(
                                  icon: const Icon(
                                    Icons.phone,
                                    color: Colors.green,
                                  ),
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

                                // 🆕 زر الواتساب الجديد
                                IconButton(
                                  icon: const Icon(
                                    Icons.message,
                                    color: Colors.teal,
                                  ), // أيقونة الرسائل
                                  tooltip: 'مراسلة واتساب',
                                  onPressed: () async {
                                    String phone =
                                        orderData['agentPhone'] ?? '';

                                    // تنظيف الرقم من أي مسافات أو رموز زائدة
                                    phone = phone.replaceAll(RegExp(r'\D'), '');

                                    // 💡 هنا يتم إضافة رمز الدولة تلقائياً (مثال: 20 لمصر)
                                    // تأكد من ضبط الكود حسب دولتك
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
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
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

                      // 4. زر الإلغاء
                      Align(
                        alignment: Alignment.center,
                        child: ElevatedButton.icon(
                          onPressed: () => _cancelOrder(order.id, collection),
                          icon: const Icon(
                            Icons.cancel_outlined,
                            color: Colors.white,
                          ),
                          label: const Text('إلغاء الطلب'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  // دي دالة منفصلة وثابتة، مش هتتهز لما تتنقل بين التابات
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
    );
  }
}
