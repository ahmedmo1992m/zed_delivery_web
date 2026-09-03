// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart'; // For making phone calls
import 'package:flutter/services.dart';
import 'agent_orders_history_page.dart';

class ManagerAgentsPage extends StatefulWidget {
  final String managerId;

  const ManagerAgentsPage({super.key, required this.managerId});

  @override
  State<ManagerAgentsPage> createState() => _ManagerAgentsPageState();
}

class _ManagerAgentsPageState extends State<ManagerAgentsPage> {
  TimeOfDay? _shiftStartTime;
  TimeOfDay? _shiftEndTime;
  bool _isFilteringByShift = false;
  TimeOfDay? _filterStartTime;
  TimeOfDay? _filterEndTime;
  final TextEditingController _searchController = TextEditingController();
  bool _showDuesOver80Percent = false;
  bool _showOnlineWithOrder = false;
  bool _showOnlineNoOrder = false;
  bool _showAllAgents = true; // Default to showing all agents
  bool _globalCanSeeOrders = true; // حالة عامة للتحكم في كل المناديب
  bool _globalAutoAccept = false; // 💡 حالة عامة للقبول التلقائي لكل المناديب
  TimeOfDay? newStartTime;
  TimeOfDay? newEndTime;
  final TextEditingController _newAgentNameController = TextEditingController();
  final TextEditingController _newAgentPhoneController =
      TextEditingController();
  final TextEditingController _newAgentDuesLimitController =
      TextEditingController();
  final TextEditingController _newAgentCommissionRateController =
      TextEditingController();
  final TextEditingController _newAgentPaymentPhoneController =
      TextEditingController();
  final TextEditingController _newAgentPasswordController =
      TextEditingController();
  final TextEditingController _newAgentIdController =
      TextEditingController(); // 💡 حقل جديد للـ Agent ID
  final TextEditingController _newAgentIdCardController =
      TextEditingController();
  final TextEditingController _newAgentEmailController =
      TextEditingController(); // 👈 إضافة متحكم الجيميل
  // 💡 إضافة متغير لتخزين نص البحث عشان نقدر نستخدمه في الـ StreamBuilder
  String _currentSearchQuery = '';

