// ignore_for_file: use_build_context_synchronously
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart'; // For making phone calls
import 'dart:async'; // For StreamSubscription
import 'manager_agents_page.dart'; // Make sure this path is correct
import 'mandoob_login_page.dart'; // Make sure this path is correct
import 'manager_pending_orders_page.dart'; // Make sure this path is correct
import 'create_client_order_page.dart';
import 'package:flutter/services.dart';
import 'manager_finished_orders_page.dart';

class ManagerHomePage extends StatefulWidget {
  final String managerName;
  final String managerId; // معرف المدير، يتم تمريره هنا

  const ManagerHomePage({
    super.key,
    required this.managerName,
    required this.managerId, // يجب أن يكون managerId مطلوبًا هنا
  });

  @override
  State<ManagerHomePage> createState() => _ManagerHomePageState();
}

class _ManagerHomePageState extends State<ManagerHomePage> {
  DateTime? _lastPressedAt;
  Map<String, dynamic>? _managerData; // To store current manager's data
  StreamSubscription<DocumentSnapshot>? _managerDataSubscription;

  // Controllers for adding new store dialog
  final TextEditingController _newStoreNameController = TextEditingController();
  final TextEditingController _newStorePhoneController =
      TextEditingController();
  final TextEditingController _newStoreAddressController =
      TextEditingController();
  final TextEditingController _newStoreRegionController =
      TextEditingController();
  final TextEditingController _newStorePasswordController =
      TextEditingController();
  // 💡 إضافة متحكم جديد لمعرف المحل
  final TextEditingController _newStoreIdController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _listenToManagerData(); // Start listening to manager's data
  }

  @override
  void dispose() {
    _managerDataSubscription?.cancel();
    _newStoreNameController.dispose();
    _newStorePhoneController.dispose();
    _newStoreAddressController.dispose();
    _newStoreRegionController.dispose();
    _newStorePasswordController.dispose();
    _newStoreIdController.dispose(); // 💡 التخلص من المتحكم الجديد
    super.dispose();
  }

  // Listen to real-time updates for the manager's own document
  void _listenToManagerData() {
    _managerDataSubscription = FirebaseFirestore.instance
        .collection('managers')
        .doc(widget.managerId)
        .snapshots()
        .listen(
          (snapshot) {
            if (snapshot.exists && snapshot.data() != null) {
              setState(() {
                _managerData = snapshot.data() as Map<String, dynamic>;
              });
              _checkManagerDuesAndSuspend(); // Check manager's dues on update
            }
          },
          onError: (error) {
            debugPrint('Error listening to manager data: $error');
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('خطأ في تحميل بيانات المدير: $error')),
              );
            }
          },
        );
  }

  void _showEditProfileDialog() {
    final nameController = TextEditingController(text: _managerData?['name']);
    final oldPasswordController = TextEditingController();
    final newPasswordController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.edit_note, color: Colors.deepPurple, size: 30),
            SizedBox(width: 10),
            Text(
              'تعديل بياناتي',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'الاسم الجديد',
                  prefixIcon: Icon(Icons.person_outline),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 15),
              TextField(
                controller: oldPasswordController,
                decoration: const InputDecoration(
                  labelText: 'كلمة السر القديمة',
                  prefixIcon: Icon(Icons.lock_outline),
                  border: OutlineInputBorder(),
                ),
                obscureText: true,
              ),
              const SizedBox(height: 15),
              TextField(
                controller: newPasswordController,
                decoration: const InputDecoration(
                  labelText: 'كلمة السر الجديدة (اختياري)',
                  prefixIcon: Icon(Icons.lock_person_outlined),
                  border: OutlineInputBorder(),
                ),
                obscureText: true,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.deepPurple,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () async {
              if (_managerData?['password'] == oldPasswordController.text) {
                final updateData = {'managerName': nameController.text};
                if (newPasswordController.text.isNotEmpty) {
                  updateData['password'] = newPasswordController.text;
                }

                await FirebaseFirestore.instance
                    .collection('managers')
                    .doc(widget.managerId)
                    .update(updateData);

                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('تم تحديث البيانات بنجاح'),
                    backgroundColor: Colors.green,
                  ),
                );
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('كلمة السر القديمة غير صحيحة'),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            },
            child: const Text('حفظ التغييرات'),
          ),
        ],
      ),
    );
  }

  // Function to handle manager logout (now as a bottom sheet)
  Future<void> _showLogoutBottomSheet() async {
    await showModalBottomSheet(
      context: context,
      builder: (BuildContext dialogContext) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Container(
            padding: const EdgeInsets.all(20),
            height: 200,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Text(
                  'متأكد من تسجيل الخروج؟',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),

                Row(
                  children: [
                    // 1. زر تسجيل الخروج (يفتح نافذة تأكيد أولاً)
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: () {
                          // فتح نافذة التأكيد قبل التنفيذ
                          showDialog(
                            context: dialogContext,
                            builder: (confirmContext) => AlertDialog(
                              title: const Text('تأكيد تسجيل الخروج'),
                              content: const Text('هل متأكد من تسجيل الخروج؟'),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(confirmContext),
                                  child: const Text('إلغاء'),
                                ),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.red,
                                  ),
                                  onPressed: () async {
                                    // مسح البيانات بعد التأكيد
                                    final prefs =
                                        await SharedPreferences.getInstance();
                                    await prefs.clear();

                                    // إغلاق نافذتي التأكيد والـ BottomSheet
                                    if (!confirmContext.mounted) return;
                                    Navigator.pop(confirmContext);
                                    Navigator.pop(dialogContext);

                                    // الانتقال لصفحة تسجيل الدخول
                                    if (!context.mounted) return;
                                    Navigator.pushAndRemoveUntil(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) =>
                                            const MandoobLoginPage(),
                                      ),
                                      (route) => false,
                                    );
                                  },
                                  child: const Text(
                                    'موافق',
                                    style: TextStyle(color: Colors.white),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                        child: const Text('تسجيل الخروج'),
                      ),
                    ),

                    const SizedBox(width: 15), // مسافة بين الزرين
                    // 2. زر الإلغاء (يغلق الـ BottomSheet فقط)
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        child: const Text('إلغاء'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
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

  // Function to show Manager's Financial Details as a bottom sheet
  Future<void> _showManagerFinancialsBottomSheet() async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true, // Allow content to be scrollable
      builder: (BuildContext context) {
        bool isManagerActive = _managerData?['isActive'] ?? true;
        // 💡 جلب إجمالي الأرباح ونسبة العمولة من حقل 'totalEarnings' و 'commissionRate'
        // ✅ خليه يقرأ من السيرفر مباشرة:

        String? managerPaymentPhoneNumber = _managerData?['paymentPhoneNumber'];

        return Directionality(
          textDirection: TextDirection.rtl, // Right-to-left for Arabic
          child: SingleChildScrollView(
            child: Container(
              padding: const EdgeInsets.all(20),
              // Use MediaQuery to make it responsive to keyboard and content
              height:
                  MediaQuery.of(context).size.height *
                  0.75, // 75% of screen height
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'تفاصيل المستحقات',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF673AB7),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.grey),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const Divider(),
                  const SizedBox(height: 10),
                  Text(
                    'الاجمالي من التوصيل: ${((_managerData?['totalEarnings'] ?? 0.0) as num).toDouble().toStringAsFixed(2)} جنيه',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.green,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'المستحق الحالي  :${((_managerData?['calculatedDues'] ?? 0.0) as num).toDouble().toStringAsFixed(2)} جنيه', // 💡 عرض المبلغ المحسوب
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.red,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'يرجى سداد المستحق الحالي قبل ان يصل لهذا الحد: ${((_managerData?['duesLimit'] ?? 0.0) as num).toDouble().toStringAsFixed(2)} جنيه',
                    style: const TextStyle(fontSize: 16, color: Colors.grey),
                  ),
                  const SizedBox(height: 10),
                  if (managerPaymentPhoneNumber != null &&
                      managerPaymentPhoneNumber.isNotEmpty)
                    Row(
                      children: [
                        Text(
                          'رقم الدفع: $managerPaymentPhoneNumber',
                          style: const TextStyle(
                            fontSize: 16,
                            color: Colors.grey,
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          icon: const Icon(
                            Icons.call,
                            color: Color(0xFF673AB7),
                          ),
                          onPressed: () =>
                              _launchCaller(managerPaymentPhoneNumber),
                          tooltip: 'اتصال برقم الدفع',
                        ),
                      ],
                    )
                  else
                    const Text('رقم الدفع: غير متاح حالياً'),
                  const SizedBox(height: 10),
                  if (!isManagerActive)
                    const Text(
                      'حسابك موقوف. يرجى التواصل مع الإدارة للسداد.',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.red,
                      ),
                    ),
                  // Add more financial details or graphs if needed
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // Function to check manager's dues and suspend account if necessary
  Future<void> _checkManagerDuesAndSuspend() async {
    if (_managerData == null) return;

    // هنقرأ المستحقات جاهزة من السيرفر (تأكد إن السيرفر بيحطها في حقل 'calculatedDues')
    double managerCalculatedDues = (_managerData?['calculatedDues'] is num)
        ? _managerData!['calculatedDues'].toDouble()
        : 0.0;
    double managerDuesLimit = (_managerData?['duesLimit'] is num)
        ? _managerData!['duesLimit'].toDouble()
        : 0.0;
    bool managerIsActive = _managerData!['isActive'] ?? true;
    String? managerPaymentPhoneNumber = _managerData!['paymentPhoneNumber'];

    if (managerDuesLimit <= 0) {
      // Avoid division by zero or illogical limits
      return;
    }

    // 💡 استخدام managerCalculatedDues في حساب النسبة المئوية
    double percentage = (managerCalculatedDues / managerDuesLimit) * 100;

    if (percentage >= 100 && managerIsActive) {
      // Manager account suspension
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Text(
                '❌ تم إيقاف حسابك كمدير بسبب تجاوز حد المستحقات!',
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                'الرجاء سداد المبلغ المستحق: ${managerCalculatedDues.toStringAsFixed(2)} جنيه', // 💡 عرض المبلغ المحسوب
                textAlign: TextAlign.right,
                style: const TextStyle(color: Colors.white),
              ),
              if (managerPaymentPhoneNumber != null &&
                  managerPaymentPhoneNumber.isNotEmpty)
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      'رقم الدفع: $managerPaymentPhoneNumber',
                      textAlign: TextAlign.right,
                      style: const TextStyle(color: Colors.white),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(Icons.call, color: Colors.white),
                      onPressed: () => _launchCaller(managerPaymentPhoneNumber),
                      tooltip: 'اتصال برقم الدفع',
                    ),
                  ],
                ),
              const Text(
                'سيتم إيقاف جميع المناديب التابعين لك.',
                textAlign: TextAlign.right,
                style: TextStyle(color: Colors.white),
              ),
            ],
          ),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 10),
        ),
      );

      // Update manager's isActive status
      await FirebaseFirestore.instance
          .collection('managers')
          .doc(widget.managerId)
          .update({'isActive': false});

      // Update all agents under this manager to isActive: false
      QuerySnapshot agentsSnapshot = await FirebaseFirestore.instance
          .collection('agents')
          .where('manager_id', isEqualTo: widget.managerId)
          .get();

      WriteBatch batch = FirebaseFirestore.instance.batch();
      for (var doc in agentsSnapshot.docs) {
        batch.update(doc.reference, {'isActive': false});
      }
      await batch.commit();

      // Force logout the manager
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const MandoobLoginPage()),
        (Route<dynamic> route) => false,
      );
    } else if (percentage >= 80 && percentage < 100 && managerIsActive) {
      // Warning for 80% threshold
      if (!mounted) return;
      debugPrint(
        'Manager Dues Warning: Percentage is ${percentage.toStringAsFixed(2)}%',
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '⚠️ تنبيه: لقد وصلت إلى ${percentage.toStringAsFixed(0)}% من حد المستحقات. يرجى السداد لتجنب إيقاف الحساب.',
            textAlign: TextAlign.right,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          backgroundColor: Colors.orange,
          duration: const Duration(seconds: 5),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    bool isManagerActive = _managerData?['isActive'] ?? true;

    // 💡 جلب القيمة من السيرفر مباشرة
    double calculatedDues = (_managerData?['calculatedDues'] is num)
        ? _managerData!['calculatedDues'].toDouble()
        : 0.0;

    double managerDuesLimit = (_managerData?['duesLimit'] is num)
        ? _managerData!['duesLimit'].toDouble()
        : 0.0;

    // 💡 حساب النسبة المئوية باستخدام القيمة القادمة من السيرفر
    double currentDuesPercentage = (managerDuesLimit > 0)
        ? (calculatedDues / managerDuesLimit) * 100
        : 0.0;
    return PopScope(
      canPop: false, // نمنع الخروج التلقائي
      onPopInvokedWithResult: (bool didPop, Object? result) async {
        if (didPop) return;

        final now = DateTime.now();
        const maxDuration = Duration(seconds: 2);

        // إذا كان الوقت منذ آخر ضغطة أكبر من ثانيتين
        if (_lastPressedAt == null ||
            now.difference(_lastPressedAt!) > maxDuration) {
          _lastPressedAt = now;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('اضغط مرة أخرى للخروج من التطبيق'),
              duration: Duration(seconds: 2),
            ),
          );
        } else {
          // إذا ضغط مرة أخرى في أقل من ثانيتين، نخرج من التطبيق
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            'لوحة التحكم ',
            style: TextStyle(color: Colors.white),
          ),
          backgroundColor: const Color(0xFFB39DDB),
          actions: [
            IconButton(
              icon: const Icon(
                Icons.account_balance_wallet,
                color: Colors.white,
              ),
              onPressed: isManagerActive
                  ? _showManagerFinancialsBottomSheet
                  : null,
              tooltip: 'تفاصيل الأرباح والمستحقات',
            ),
            IconButton(
              icon: const Icon(Icons.logout, color: Colors.white),
              onPressed: _showLogoutBottomSheet,
              tooltip: 'تسجيل الخروج',
            ),
          ],
        ),
        body: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // معلومات المدير الأساسية (بدون تفاصيل الأرباح والمستحقات هنا)
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 15),
                decoration: BoxDecoration(
                  color: Colors.deepPurple.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color:
                        (isManagerActive &&
                            currentDuesPercentage >=
                                80) // 💡 استخدام النسبة المحسوبة
                        ? Colors.orange.shade700
                        : (!isManagerActive
                              ? Colors.red.shade700
                              : Colors.transparent),
                    width: 2,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'أهلاً: ${widget.managerName}',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF673AB7),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'معرف المدير (ID): ${widget.managerId}',
                      style: const TextStyle(fontSize: 15, color: Colors.grey),
                    ),
                    const SizedBox(height: 5),

                    // أضف هذا الزر تحت النص الذي يعرض اسم المدير
                    TextButton.icon(
                      icon: const Icon(Icons.edit),
                      label: const Text('تعديل بياناتي'),
                      onPressed: () {
                        _showEditProfileDialog(); // سنقوم بإنشاء هذه الدالة
                      },
                    ),
                    const SizedBox(height: 10),
                    if (!isManagerActive)
                      const Text(
                        'حسابك موقوف. يرجى التواصل مع الإدارة للسداد.',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.red,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              // الأزرار الرئيسية في منتصف الصفحة
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 20,
                  ),
                  child: GridView.builder(
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent:
                          200, // الزر لن يزيد عرضه عن 200، سيتوزع العدد حسب عرض الشاشة
                      childAspectRatio: 1.3, // نسبة تضمن تناسق شكل الزر
                      crossAxisSpacing: 15, // مسافة أفقية بين الأزرار
                      mainAxisSpacing: 15, // مسافة رأسية بين الأزرار
                    ),
                    itemCount: 4,
                    itemBuilder: (context, index) {
                      // تعريف بيانات الأزرار
                      final buttons = [
                        {
                          'title': 'إنشاء أوردر ', // نص أوضح وأقوى
                          'icon': Icons
                              .add_circle_outline_rounded, // أيقونة أكثر احترافية ودقة
                          'color': const Color(
                            0xFFE64A19,
                          ), // لون برتقالي محروق (جذاب جداً ومختلف عن باقي ألوان الواجهة)
                          'onTap': isManagerActive
                              ? () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) =>
                                          CreateClientOrderPage(
                                            managerId: widget.managerId,
                                          ),
                                    ),
                                  );
                                }
                              : null,
                        },
                        {
                          'title': 'إدارة المناديب',
                          'icon': Icons.people_alt,
                          'color': const Color(0xFF008080), // فيروزي غامق
                          'onTap': isManagerActive
                              ? () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => ManagerAgentsPage(
                                        managerId: widget.managerId,
                                      ),
                                    ),
                                  );
                                }
                              : null,
                        },

                        // في قائمة الأزرار داخل ManagerHomePage
                        {
                          'title': 'الطلبات المعلقة',
                          'icon': Icons.list_alt,
                          'color': const Color(0xFF008080), // فيروزي غامق
                          'onTap': isManagerActive
                              ? () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) =>
                                          ManagerPendingOrdersPage(
                                            managerId: widget.managerId,
                                          ),
                                    ),
                                  );
                                }
                              : null,
                        },
                        {
                          'title': 'الطلبات والأرباح',
                          'icon': Icons.receipt_long,
                          'color': const Color(0xFF008080), // فيروزي غامق
                          // لون مختلف قليلاً لتمييزه
                          'onTap': isManagerActive
                              ? () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) =>
                                          ManagerFinishedOrdersPage(
                                            managerId: widget.managerId,
                                          ),
                                    ),
                                  );
                                }
                              : null,
                        },
                      ];

                      final item = buttons[index];

                      // هنا نستخدم الدالة _buildFeatureButton الخاصة بك مع تمرير اللون الفيروزي
                      return _buildFeatureButton(
                        context,
                        item['title'] as String,
                        item['icon'] as IconData,
                        item['onTap'] as VoidCallback?,
                        buttonColor: item['color'] as Color,
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ), // لا يوجد bottomNavigationBar هنا، تم نقل زر الطلبات المعلقة لزر عادي
    );
  }

  // Helper widget for main feature buttons
  Widget _buildFeatureButton(
    BuildContext context,
    String title,
    IconData icon,
    VoidCallback? onPressed, {
    Color? buttonColor,
  }) {
    return ElevatedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 30, color: Colors.white),
      label: Text(
        title,
        style: const TextStyle(
          fontSize: 20,
          color: Colors.white,
          fontWeight: FontWeight.bold, // لجعل الخط بارزاً أكثر مع الظل
          shadows: [
            Shadow(
              blurRadius: 4.0, // مدى انتشار الظل
              color: Colors.black45, // لون الظل (أسود شفاف)
              offset: Offset(1.0, 1.0), // إزاحة الظل (يمين وأسفل قليلاً)
            ),
          ],
        ),
      ),
      // استبدل السطر الثابت بـ null أو قيم أصغر ليأخذ الزر مساحته بحرية داخل الخلية
      style: ElevatedButton.styleFrom(
        backgroundColor: buttonColor ?? const Color.fromARGB(255, 13, 139, 80),
        padding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 15,
        ), // تقليل الحشو قليلاً
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        elevation: 8,
        // احذف minimumSize: const Size(250, 70)
        // أو اجعلها مرنة:
        minimumSize: const Size(120, 60),
      ),
    );
  }
}
