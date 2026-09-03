// ignore_for_file: use_build_context_synchronously
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:async';
import 'manager_agents_page.dart';
import 'mandoob_login_page.dart';
import 'manager_pending_orders_page.dart';
import 'create_client_order_page.dart';
import 'package:flutter/services.dart';
import 'manager_finished_orders_page.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

class ManagerHomePage extends StatefulWidget {
  final String managerName;
  final String managerId;

  const ManagerHomePage({
    super.key,
    required this.managerName,
    required this.managerId,
  });

  @override
  State<ManagerHomePage> createState() => _ManagerHomePageState();
}

class _ManagerHomePageState extends State<ManagerHomePage> {
  DateTime? _lastPressedAt;
  Map<String, dynamic>? _managerData;
  StreamSubscription<DocumentSnapshot>? _managerDataSubscription;

  final TextEditingController _newStoreNameController = TextEditingController();
  final TextEditingController _newStorePhoneController =
      TextEditingController();
  final TextEditingController _newStoreAddressController =
      TextEditingController();
  final TextEditingController _newStoreRegionController =
      TextEditingController();
  final TextEditingController _newStorePasswordController =
      TextEditingController();
  final TextEditingController _newStoreIdController = TextEditingController();

  // الألوان المستوحاة من اللوجو (برتقالي + كحلي داكن)
  final Color primaryBrandColor = const Color(0xFFFF6600); // البرتقالي الحماسي
  final Color darkNavyColor = const Color(0xFF1A2238); // الكحلي الداكن الفخم

  @override
  void initState() {
    super.initState();
    _listenToManagerData();
    _saveManagerFCMToken();
  }

  Future<void> _saveManagerFCMToken() async {
    try {
      String? token = await FirebaseMessaging.instance.getToken();
      if (token != null) {
        await FirebaseFirestore.instance
            .collection('managers')
            .doc(widget.managerId)
            .update({'fcmToken': token});
        debugPrint('تم تحديث FCM Token بنجاح: $token');
      }
    } catch (e) {
      debugPrint('خطأ في تحديث FCM Token: $e');
    }
  }

  Future<void> _clearManagerFCMToken() async {
    try {
      await FirebaseFirestore.instance
          .collection('managers')
          .doc(widget.managerId)
          .update({'fcmToken': FieldValue.delete()});

      await FirebaseMessaging.instance.deleteToken();
      debugPrint('تم مسح FCM Token بنجاح عند تسجيل الخروج');
    } catch (e) {
      debugPrint('خطأ أثناء مسح FCM Token: $e');
    }
  }