  @override
  void initState() {
    super.initState();
    // 💡 تحديث _currentSearchQuery عند تغيير نص البحث
    // وهذا سيؤدي إلى إعادة بناء الـ StreamBuilder تلقائياً بناءً على الـ setState في هذا الـ listener.
    _searchController.addListener(() {
      setState(() {
        _currentSearchQuery = _searchController.text.toLowerCase();
      });
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _newAgentNameController.dispose();
    _newAgentPhoneController.dispose();
    _newAgentDuesLimitController.dispose();
    _newAgentCommissionRateController.dispose();
    _newAgentPaymentPhoneController.dispose();
    _newAgentPasswordController.dispose();
    _newAgentIdCardController.dispose();
    _newAgentEmailController.dispose(); // 👈 التخلص من المتحكم
    _newAgentIdController.dispose(); // 💡 التخلص من المتحكم الجديد
    super.dispose();
  }

  Future<void> _toggleAllAgentsOrdersVisibility(bool enable) async {
    try {
      QuerySnapshot agentsSnapshot = await FirebaseFirestore.instance
          .collection('agents')
          .where('manager_id', isEqualTo: widget.managerId)
          .get();

      WriteBatch batch = FirebaseFirestore.instance.batch();

      for (var doc in agentsSnapshot.docs) {
        batch.update(doc.reference, {'canSeeOrders': enable});
      }

      await batch.commit();

      setState(() {
        _globalCanSeeOrders = enable;
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            enable
                ? '✅ تم تمكين رؤية الأوردرات لكل المناديب'
                : '❌ تم إيقاف رؤية الأوردرات لكل المناديب',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('حدث خطأ: $e')));
    }
  }

  // 💡 دالة لتفعيل أو إيقاف القبول التلقائي لجميع المناديب دفعة واحدة
  Future<void> _toggleAllAgentsAutoAccept(bool enable) async {
    try {
      QuerySnapshot agentsSnapshot = await FirebaseFirestore.instance
          .collection('agents')
          .where('manager_id', isEqualTo: widget.managerId)
          .get();

      WriteBatch batch = FirebaseFirestore.instance.batch();

      for (var doc in agentsSnapshot.docs) {
        batch.update(doc.reference, {'auto_accept': enable});
      }

      await batch.commit();

      setState(() {
        _globalAutoAccept = enable;
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            enable
                ? '✅ تم تفعيل القبول التلقائي لكل المناديب'
                : '❌ تم إيقاف القبول التلقائي لكل المناديب',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('حدث خطأ: $e')));
    }
  }

  Future<void> _updateCommissionRate(String agentId, String newRate) async {
    try {
      await FirebaseFirestore.instance.collection('agents').doc(agentId).update(
        {'commissionRate': double.tryParse(newRate) ?? 0.0},
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم تحديث نسبة العمولة بنجاح')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('حدث خطأ: $e')));
      }
    }
  }

  // دالة عرض نافذة التفاصيل (أضفها قبل دالة الـ build)
  void _showAgentDetailsDialog(DocumentSnapshot agentDoc) {
    bool isEditing = false; // عرف هذا المتغير هنا في البداية
    var data = agentDoc.data() as Map<String, dynamic>;
    String agentId = agentDoc.id;
    double currentRate = (data['commissionRate'] ?? 0.0) * 100;
    final rateController = TextEditingController(
      text: currentRate.toStringAsFixed(0),
    );

    showDialog(
      context: context,
      builder: (context) {
        // تجهيز القيم المؤقتة للأوقات للتعامل مع التعديل
        TimeOfDay? newStartTime = data['shiftStartTime'] != null
            ? TimeOfDay(
                hour: int.parse(data['shiftStartTime'].split(':')[0]),
                minute: int.parse(data['shiftStartTime'].split(':')[1]),
              )
            : null;
        TimeOfDay? newEndTime = data['shiftEndTime'] != null
            ? TimeOfDay(
                hour: int.parse(data['shiftEndTime'].split(':')[0]),
                minute: int.parse(data['shiftEndTime'].split(':')[1]),
              )
            : null;

        return StatefulBuilder(
          builder: (context, setDetailState) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Row(
              children: [
                const Icon(Icons.person_outline, color: Colors.deepPurple),
                const SizedBox(width: 10),
                Text(
                  'بيانات: ${data['agentName']}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // داخل الـ Column في _showAgentDetailsDialog ابحث عن هذا الجزء وحدثه:
                  ListTile(
                    title: Row(
                      children: [
                        Text(
                          'عدد الأوردرات: ${data['completedOrdersCount'] ?? 0}',
                        ),
                        const Spacer(),
                        // 💡 الزر الجديد للانتقال لصفحة التفاصيل
                        IconButton(
                          icon: const Icon(
                            Icons.list_alt,
                            color: Colors.deepPurple,
                          ),
                          tooltip: 'عرض تفاصيل الأوردرات',
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => AgentOrdersHistoryPage(
                                  agentId: agentId, // الـ ID الخاص بالمندوب
                                  agentName: data['agentName'] ?? 'مندوب',
                                  currentCycleId: data['currentCycleId'] ?? '0',
                                  orderCount:
                                      data['completedOrdersCount'] ??
                                      0, // 👈 ضفنا ده
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                    leading: const Icon(Icons.shopping_bag),
                  ),
                  ListTile(
                    title: Text(
                      'إجمالي الأرباح: ${data['totalEarnings'] ?? 0} ج.م',
                    ),
                    leading: const Icon(Icons.monetization_on),
                  ),
                  const Divider(),
                  StatefulBuilder(
                    builder: (context, setDetailState) {
                      return Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: rateController,
                              enabled:
                                  isEditing, // الخانة ستكون مقفولة طالما isEditing = false
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'نسبة العمولة (%)',
                                border: OutlineInputBorder(),
                                prefixIcon: Icon(Icons.percent),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            icon: Icon(isEditing ? Icons.save : Icons.edit),
                            color: isEditing ? Colors.green : Colors.blue,
                            onPressed: () async {
                              if (isEditing) {
                                // هذا هو سطر التحديث الصحيح
                                await _updateCommissionRate(
                                  agentDoc.id,
                                  rateController.text,
                                );
                              }
                              // تحديث الواجهة ليتحول الزر من تعديل إلى حفظ والعكس
                              setDetailState(() {
                                isEditing = !isEditing;
                              });
                            },
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 20),

                  // 2. أزرار اختيار الوقت مع تمييز تحت كل زر
                  Row(
                    children: [
                      // زر النهاية
                      Expanded(
                        child: Column(
                          children: [
                            OutlinedButton.icon(
                              icon: const Icon(Icons.access_time_filled),
                              label: Text(
                                newEndTime == null
                                    ? "اختر"
                                    : newEndTime!.format(context),
                              ),
                              onPressed: () async {
                                final picked = await showTimePicker(
                                  context: context,
                                  initialTime: newEndTime ?? TimeOfDay.now(),
                                  initialEntryMode: TimePickerEntryMode.input,
                                );
                                if (picked != null) {
                                  setDetailState(() => newEndTime = picked);
                                }
                              },
                            ),
                            const SizedBox(height: 5),
                            const Text(
                              "نهاية الشيفت",
                              style: TextStyle(
                                fontSize: 15,
                                color: Color.fromARGB(255, 223, 8, 8),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),

                      // زر البداية
                      Expanded(
                        child: Column(
                          children: [
                            OutlinedButton.icon(
                              icon: const Icon(Icons.access_time),
                              label: Text(
                                newStartTime == null
                                    ? "اختر"
                                    : newStartTime!.format(context),
                              ),
                              onPressed: () async {
                                final picked = await showTimePicker(
                                  context: context,
                                  initialTime: newStartTime ?? TimeOfDay.now(),
                                  initialEntryMode: TimePickerEntryMode.input,
                                );
                                if (picked != null) {
                                  setDetailState(() => newStartTime = picked);
                                }
                              },
                            ),
                            const SizedBox(height: 5),
                            const Text(
                              "بداية الشيفت",
                              style: TextStyle(
                                fontSize: 15,
                                color: Color.fromARGB(255, 5, 233, 54),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    title: const Text('المندوب متصل؟'),
                    value: data['isActive'] ?? false,
                    onChanged: (v) =>
                        setDetailState(() => data['isActive'] = v),
                  ),
                  // 💡 مفتاح التحكم في القبول التلقائي داخل نافذة التفاصيل
                  SwitchListTile(
                    title: const Text('القبول التلقائي للطلبات؟'),
                    value: data['auto_accept'] ?? false,
                    onChanged: (v) =>
                        setDetailState(() => data['auto_accept'] = v),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('إلغاء'),
              ),
              IconButton(
                icon: const Icon(Icons.delete, color: Colors.red),
                onPressed: () async {
                  // تأكيد الحذف
                  bool? confirm = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('تأكيد الحذف'),
                      content: const Text(
                        'هل أنت متأكد من حذف هذا المندوب نهائياً؟',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('لا'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text(
                            'نعم، حذف',
                            style: TextStyle(color: Colors.red),
                          ),
                        ),
                      ],
                    ),
                  );
                  if (confirm == true) {
                    await FirebaseFirestore.instance
                        .collection('agents')
                        .doc(agentId)
                        .delete();
                    Navigator.pop(context);
                  }
                },
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.deepPurple,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  await FirebaseFirestore.instance
                      .collection('agents')
                      .doc(agentId)
                      .update({
                        'commissionRate':
                            double.tryParse(rateController.text) != null
                            ? double.parse(rateController.text) / 100
                            : 0.1,
                        'isActive': data['isActive'],
                        'auto_accept':
                            data['auto_accept'], // 💡 حفظ حالة القبول التلقائي
                        'shiftStartTime': newStartTime != null
                            ? "${newStartTime!.hour.toString().padLeft(2, '0')}:${newStartTime!.minute.toString().padLeft(2, '0')}"
                            : null,
                        'shiftEndTime': newEndTime != null
                            ? "${newEndTime!.hour.toString().padLeft(2, '0')}:${newEndTime!.minute.toString().padLeft(2, '0')}"
                            : null,
                      });
                  Navigator.pop(context);
                },
                child: const Text('حفظ التغييرات'),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _updateMaxOrders(String agentPhone, int currentMax) async {
    final TextEditingController controller = TextEditingController(
      text: currentMax.toString(),
    );

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تعديل سقف أوردرات المندوب'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'العدد المسموح'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () async {
              int? newVal = int.tryParse(controller.text);
              if (newVal != null) {
                await FirebaseFirestore.instance
                    .collection('agents')
                    .doc(agentPhone)
                    .update({'maxOrders': newVal});
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('تم تحديث العدد بنجاح')),
                );
              }
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  // Function to make a phone call
  Future<void> _launchCaller(String phoneNumber) async {
    final Uri launchUri = Uri(scheme: 'tel', path: phoneNumber);
    if (await canLaunchUrl(launchUri)) {
      await launchUrl(launchUri);
    } else {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('لا يمكن إجراء المكالمة')));
    }
  }

  // Function to reset agent's account and transfer dues to manager
  Future<void> _resetAgentAccount(
    String agentId,
    double agentCurrentDues,
  ) async {
    // 1. جلب بيانات المندوب قبل أي شيء
    DocumentSnapshot agentSnapshot = await FirebaseFirestore.instance
        .collection('agents')
        .doc(agentId)
        .get();
    if (!agentSnapshot.exists) return;

    Map<String, dynamic> agentData =
        agentSnapshot.data() as Map<String, dynamic>;
    String agentName = agentData['name'] ?? 'غير معروف';
    String agentPhone = agentData['phone'] ?? '';

    // 2. كود التأكيد
    if (!mounted) return;
    bool confirm = await showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('تأكيد تصفير الحساب', textAlign: TextAlign.right),
          content: Text(
            'هل أنت متأكد من تصفير حساب المندوب وتحويل مبلغ ${agentCurrentDues.toStringAsFixed(2)} جنيه إلى أرباحك؟',
            textAlign: TextAlign.right,
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('إلغاء', style: TextStyle(color: Colors.red)),
              onPressed: () => Navigator.of(context).pop(false),
            ),
            TextButton(
              child: const Text(
                'تأكيد',
                style: TextStyle(color: Color(0xFFB39DDB)),
              ),
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ],
        );
      },
    );

    if (!confirm) return;

    try {
      String newCycleId = DateTime.now().millisecondsSinceEpoch.toString();

      await FirebaseFirestore.instance.runTransaction((transaction) async {
        DocumentReference agentRef = FirebaseFirestore.instance
            .collection('agents')
            .doc(agentId);

        transaction.update(agentRef, {
          'currentDues': 0.0,
          'totalEarnings': 0.0,
          'completedOrdersCount': 0,
          'currentCycleId': newCycleId,
        });
      });

      // 3. التوثيق في الأرشيف (الجديد)
      await FirebaseFirestore.instance.collection('earnings_archive').add({
        'agentId': agentId,
        'agentName': agentName,
        'agentPhone': agentPhone,
        'amount': agentCurrentDues,
        'timestamp': FieldValue.serverTimestamp(),
        'managerId': widget.managerId,
        'type': 'settlement',
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✅ تم تصفير حساب المندوب بنجاح وتحويل المبلغ!'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('❌ حدث خطأ أثناء تصفير الحساب: $e')),
      );
    }
  }

  // Function to show the Add Agent dialog
  Future<void> _showAddAgentDialog() async {
    setState(() {
      _shiftStartTime = null;
      _shiftEndTime = null;
    });
    _newAgentNameController.clear();
    _newAgentPhoneController.clear();
    _newAgentDuesLimitController.clear();
    _newAgentCommissionRateController.clear();
    _newAgentPaymentPhoneController.clear();
    _newAgentIdController.clear(); // 💡 مسح حقل الـ ID الجديد
    _newAgentEmailController.clear(); // 👈 ضع السطر هنا
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setDetailState) {
            return AlertDialog(
              title: const Text('إضافة مندوب جديد', textAlign: TextAlign.right),
              content: SingleChildScrollView(
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      TextField(
                        controller: _newAgentIdController,
                        decoration: const InputDecoration(
                          labelText: 'رقم الهاتف',
                          hintText: 'سيستخدم لتسجيل الدخول',
                          border: OutlineInputBorder(),
                        ),
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(11),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _newAgentNameController,
                        decoration: const InputDecoration(
                          labelText: 'اسم المندوب',
                          border: OutlineInputBorder(),
                        ),
                        keyboardType: TextInputType.text,
                      ),

                      const SizedBox(height: 10),
                      TextField(
                        controller: _newAgentEmailController,
                        decoration: const InputDecoration(
                          labelText: 'حساب الجيميل (Gmail)',
                          hintText: 'example@gmail.com',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.email),
                        ),
                        keyboardType: TextInputType.emailAddress,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              children: [
                                OutlinedButton.icon(
                                  icon: const Icon(Icons.access_time),
                                  label: Text(
                                    newStartTime == null
                                        ? "اختر"
                                        : newStartTime!.format(context),
                                  ),
                                  onPressed: () async {
                                    final picked = await showTimePicker(
                                      context: context,
                                      initialTime:
                                          newStartTime ?? TimeOfDay.now(),
                                      initialEntryMode:
                                          TimePickerEntryMode.input,
                                    );
                                    if (picked != null) {
                                      setDetailState(
                                        () => newStartTime = picked,
                                      );
                                    }
                                  },
                                ),
                                const SizedBox(height: 5),
                                const Text(
                                  "بداية الشيفت",
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              children: [
                                OutlinedButton.icon(
                                  icon: const Icon(Icons.access_time_filled),
                                  label: Text(
                                    newEndTime == null
                                        ? "اختر"
                                        : newEndTime!.format(context),
                                  ),
                                  onPressed: () async {
                                    final picked = await showTimePicker(
                                      context: context,
                                      initialTime:
                                          newEndTime ?? TimeOfDay.now(),
                                      initialEntryMode:
                                          TimePickerEntryMode.input,
                                    );
                                    if (picked != null) {
                                      setDetailState(() => newEndTime = picked);
                                    }
                                  },
                                ),
                                const SizedBox(height: 5),
                                const Text(
                                  "نهاية الشيفت",
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      TextField(
                        controller: _newAgentIdCardController,
                        decoration: const InputDecoration(
                          labelText: 'رقم البطاقة (14 رقم)',
                          border: OutlineInputBorder(),
                        ),
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(14),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _newAgentDuesLimitController,
                        decoration: const InputDecoration(
                          labelText: 'الحد الأقصى للمبلغ المستحق ',
                          border: OutlineInputBorder(),
                        ),
                        keyboardType: TextInputType.number,
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _newAgentCommissionRateController,
                        decoration: const InputDecoration(
                          labelText: 'نسبة العمولة (%)',
                          hintText: 'أدخل رقم صحيح (مثال: 20 )',
                          border: OutlineInputBorder(),
                        ),
                        keyboardType: TextInputType.number,
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _newAgentPaymentPhoneController,
                        decoration: const InputDecoration(
                          labelText: 'رقم هاتف المدير ',
                          border: OutlineInputBorder(),
                        ),
                        keyboardType: TextInputType.phone,
                      ),
                      const SizedBox(height: 10),
                    ],
                  ),
                ),
              ),
              actions: <Widget>[
                TextButton(
                  child: const Text(
                    'إغلاق',
                    style: TextStyle(color: Colors.red),
                  ),
                  onPressed: () {
                    Navigator.of(context).pop();
                  },
                ),
                TextButton(
                  child: const Text(
                    'حفظ',
                    style: TextStyle(color: Color(0xFFB39DDB)),
                  ),
                  onPressed: () async {
                    setDetailState(() {
                      _shiftStartTime = newStartTime;
                      _shiftEndTime = newEndTime;
                    });
                    await _addAgentToFirestore();
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }

  // Function to add new agent data to Firestore
  Future<void> _addAgentToFirestore() async {
    final String agentId = _newAgentIdController.text.trim();
    final String agentName = _newAgentNameController.text.trim();
    final String agentPhone = _newAgentIdController.text.trim();
    final String agentEmail = _newAgentEmailController.text
        .trim()
        .toLowerCase(); // 👈 قراءة الجيميل وتحويله لحروف صغيرة
    final String duesLimitText = _newAgentDuesLimitController.text.trim();
    final String commissionRateText = _newAgentCommissionRateController.text
        .trim();
    final String paymentPhoneNumber = _newAgentPaymentPhoneController.text
        .trim();

    if (agentId.isEmpty ||
        agentName.isEmpty ||
        agentPhone.isEmpty ||
        agentEmail.isEmpty || // 👈 التأكد من أن حقل الجيميل غير فارغ
        duesLimitText.isEmpty ||
        commissionRateText.isEmpty ||
        paymentPhoneNumber.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الرجاء ملء جميع الحقول المطلوبة')),
      );
      return;
    }
    final String idCardNumber = _newAgentIdCardController.text.trim();
    if (idCardNumber.length != 14) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('الرجاء إدخال رقم بطاقة صحيح مكون من 14 رقم'),
        ),
      );
      return;
    }

    // قائمة التجميعات المراد فحص البريد الإلكتروني فيها
    final collectionsToCheck = [
      'agents',
      'managers',
      'super_admins',
      'marketers',
      'pnges_stores',
    ];

    // تشغيل جميع الاستعلامات بشكل متوازي لتسريع العملية
    final emailChecks = collectionsToCheck.map((coll) {
      return FirebaseFirestore.instance
          .collection(coll)
          .where('gmail', isEqualTo: agentEmail)
          .get();
    });

    final results = await Future.wait([
      FirebaseFirestore.instance
          .collection('agents')
          .where('idCardNumber', isEqualTo: idCardNumber)
          .get(),
      FirebaseFirestore.instance
          .collection('agents')
          .where('agentPhone', isEqualTo: agentPhone)
          .get(),
      ...emailChecks,
    ]);

    final existingIdCard = results[0];
    final existingPhone = results[1];

    // التحقق مما إذا كان البريد الإلكتروني موجوداً في أي من التجميعات
    final isEmailExists = results
        .sublist(2)
        .any((snapshot) => snapshot.docs.isNotEmpty);

    if (existingPhone.docs.isNotEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('رقم الهاتف مستخدم بالفعل لمندوب آخر')),
      );
      return;
    }

    if (existingIdCard.docs.isNotEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('رقم البطاقة هذا مستخدم بالفعل لمندوب آخر'),
        ),
      );
      return;
    }

    if (isEmailExists) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('البريد الإلكتروني مستخدم بالفعل في النظام (حساب آخر)'),
        ),
      );
      return;
    }

    double? duesLimit = double.tryParse(duesLimitText);
    double? commissionRateInput = double.tryParse(commissionRateText);

    double? commissionRate = commissionRateInput != null
        ? (commissionRateInput / 100)
        : null;

    if (duesLimit == null || commissionRateInput == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('الرجاء إدخال أرقام صحيحة للحد الأقصى ونسبة العمولة'),
        ),
      );
      return;
    }

    try {
      DocumentSnapshot agentDoc = await FirebaseFirestore.instance
          .collection('agents')
          .doc(agentId)
          .get();

      if (agentDoc.exists) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'معرف المندوب (ID) هذا موجود بالفعل! الرجاء اختيار معرف آخر.',
            ),
          ),
        );
        return;
      }

      await FirebaseFirestore.instance.collection('agents').doc(agentId).set({
        'gmail': agentEmail, // 👈 حفظ الجيميل للمطابقة عند تسجيل دخول جوجل
        'agentName': agentName,
        'agentPhone': agentPhone,
        'commissionRate': commissionRate,
        'completedOrdersCount': 0,
        'currentDues': 0.0,
        'duesLimit': duesLimit,
        'isActive': true,
        'auto_accept':
            false, // 💡 القيمة الافتراضية للقبول التلقائي عند الإضافة
        'hasActiveOrder': false,
        'manager_id': widget.managerId,
        'paymentPhoneNumber': paymentPhoneNumber,
        'totalEarnings': 0.0,
        'status': 'idle',
        'active_orders_count': 0,
        'idCardNumber': idCardNumber,
        'shiftStartTime': _shiftStartTime != null
            ? "${_shiftStartTime!.hour.toString().padLeft(2, '0')}:${_shiftStartTime!.minute.toString().padLeft(2, '0')}"
            : null,
        'shiftEndTime': _shiftEndTime != null
            ? "${_shiftEndTime!.hour.toString().padLeft(2, '0')}:${_shiftEndTime!.minute.toString().padLeft(2, '0')}"
            : null,
        'canSeeOrders': true,
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('✅ تم إضافة المندوب بنجاح!')),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('❌ حدث خطأ أثناء إضافة المندوب: $e')),
      );
      debugPrint('Add agent error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'إدارة المناديب',
          style: TextStyle(color: Color.fromARGB(255, 14, 13, 13)),
        ),
        backgroundColor: const Color(0xFFB39DDB),
        actions: [
          // 💡 زر في أعلى الصفحة لتفعيل أو إيقاف القبول التلقائي للكل[cite: 2]
          IconButton(
            icon: Icon(
              _globalAutoAccept ? Icons.bolt : Icons.flash_off,
              color: _globalAutoAccept
                  ? Colors.amber.shade900
                  : Colors.grey.shade800,
            ),
            tooltip: _globalAutoAccept
                ? 'إيقاف القبول التلقائي لكل المناديب'
                : 'تفعيل القبول التلقائي لكل المناديب',
            onPressed: () {
              bool newState = !_globalAutoAccept;
              _toggleAllAgentsAutoAccept(newState);
            },
          ),
          IconButton(
            icon: Icon(
              _globalCanSeeOrders ? Icons.visibility : Icons.visibility_off,
              color: _globalCanSeeOrders
                  ? Colors.green.shade900
                  : Colors.red.shade900,
            ),
            tooltip: _globalCanSeeOrders
                ? 'إيقاف رؤية الأوردرات للكل'
                : 'السماح برؤية الأوردرات للكل',
            onPressed: () {
              bool newState = !_globalCanSeeOrders;
              _toggleAllAgentsOrdersVisibility(newState);
            },
          ),
          IconButton(
            icon: const Icon(
              Icons.person_add,
              color: Color.fromARGB(255, 11, 245, 3),
            ),
            onPressed: () {
              _showAddAgentDialog();
            },
            tooltip: 'إضافة مندوب جديد',
          ),
          IconButton(
            icon: const Icon(Icons.access_time),
            onPressed: () async {
              final start = await showTimePicker(
                context: context,
                initialTime: TimeOfDay.now(),
                initialEntryMode: TimePickerEntryMode.input,
              );
              if (start == null) return;
              final end = await showTimePicker(
                context: context,
                initialTime: start,
                initialEntryMode: TimePickerEntryMode.input,
              );
              if (end == null) return;
              setState(() {
                _filterStartTime = start;
                _filterEndTime = end;
                _isFilteringByShift = true;
              });
            },
          ),
          if (_isFilteringByShift)
            IconButton(
              icon: const Icon(Icons.close),
              onPressed: () => setState(() => _isFilteringByShift = false),
            ),
        ],
      ),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  labelText: 'ابحث عن مندوب بالاسم أو رقم الهاتف',
                  hintText: 'اكتب اسم أو رقم المندوب',
                  prefixIcon: const Icon(Icons.search),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: 16.0,
                    horizontal: 16.0,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    FilterChip(
                      label: const Text('كل المناديب'),
                      selected: _showAllAgents,
                      onSelected: (bool selected) {
                        setState(() {
                          _showAllAgents = selected;
                          if (selected) {
                            _showDuesOver80Percent = false;
                            _showOnlineWithOrder = false;
                            _showOnlineNoOrder = false;
                          }
                        });
                      },
                      selectedColor: const Color(0xFF673AB7),
                      checkmarkColor: Colors.white,
                      labelStyle: TextStyle(
                        color: _showAllAgents ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      label: const Text('مستحقات > 80%'),
                      selected: _showDuesOver80Percent,
                      onSelected: (bool selected) {
                        setState(() {
                          _showDuesOver80Percent = selected;
                          if (selected) {
                            _showAllAgents = false;
                            _showOnlineWithOrder = false;
                            _showOnlineNoOrder = false;
                          }
                        });
                      },
                      selectedColor: const Color(0xFF673AB7),
                      checkmarkColor: Colors.white,
                      labelStyle: TextStyle(
                        color: _showDuesOver80Percent
                            ? Colors.white
                            : Colors.black87,
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      label: const Text('متصل فقط  '),
                      selected: _showOnlineNoOrder,
                      onSelected: (bool selected) {
                        setState(() {
                          _showOnlineNoOrder = selected;
                          if (selected) {
                            _showAllAgents = false;
                            _showDuesOver80Percent = false;
                            _showOnlineWithOrder = false;
                          }
                        });
                      },
                      selectedColor: const Color(0xFF673AB7),
                      checkmarkColor: Colors.white,
                      labelStyle: TextStyle(
                        color: _showOnlineNoOrder
                            ? Colors.white
                            : Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection('agents')
                      .where('manager_id', isEqualTo: widget.managerId)
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError) {
                      return Center(
                        child: Text('خطأ في تحميل المناديب: ${snapshot.error}'),
                      );
                    }
                    if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                      return const Center(
                        child: Text('لا يوجد مناديب  حاليًا.'),
                      );
                    }

                    List<DocumentSnapshot> allAgentsDocs = snapshot.data!.docs;
                    List<DocumentSnapshot> displayAgents = [];

                    if (_currentSearchQuery.isNotEmpty) {
                      displayAgents = allAgentsDocs.where((agent) {
                        final agentData = agent.data() as Map<String, dynamic>;
                        final agentName = (agentData['agentName'] ?? '')
                            .toLowerCase();
                        final agentPhone = (agentData['agentPhone'] ?? '')
                            .toLowerCase();
                        final agentId = agent.id.toLowerCase();
                        return agentName.contains(_currentSearchQuery) ||
                            agentPhone.contains(_currentSearchQuery) ||
                            agentId.contains(_currentSearchQuery);
                      }).toList();
                    } else {
                      displayAgents = List.from(allAgentsDocs);
                    }

                    if (_showDuesOver80Percent) {
                      displayAgents = displayAgents.where((agent) {
                        final agentData = agent.data() as Map<String, dynamic>;
                        double totalEarnings =
                            (agentData['totalEarnings'] is num)
                            ? agentData['totalEarnings'].toDouble()
                            : 0.0;
                        double commissionRate =
                            (agentData['commissionRate'] is num)
                            ? agentData['commissionRate'].toDouble()
                            : 0.0;
                        double duesLimit = (agentData['duesLimit'] is num)
                            ? agentData['duesLimit'].toDouble()
                            : 0.0;

                        if (duesLimit <= 0) return false;
                        double currentDuesToPay =
                            totalEarnings * commissionRate;
                        return (currentDuesToPay / duesLimit) * 100 >= 80;
                      }).toList();
                    } else if (_showOnlineWithOrder) {
                      displayAgents = displayAgents.where((agent) {
                        final agentData = agent.data() as Map<String, dynamic>;
                        return (agentData['isActive'] ?? false) &&
                            (agentData['status'] == 'accepted');
                      }).toList();
                    } else if (_showOnlineNoOrder) {
                      displayAgents = displayAgents.where((agent) {
                        final agentData = agent.data() as Map<String, dynamic>;
                        return (agentData['isActive'] ?? false) &&
                            !(agentData['status'] == 'accepted');
                      }).toList();
                    }

                    if (_isFilteringByShift &&
                        _filterStartTime != null &&
                        _filterEndTime != null) {
                      displayAgents = displayAgents.where((agent) {
                        var data = agent.data() as Map<String, dynamic>;
                        String? startStr = data['shiftStartTime'];
                        String? endStr = data['shiftEndTime'];

                        if (startStr == null || endStr == null) return false;

                        int agentStart = _parseTimeToInt(startStr);
                        int agentEnd = _parseTimeToInt(endStr);
                        int filterStart =
                            _filterStartTime!.hour * 60 +
                            _filterStartTime!.minute;
                        int filterEnd =
                            _filterEndTime!.hour * 60 + _filterEndTime!.minute;

                        return (agentStart >= filterStart &&
                            agentEnd <= filterEnd);
                      }).toList();
                    }

                    if (displayAgents.isEmpty) {
                      return const Center(
                        child: Text(
                          'لا يوجد مناديب مطابقون للفلترة الحالية.',
                          style: TextStyle(
                            fontStyle: FontStyle.italic,
                            color: Colors.grey,
                          ),
                        ),
                      );
                    }

                    return ListView.builder(
                      itemCount: displayAgents.length,
                      itemBuilder: (context, index) {
                        var agent = displayAgents[index];
                        var agentData = agent.data() as Map<String, dynamic>;

                        String agentName =
                            agentData['agentName'] ?? 'غير معروف';
                        String agentPhone =
                            agentData['agentPhone'] ?? 'غير متاح';
                        bool isActive = agentData['isActive'] ?? false;
                        bool autoAccept =
                            agentData['auto_accept'] ??
                            false; // 💡 جلب حالة القبول التلقائي

                        double totalEarnings =
                            (agentData['totalEarnings'] is num)
                            ? agentData['totalEarnings'].toDouble()
                            : 0.0;
                        double commissionRate =
                            (agentData['commissionRate'] is num)
                            ? agentData['commissionRate'].toDouble()
                            : 0.0;
                        double duesLimit = (agentData['duesLimit'] is num)
                            ? agentData['duesLimit'].toDouble()
                            : 0.0;

                        double currentDuesToPay =
                            totalEarnings * commissionRate;

                        bool isHighDues =
                            (duesLimit > 0 &&
                            currentDuesToPay >= (0.8 * duesLimit));

                        return InkWell(
                          onTap: () => _showAgentDetailsDialog(agent),
                          child: Card(
                            margin: const EdgeInsets.symmetric(vertical: 8.0),
                            elevation: 4,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(16.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'اسم المندوب: $agentName',
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      ActionChip(
                                        avatar: Icon(
                                          Icons.circle,
                                          size: 12,
                                          color: isActive
                                              ? Colors.green
                                              : Colors.grey,
                                        ),
                                        label: Text(isActive ? 'متصل' : 'مغلق'),
                                        onPressed: () {
                                          FirebaseFirestore.instance
                                              .collection('agents')
                                              .doc(agent.id)
                                              .update({'isActive': !isActive});
                                        },
                                      ),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.settings_input_component,
                                          color: Colors.deepOrange,
                                        ),
                                        tooltip: 'سقف الأوردرات',
                                        onPressed: () => _updateMaxOrders(
                                          agent.id,
                                          (agentData['maxOrders'] ?? 4).toInt(),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'رقم الهاتف: $agentPhone',
                                        style: const TextStyle(fontSize: 16),
                                      ),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.call,
                                          color: Colors.blue,
                                        ),
                                        onPressed: () =>
                                            _launchCaller(agentPhone),
                                        tooltip: 'اتصال بالمندوب',
                                      ),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.message,
                                          color: Colors.teal,
                                        ),
                                        tooltip: 'مراسلة واتساب',
                                        onPressed: () async {
                                          String phone =
                                              agentData['agentPhone'] ?? '';
                                          phone = phone.replaceAll(
                                            RegExp(r'\D'),
                                            '',
                                          );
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
                                              mode: LaunchMode
                                                  .externalApplication,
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
                                      IconButton(
                                        icon: Icon(
                                          (agentData['canSeeOrders'] ?? true)
                                              ? Icons.visibility
                                              : Icons.visibility_off,
                                          color:
                                              (agentData['canSeeOrders'] ??
                                                  true)
                                              ? Colors.green
                                              : Colors.red,
                                        ),
                                        tooltip: 'التحكم في رؤية الأوردرات',
                                        onPressed: () {
                                          bool currentStatus =
                                              agentData['canSeeOrders'] ?? true;
                                          FirebaseFirestore.instance
                                              .collection('agents')
                                              .doc(agent.id)
                                              .update({
                                                'canSeeOrders': !currentStatus,
                                              });
                                        },
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                  // 💡 مفتاح تحكم سريع للقبول التلقائي داخل كل كارت مندوب[cite: 2]
                                  SwitchListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: const Text(
                                      'القبول التلقائي',
                                      style: TextStyle(fontSize: 14),
                                    ),
                                    value: autoAccept,
                                    onChanged: (bool value) {
                                      FirebaseFirestore.instance
                                          .collection('agents')
                                          .doc(agent.id)
                                          .update({'auto_accept': value});
                                    },
                                  ),
                                  const SizedBox(height: 5),
                                  IntrinsicHeight(
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: 80,
                                          child: Container(
                                            alignment: Alignment.center,
                                            decoration: BoxDecoration(
                                              color: isActive
                                                  ? Colors.green.shade50
                                                  : Colors.red.shade50,
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                            ),
                                            child: Text(
                                              isActive ? 'نشط' : 'غير نشط',
                                              style: TextStyle(
                                                color: isActive
                                                    ? Colors.green
                                                    : Colors.red,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Builder(
                                    builder: (context) {
                                      String endTimeStr =
                                          agentData['shiftEndTime'] ?? '--:--';
                                      bool isUrgent = false;

                                      if (endTimeStr != '--:--') {
                                        try {
                                          final now = TimeOfDay.now();
                                          final parts = endTimeStr.split(':');
                                          final endHour = int.parse(parts[0]);
                                          final endMinute = int.parse(parts[1]);

                                          int remainingMinutes =
                                              (endHour * 60 + endMinute) -
                                              (now.hour * 60 + now.minute);

                                          if (remainingMinutes <= 30) {
                                            isUrgent = true;
                                          }
                                        } catch (e) {
                                          isUrgent = false;
                                        }
                                      }

                                      return Text(
                                        'ينتهي الشيفت: $endTimeStr',
                                        style: TextStyle(
                                          fontSize: 14,
                                          color: isUrgent
                                              ? Colors.red
                                              : Colors.blueGrey,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      );
                                    },
                                  ),
                                  const SizedBox(height: 5),
                                  Row(
                                    children: [
                                      Text(
                                        'المبلغ المستحق دفعه: ${currentDuesToPay.toStringAsFixed(2)} جنيه',
                                        style: const TextStyle(
                                          fontSize: 16,
                                          color: Colors.red,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      if (isHighDues)
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8.0,
                                          ),
                                          child: Icon(
                                            Icons.warning,
                                            color: Colors.amber.shade800,
                                            size: 24,
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Center(
                                    child: ElevatedButton(
                                      onPressed: () => _resetAgentAccount(
                                        agent.id,
                                        currentDuesToPay,
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor:
                                            Colors.deepPurple.shade400,
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                      ),
                                      child: const Text('تصفير حساب المندوب'),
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
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  int _parseTimeToInt(String timeStr) {
    final parts = timeStr.split(':');
    return int.parse(parts[0]) * 60 + int.parse(parts[1]);
  }
}
