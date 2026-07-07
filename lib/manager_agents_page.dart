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

    _newAgentIdController.dispose(); // 💡 التخلص من المتحكم الجديد
    super.dispose();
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
                  ListTile(
                    title: Text('كلمة السر: ${data['password'] ?? ''}'),
                    leading: const Icon(Icons.lock),
                  ),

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
                                setDetailState(() => newEndTime = picked);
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
    _newAgentPasswordController.clear();
    _newAgentIdController.clear(); // 💡 مسح حقل الـ ID الجديد

    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setDetailState) {
            return AlertDialog(
              title: const Text('إضافة مندوب جديد', textAlign: TextAlign.right),
              content: SingleChildScrollView(
                // مرونة في السحب داخل الديالوج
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
                        // 1. تغيير نوع لوحة المفاتيح
                        keyboardType: TextInputType.number,
                        // 2. إضافة مانع للحروف والرموز
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(
                            11,
                          ), // اختياري: لحصر الطول بـ 11 رقم (طول أرقام الهاتف في مصر)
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
                      const SizedBox(height: 10),
                      TextField(
                        controller: _newAgentPasswordController,
                        decoration: const InputDecoration(
                          labelText: 'كلمة السر للمندوب',
                          border: OutlineInputBorder(),
                        ),
                        obscureText: true,
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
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
                                    setDetailState(() => newStartTime = picked);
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
                                      initialTime:
                                          newEndTime ?? TimeOfDay.now(),
                                      initialEntryMode:
                                          TimePickerEntryMode.input,
                                    );
                                    if (picked != null) {
                                      setDetailState(() => newEndTime = picked);
                                    }
                                    setDetailState(() => newEndTime = picked);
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
                          labelText: 'نسبة العمولة (%)', // تغيير النص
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
                    // استخدمنا هنا اسم الدالة الصحيح setDetailState
                    setDetailState(() {
                      _shiftStartTime = newStartTime;
                      _shiftEndTime = newEndTime;
                    });

                    // الآن استدعِ دالة الحفظ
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
    final String agentId = _newAgentIdController.text
        .trim(); // 💡 جلب الـ ID الجديد
    final String agentName = _newAgentNameController.text.trim();
    final String agentPhone = _newAgentIdController.text
        .trim(); // يأخذ نفس قيمة الـ ID
    final String duesLimitText = _newAgentDuesLimitController.text.trim();
    final String commissionRateText = _newAgentCommissionRateController.text
        .trim();
    final String paymentPhoneNumber = _newAgentPaymentPhoneController.text
        .trim();
    final String password = _newAgentPasswordController.text.trim();

    if (agentId.isEmpty || // 💡 التحقق من أن الـ ID ليس فارغاً
        agentName.isEmpty ||
        agentPhone.isEmpty ||
        duesLimitText.isEmpty ||
        commissionRateText.isEmpty ||
        paymentPhoneNumber.isEmpty ||
        password.isEmpty) {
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

    // التحقق من أن الرقم القومي غير موجود مسبقاً
    QuerySnapshot existing = await FirebaseFirestore.instance
        .collection('agents')
        .where('idCardNumber', isEqualTo: idCardNumber)
        .get();
    QuerySnapshot existingPhone = await FirebaseFirestore.instance
        .collection('agents')
        .where('agentPhone', isEqualTo: agentPhone)
        .get();

    if (existingPhone.docs.isNotEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('رقم الهاتف مستخدم بالفعل لمندوب آخر')),
      );
      return;
    }

    if (existing.docs.isNotEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('رقم البطاقة هذا مستخدم بالفعل لمندوب آخر'),
        ),
      );
      return;
    }

    double? duesLimit = double.tryParse(duesLimitText);
    double? commissionRateInput = double.tryParse(commissionRateText);

    // 💡 هنا نقسم على 100 لتحويل الـ 10 إلى 0.10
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
      // 💡 التحقق مما إذا كان الـ ID موجوداً بالفعل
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

      // 💡 استخدام الـ ID المدخل كـ Document ID
      await FirebaseFirestore.instance.collection('agents').doc(agentId).set({
        'agentName': agentName,
        'agentPhone': agentPhone,
        'commissionRate': commissionRate,
        'completedOrdersCount': 0,
        'currentDues': 0.0,
        'duesLimit': duesLimit,
        'isActive': true,
        'hasActiveOrder': false,
        'manager_id': widget.managerId,
        'password': password,
        'paymentPhoneNumber': paymentPhoneNumber,
        'totalEarnings': 0.0,
        'status': 'idle', // Default to no active order
        'active_orders_count': 0,
        'idCardNumber': idCardNumber, // ✅ الرقم القومي
        'shiftStartTime': _shiftStartTime != null
            ? "${_shiftStartTime!.hour.toString().padLeft(2, '0')}:${_shiftStartTime!.minute.toString().padLeft(2, '0')}"
            : null,
        'shiftEndTime': _shiftEndTime != null
            ? "${_shiftEndTime!.hour.toString().padLeft(2, '0')}:${_shiftEndTime!.minute.toString().padLeft(2, '0')}"
            : null,
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('✅ تم إضافة المندوب بنجاح!')),
      );
      Navigator.of(context).pop(); // إغلاق مربع الحوار بعد الإضافة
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
          IconButton(
            icon: const Icon(
              Icons.person_add,
              color: Color.fromARGB(255, 11, 245, 3),
            ),
            onPressed: () {
              _showAddAgentDialog(); // Show add agent dialog from this page
            },
            tooltip: 'إضافة مندوب جديد',
          ),
          IconButton(
            icon: const Icon(Icons.access_time), // أيقونة الوقت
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
                initialEntryMode:
                    TimePickerEntryMode.input, // أضف هذه أيضاً لتكون ديجيتال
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
        textDirection: TextDirection.rtl, // Right-to-left for Arabic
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
              // Filter Chips
              SingleChildScrollView(
                // 💡 مرونة في السحب الأفقي للفلاتر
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
                          // 💡 لا نحتاج لاستدعاء _onSearchChanged هنا
                          // لأن تغيير الـ bool variables سيؤدي إلى إعادة بناء الـ StreamBuilder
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
                          // أضف هذا الجزء بعد انتهاء الـ if الخاصة بالفلترة القديمة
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
                // 💡 مرونة في السحب الرأسي لقائمة المناديب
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

                    // 💡 هنا يتم تطبيق الفلترة والبحث بمرونة
                    List<DocumentSnapshot> allAgentsDocs = snapshot.data!.docs;
                    List<DocumentSnapshot> displayAgents = [];

                    // 1. تطبيق فلتر البحث النصي
                    if (_currentSearchQuery.isNotEmpty) {
                      displayAgents = allAgentsDocs.where((agent) {
                        final agentData = agent.data() as Map<String, dynamic>;
                        final agentName = (agentData['agentName'] ?? '')
                            .toLowerCase();
                        final agentPhone = (agentData['agentPhone'] ?? '')
                            .toLowerCase();
                        final agentId = agent.id
                            .toLowerCase(); // 💡 تم تصحيح هذا السطر
                        return agentName.contains(_currentSearchQuery) ||
                            agentPhone.contains(_currentSearchQuery) ||
                            agentId.contains(_currentSearchQuery);
                      }).toList();
                    } else {
                      displayAgents = List.from(
                        allAgentsDocs,
                      ); // لو مفيش بحث، اعرض كل المناديب
                    }

                    // 2. تطبيق فلاتر الـ FilterChip
                    if (_showDuesOver80Percent) {
                      displayAgents = displayAgents.where((agent) {
                        final agentData = agent.data() as Map<String, dynamic>;
                        // 💡 مرونة في قراءة الأرقام من Firestore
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
                        // 💡 مرونة في قراءة القيم المنطقية
                        return (agentData['isActive'] ?? false) &&
                            (agentData['status'] == 'accepted');
                      }).toList();
                    } else if (_showOnlineNoOrder) {
                      displayAgents = displayAgents.where((agent) {
                        final agentData = agent.data() as Map<String, dynamic>;
                        // 💡 مرونة في قراءة القيم المنطقية
                        return (agentData['isActive'] ?? false) &&
                            !(agentData['status'] == 'accepted');
                      }).toList();
                    }
                    // لو _showAllAgents True، مش هنعمل فلترة إضافية لأن displayAgents هتكون already كل المناديب (أو اللي مطابقين للبحث النصي)
                    // 4. تطبيق الفلترة الجديدة (الشيفت) - هنا مكانها الصحيح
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
                            agentData['agentName'] ??
                            'غير معروف'; // 💡 مرونة في النص
                        String agentPhone =
                            agentData['agentPhone'] ??
                            'غير متاح'; // 💡 مرونة في النص
                        bool isActive =
                            agentData['isActive'] ??
                            false; // 💡 مرونة في القيمة المنطقية
                        // 💡 مرونة في قراءة الأرقام
                        double totalEarnings =
                            (agentData['totalEarnings'] is num)
                            ? agentData['totalEarnings'].toDouble()
                            : 0.0;
                        double commissionRate =
                            (agentData['commissionRate'] is num)
                            ? agentData['commissionRate'].toDouble()
                            : 0.0;
                        double duesLimit =
                            (agentData['duesLimit'] is num) // 💡 جلب duesLimit
                            ? agentData['duesLimit'].toDouble()
                            : 0.0;

                        double currentDuesToPay =
                            totalEarnings * commissionRate;

                        // 💡 تحديد ما إذا كانت المستحقات أعلى من 80%
                        bool isHighDues =
                            (duesLimit > 0 &&
                            currentDuesToPay >= (0.8 * duesLimit));

                        return InkWell(
                          onTap: () => _showAgentDetailsDialog(
                            agent,
                          ), // استدعاء دالة التفاصيل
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
                                      // زر متصل/مغلق الحالي
                                      ActionChip(
                                        avatar: Icon(
                                          Icons.circle,
                                          size: 12,
                                          color:
                                              (agentData['isActive'] ?? false)
                                              ? Colors.green
                                              : Colors.grey,
                                        ),
                                        label: Text(
                                          (agentData['isActive'] ?? false)
                                              ? 'متصل'
                                              : 'مغلق',
                                        ),
                                        onPressed: () {
                                          FirebaseFirestore.instance
                                              .collection('agents')
                                              .doc(agent.id)
                                              .update({
                                                'isActive':
                                                    !(agentData['isActive'] ??
                                                        false),
                                              });
                                        },
                                      ),

                                      // 💡 الزر الجديد "مقابل له" مباشرة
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
                                      const SizedBox(height: 5),

                                      IconButton(
                                        icon: const Icon(
                                          Icons.call,
                                          color: Colors.blue,
                                        ),
                                        onPressed: () =>
                                            _launchCaller(agentPhone),
                                        tooltip: 'اتصال بالمندوب',
                                      ),
                                      const SizedBox(height: 5),

                                      // أضف هذا الجزء بجانب زر الاتصال (أو استبدله به إذا أردت)
                                      IconButton(
                                        icon: const Icon(
                                          Icons.message,
                                          color: Colors.teal,
                                        ), // أيقونة واتساب
                                        tooltip: 'مراسلة واتساب',
                                        onPressed: () async {
                                          // 1. استخراج الرقم وتنظيفه
                                          String phone =
                                              agentData['agentPhone'] ?? '';
                                          phone = phone.replaceAll(
                                            RegExp(r'\D'),
                                            '',
                                          );

                                          // 2. إضافة رمز الدولة (تأكد من تعديل '20' لرمز دولتك)
                                          if (phone.startsWith('0')) {
                                            phone = '20${phone.substring(1)}';
                                          } else if (!phone.startsWith('20')) {
                                            phone = '20$phone';
                                          }

                                          // 3. بناء رابط واتساب
                                          final Uri whatsappUrl = Uri.parse(
                                            "https://wa.me/$phone",
                                          );

                                          // 4. فتح الرابط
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
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                  IntrinsicHeight(
                                    // هذا يضمن أن كل العناصر في الصف تأخذ نفس الارتفاع
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width:
                                              80, // عرض ثابت ليحافظ على التناسق
                                          child: Container(
                                            alignment:
                                                Alignment.center, // توسيط النص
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
                                          // 💡 اللون يتغير تلقائياً للأحمر عند اقتراب الوقت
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
                                    // 💡 إضافة Row لعرض المبلغ والتحذير
                                    children: [
                                      Text(
                                        'المبلغ المستحق دفعه: ${currentDuesToPay.toStringAsFixed(2)} جنيه',
                                        style: const TextStyle(
                                          fontSize: 16,
                                          color: Colors.red,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      if (isHighDues) // 💡 عرض أيقونة التحذير بشكل شرطي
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
      // 💡 هنا تم إضافة الـ BannerAdWidget في الـ bottomNavigationBar
    );
  }

  int _parseTimeToInt(String timeStr) {
    final parts = timeStr.split(':');
    return int.parse(parts[0]) * 60 + int.parse(parts[1]);
  }
}
