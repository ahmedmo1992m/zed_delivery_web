import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'agent_map_screen.dart';

class CreateClientOrderPage extends StatefulWidget {
  final String managerId;
  const CreateClientOrderPage({
    super.key,
    required this.managerId, // اجعله مطلوباً
  });
  @override
  State<CreateClientOrderPage> createState() => _CreateClientOrderPageState();
}

class _CreateClientOrderPageState extends State<CreateClientOrderPage> {
  // 📝 متحكمات حقول الإدخال
  final TextEditingController _fromController =
      TextEditingController(); // من أين (عنوان المحل/البداية)
  final TextEditingController _toController =
      TextEditingController(); // إلى أين (عنوان العميل/النهاية)
  final TextEditingController _detailsController =
      TextEditingController(); // تفاصيل الأوردر
  final TextEditingController _deliveryPriceController =
      TextEditingController(); // سعر التوصيل
  // أضف هذه الأسطر مع تعريف الـ controllers في بداية الكلاس
  final TextEditingController _searchAgentController = TextEditingController();
  String _currentAgentSearchQuery = '';

  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
  }

  // 🚀 دالة إرسال الطلب
  Future<void> _submitOrder({
    String? assignedAgentId,
    String? assignedCycleId,
  }) async {
    if (!mounted) return;
    if (_fromController.text.isEmpty ||
        _toController.text.isEmpty ||
        _deliveryPriceController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('من فضلك املأ كل الحقول المطلوبة!'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final double deliveryPrice = double.parse(_deliveryPriceController.text);

      // 📦 إعداد بيانات الأوردر
      Map<String, dynamic> orderData = {
        'manager_id': widget.managerId,
        'orderType': 'اوردر توصيل',
        'customerAddress': _toController.text.trim(),
        'storeAddress': _fromController.text.trim(),
        'orderDescription': _detailsController.text.trim(),
        'deliveryPrice': deliveryPrice,
        // 💡 لو المندوب موجود (إسناد مباشر) الحالة تكون 'accepted' وإلا 'pending'
        'status': assignedAgentId != null ? 'accepted' : 'pending',
        'timestamp': FieldValue.serverTimestamp(),

        // 💡 الإضافة الهامة للمندوب والـ cycleId
        'agentId': assignedAgentId,
      };

      // إضافة الأوردر
      DocumentReference docRef = await FirebaseFirestore.instance
          .collection('client_orders')
          .add(orderData);

      // إذا كان إسناد مباشر، نحدث حالة المندوب في قاعدة البيانات
      if (assignedAgentId != null) {
        await FirebaseFirestore.instance
            .collection('agents')
            .doc(assignedAgentId)
            .update({
              'status': 'delivering',
              'hasActiveOrder': true,
              'activeOrderId': docRef.id, // ربط المندوب برقم الأوردر
            });
      }

      // 🥳 نجاح الإرسال
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              assignedAgentId != null
                  ? 'تم إسناد الطلب للمندوب بنجاح!'
                  : 'تم إنشاء أوردر التوصيل بنجاح!',
            ),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context); // الرجوع للصفحة الرئيسية
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('حدث خطأ: تأكد من أن سعر التوصيل رقم صحيح. $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // 📝 دالة بناء حقول الإدخال
  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10.0),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon, color: Colors.deepPurple),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          filled: true,
          fillColor: Colors.deepPurple.shade50,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'إنشاء أوردر توصيل جديد',
          style: TextStyle(color: Colors.white),
        ),
        backgroundColor: Colors.teal.shade500, // نفس لون الزرار
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Stack(
        children: [
          // المحتوى الأصلي
          SingleChildScrollView(
            padding: const EdgeInsets.all(20.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(
                  height: 60,
                ), // 💡 مسافة إضافية لتجنب تداخل الزر مع خانة العنوان
                _buildTextField(
                  controller: _fromController,
                  label: 'من أين (عنوان الاستلام)',
                  icon: Icons.location_on,
                ),
                // 2. إلى أين (عنوان العميل/النهاية)
                _buildTextField(
                  controller: _toController,
                  label: 'إلى أين (عنوان التسليم)',
                  icon: Icons.location_on_sharp,
                ),
                // 3. تفاصيل الأوردر
                _buildTextField(
                  controller: _detailsController,
                  label: 'تفاصيل الأوردر (اختياري)',
                  icon: Icons.description,
                  keyboardType: TextInputType.multiline,
                ),
                // 4. سعر التوصيل
                _buildTextField(
                  controller: _deliveryPriceController,
                  label: 'سعر التوصيل (جنيه)',
                  icon: Icons.delivery_dining,
                  keyboardType: TextInputType.number,
                ),

                const SizedBox(height: 30),

                // 5. زر إرسال الطلب (عام)
                ElevatedButton.icon(
                  onPressed: _isLoading ? null : _submitOrder, // استدعاء عام
                  icon: _isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 3,
                          ),
                        )
                      : const Icon(
                          Icons.send,
                          color: Colors.white,
                          size: 28,
                        ), // ضفنا size: 28 هنا
                  label: Text(
                    _isLoading ? 'جاري الإرسال...' : 'إرسال الطلب العام',
                    style: const TextStyle(
                      fontSize: 18,
                      color: Colors.white,
                      fontWeight: FontWeight.bold, // الأقواس هنا هي المفتاح!
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.teal.shade700,
                    minimumSize: const Size(
                      double.infinity,
                      55,
                    ), // عرض كامل وارتفاع موحد
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    elevation: 5,
                  ),
                ),

                const SizedBox(height: 17), // مسافة ثابتة ومتناسقة
                // 6. زر إسناد مباشر للمندوب (خاص)
                // 6. زر إسناد مباشر للمندوب (خاص) - الكود الجديد
                ElevatedButton.icon(
                  onPressed: () {
                    if (_fromController.text.isEmpty ||
                        _toController.text.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('املأ البيانات أولاً')),
                      );
                      return;
                    }
                    // بنبعت null عشان الدالة تعرف إننا محتاجين ننشئ أوردر جديد
                    _showAssignAgentDialog(null, 'client_orders', 'طلب جديد');
                  },
                  icon: const Icon(
                    Icons.person_pin,
                    color: Colors.white,
                    size: 28,
                  ),
                  label: const Text(
                    'إسناد مباشر للمندوب',
                    style: TextStyle(
                      fontSize: 18,
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.indigo.shade600,
                    minimumSize: const Size(double.infinity, 55),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    elevation: 5,
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            top: 10,
            right: 10,
            child: FloatingActionButton.extended(
              onPressed: () {
                // 🚀 الانتقال لصفحة الخريطة مع تمرير الـ managerId
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => AgentMapScreen(
                      managerId: widget
                          .managerId, // نمرر الـ managerId الموجود في الصفحة الحالية
                    ),
                  ),
                );
              },
              backgroundColor: Colors.blue, // اللون الأزرق المطلوب
              foregroundColor: Colors.white,
              elevation: 8,
              icon: const Icon(Icons.people_alt),
              label: const Text(
                "أماكن الطيارين على الأرض",
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showAssignAgentDialog(
    String? orderId,
    String orderCollection,
    String orderTitle,
  ) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            bool isProcessing = false;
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
                        stream: widget.managerId == 'all'
                            ? FirebaseFirestore.instance
                                  .collection('agents')
                                  .where('isOnline', isEqualTo: true)
                                  .snapshots()
                            : FirebaseFirestore.instance
                                  .collection('agents')
                                  .where(
                                    'manager_id',
                                    isEqualTo: widget.managerId,
                                  )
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
                              final num totalRating = agentData['rating'] ?? 0;
                              final num ratingCount =
                                  agentData['ratingCount'] ?? 0;
                              final double avgRating = ratingCount > 0
                                  ? (totalRating / ratingCount)
                                  : 0.0;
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
                                    agentName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),

                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text('رقم الهاتف: $agentPhone'),
                                      Row(
                                        children: [
                                          const Icon(
                                            Icons.star,
                                            color: Colors.amber,
                                            size: 16,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            'التقييم: ${avgRating.toStringAsFixed(1)} ($ratingCount)',
                                            style: const TextStyle(
                                              color: Colors.amber,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
                                      Text(
                                        'الأوردرات المكتملة: ${agentData['completedOrdersCount'] ?? 0}',
                                        style: const TextStyle(
                                          color: Colors.blueGrey,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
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
                                  onTap:
                                      isProcessing // 2. تعطيل الضغط إذا كان هناك عملية جارية
                                      ? null
                                      : () async {
                                          setState(() {
                                            isProcessing = true;
                                          });
                                          bool confirmAssign =
                                              await showDialog<bool>(
                                                context: context,
                                                builder: (confirmCtx) =>
                                                    AlertDialog(
                                                      title: const Text(
                                                        'تأكيد إسناد الطلب',
                                                      ),
                                                      content: Text(
                                                        'هل أنت متأكد من إسناد الطلب هذا للمندوب $agentName؟',
                                                      ),
                                                      actions: [
                                                        TextButton(
                                                          onPressed: () =>
                                                              Navigator.pop(
                                                                confirmCtx,
                                                                false,
                                                              ),
                                                          child: const Text(
                                                            'إلغاء',
                                                          ),
                                                        ),
                                                        ElevatedButton(
                                                          onPressed: () =>
                                                              Navigator.pop(
                                                                confirmCtx,
                                                                true,
                                                              ),
                                                          child: const Text(
                                                            'تأكيد',
                                                          ),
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

                                            // التحذير طالع هنا لأننا بنستخدم dialogContext بعد await
                                            // الحل: نستخدم mounted للـ context بتاع الديالوج نفسه
                                            if (dialogContext.mounted) {
                                              Navigator.pop(dialogContext);
                                            }
                                          } else {
                                            // 4. إلغاء حالة المعالجة إذا المستخدم ضغط إلغاء
                                            if (mounted) {
                                              setState(() {
                                                isProcessing = false;
                                              });
                                            }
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

  Future<void> _assignOrderToAgent(
    String? orderId,
    String orderCollection,
    String agentId,
    String agentName,
    String agentPhone,
  ) async {
    try {
      String finalOrderId = orderId ?? '';

      // لو الـ orderId فاضي، أنشئ أوردر جديد
      if (orderId == null) {
        DocumentReference newDoc = await FirebaseFirestore.instance
            .collection('client_orders')
            .add({
              'manager_id': widget.managerId,
              'orderType': 'اوردر توصيل',
              'customerAddress': _toController.text.trim(),
              'storeAddress': _fromController.text.trim(),
              'orderDescription': _detailsController.text.trim(),
              'deliveryPrice':
                  double.tryParse(_deliveryPriceController.text) ?? 0,
              'status': 'accepted',
              'agentId': agentId,
              'agentName': agentName,
              'agentPhone': agentPhone,
              'assignedAgentPhone': agentPhone,
              'isManagerAssigned': true,
              'timestamp': FieldValue.serverTimestamp(),
              'acceptedAt': FieldValue.serverTimestamp(),
            });
        finalOrderId = newDoc.id;
      } else {
        // لو كان موجود، حدثه
        await FirebaseFirestore.instance
            .collection('client_orders')
            .doc(orderId)
            .update({
              'status': 'accepted',
              'agentId': agentId,
              'agentName': agentName,
              'agentPhone': agentPhone,
              'assignedAgentPhone': agentPhone,
              'isManagerAssigned': true,
              'acceptedAt': FieldValue.serverTimestamp(),
            });
      }

      // تحديث المندوب
      await FirebaseFirestore.instance
          .collection('agents')
          .doc(agentId)
          .update({
            'hasActiveOrder': true,
            'activeOrderId': finalOrderId,
            'active_orders_count': FieldValue.increment(1),
          });

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم إسناد الطلب للمندوب $agentName بنجاح!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('خطأ: $e')));
      }
    }
  }
}