  @override
  void dispose() {
    _managerDataSubscription?.cancel();
    _newStoreNameController.dispose();
    _newStorePhoneController.dispose();
    _newStoreAddressController.dispose();
    _newStoreRegionController.dispose();
    _newStorePasswordController.dispose();
    _newStoreIdController.dispose();
    super.dispose();
  }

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
              _checkManagerDuesAndSuspend();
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
        title: Row(
          children: [
            Icon(Icons.edit_note, color: primaryBrandColor, size: 30),
            const SizedBox(width: 10),
            const Text(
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
                decoration: InputDecoration(
                  labelText: 'الاسم الجديد',
                  prefixIcon: const Icon(Icons.person_outline),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: primaryBrandColor, width: 2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 15),
              TextField(
                controller: oldPasswordController,
                decoration: InputDecoration(
                  labelText: 'كلمة السر القديمة',
                  prefixIcon: const Icon(Icons.lock_outline),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: primaryBrandColor, width: 2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                obscureText: true,
              ),
              const SizedBox(height: 15),
              TextField(
                controller: newPasswordController,
                decoration: InputDecoration(
                  labelText: 'كلمة السر الجديدة (اختياري)',
                  prefixIcon: const Icon(Icons.lock_person_outlined),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: primaryBrandColor, width: 2),
                    borderRadius: BorderRadius.circular(12),
                  ),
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
              backgroundColor: primaryBrandColor,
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
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: () {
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
                                    await _clearManagerFCMToken();

                                    final prefs =
                                        await SharedPreferences.getInstance();
                                    await prefs.clear();

                                    if (!confirmContext.mounted) return;
                                    Navigator.pop(confirmContext);
                                    Navigator.pop(dialogContext);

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
                    const SizedBox(width: 15),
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

  Future<void> _showManagerFinancialsBottomSheet() async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext context) {
        bool isManagerActive = _managerData?['isActive'] ?? true;
        String? managerPaymentPhoneNumber = _managerData?['paymentPhoneNumber'];

        return Directionality(
          textDirection: TextDirection.rtl,
          child: SingleChildScrollView(
            child: Container(
              padding: const EdgeInsets.all(20),
              height: MediaQuery.of(context).size.height * 0.75,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'تفاصيل المستحقات',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: darkNavyColor,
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
                    'المستحق الحالي: ${((_managerData?['calculatedDues'] ?? 0.0) as num).toDouble().toStringAsFixed(2)} جنيه',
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
                          icon: Icon(Icons.call, color: primaryBrandColor),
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
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _checkManagerDuesAndSuspend() async {
    if (_managerData == null) return;

    double managerCalculatedDues = (_managerData?['calculatedDues'] is num)
        ? _managerData!['calculatedDues'].toDouble()
        : 0.0;
    double managerDuesLimit = (_managerData?['duesLimit'] is num)
        ? _managerData!['duesLimit'].toDouble()
        : 0.0;
    bool managerIsActive = _managerData!['isActive'] ?? true;
    String? managerPaymentPhoneNumber = _managerData!['paymentPhoneNumber'];

    if (managerDuesLimit <= 0) return;

    double percentage = (managerCalculatedDues / managerDuesLimit) * 100;

    if (percentage >= 100 && managerIsActive) {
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
                'الرجاء سداد المبلغ المستحق: ${managerCalculatedDues.toStringAsFixed(2)} جنيه',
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
            ],
          ),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 10),
        ),
      );

      await FirebaseFirestore.instance
          .collection('managers')
          .doc(widget.managerId)
          .update({'isActive': false});

      QuerySnapshot agentsSnapshot = await FirebaseFirestore.instance
          .collection('agents')
          .where('manager_id', isEqualTo: widget.managerId)
          .get();

      WriteBatch batch = FirebaseFirestore.instance.batch();
      for (var doc in agentsSnapshot.docs) {
        batch.update(doc.reference, {'isActive': false});
      }
      await batch.commit();

      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const MandoobLoginPage()),
        (Route<dynamic> route) => false,
      );
    } else if (percentage >= 80 && percentage < 100 && managerIsActive) {
      if (!mounted) return;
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

    double calculatedDues = (_managerData?['calculatedDues'] is num)
        ? _managerData!['calculatedDues'].toDouble()
        : 0.0;

    double managerDuesLimit = (_managerData?['duesLimit'] is num)
        ? _managerData!['duesLimit'].toDouble()
        : 0.0;

    double currentDuesPercentage = (managerDuesLimit > 0)
        ? (calculatedDues / managerDuesLimit) * 100
        : 0.0;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) async {
        if (didPop) return;

        final now = DateTime.now();
        const maxDuration = Duration(seconds: 2);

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
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.grey.shade50,
        appBar: AppBar(
          title: const Text(
            'لوحة التحكم - Pngez',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          backgroundColor: darkNavyColor,
          elevation: 0,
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
              // معلومات المدير الأساسية
              Container(
                padding: const EdgeInsets.all(16),
                margin: const EdgeInsets.only(bottom: 15),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                  border: Border.all(
                    color: (isManagerActive && currentDuesPercentage >= 80)
                        ? Colors.orange.shade700
                        : (!isManagerActive
                              ? Colors.red.shade700
                              : primaryBrandColor.withValues(alpha: 0.3)),
                    width: 2,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'أهلاً: ${widget.managerName}',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: darkNavyColor,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: primaryBrandColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'مدير',
                            style: TextStyle(
                              color: primaryBrandColor,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'معرف المدير (ID): ${widget.managerId}',
                      style: const TextStyle(fontSize: 14, color: Colors.grey),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: primaryBrandColor,
                          ),
                          icon: const Icon(Icons.edit, size: 18),
                          label: const Text('تعديل بياناتي'),
                          onPressed: () {
                            _showEditProfileDialog();
                          },
                        ),
                      ],
                    ),
                    if (!isManagerActive) ...[
                      const SizedBox(height: 5),
                      const Text(
                        'حسابك موقوف. يرجى التواصل مع الإدارة للسداد.',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Colors.red,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // الأزرار الرئيسية في Grid ومنسقة باحترافية
              Expanded(
                child: GridView.builder(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 200,
                    childAspectRatio: 1.15,
                    crossAxisSpacing: 15,
                    mainAxisSpacing: 15,
                  ),
                  itemCount: 4,
                  itemBuilder: (context, index) {
                    final buttons = [
                      {
                        'title': 'إنشاء أوردر',
                        'icon': Icons.add_circle_outline_rounded,
                        'color': primaryBrandColor,
                        'onTap': isManagerActive
                            ? () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => CreateClientOrderPage(
                                      managerId: widget.managerId,
                                    ),
                                  ),
                                );
                              }
                            : null,
                      },
                      {
                        'title': 'إدارة المناديب',
                        'icon': Icons.people_alt_rounded,
                        'color': darkNavyColor,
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
                      {
                        'title': 'الطلبات المعلقة',
                        'icon': Icons.list_alt_rounded,
                        'color': darkNavyColor,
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
                        'icon': Icons.receipt_long_rounded,
                        'color': darkNavyColor,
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
            ],
          ),
        ),
      ),
    );
  }

  // تصميم زر احترافي ومرتب كـ Card عصري
  Widget _buildFeatureButton(
    BuildContext context,
    String title,
    IconData icon,
    VoidCallback? onPressed, {
    Color? buttonColor,
  }) {
    final bool isDisabled = onPressed == null;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(18),
        child: Ink(
          decoration: BoxDecoration(
            color: isDisabled ? Colors.grey.shade300 : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isDisabled
                  ? Colors.grey.shade400
                  : (buttonColor ?? darkNavyColor).withValues(alpha: 0.2),
              width: 1.5,
            ),
            boxShadow: isDisabled
                ? []
                : [
                    BoxShadow(
                      color: (buttonColor ?? darkNavyColor).withValues(
                        alpha: 0.08,
                      ),
                      blurRadius: 12,
                      offset: const Offset(0, 6),
                    ),
                  ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDisabled
                        ? Colors.grey.shade400
                        : (buttonColor ?? darkNavyColor).withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    icon,
                    size: 30,
                    color: isDisabled ? Colors.grey.shade600 : buttonColor,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    color: isDisabled ? Colors.grey.shade600 : darkNavyColor,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
