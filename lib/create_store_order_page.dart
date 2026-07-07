// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'stores_map_screen.dart'; // تأكد أن اسم ملف الخريطة مطابق لهذا الاسم تماماً
import 'package:geolocator/geolocator.dart'; // تأكد من إضافتها في pubspec.yaml
import 'package:latlong2/latlong.dart'; // تأكد من استيراد هذه المكتبة
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'mandoob_login_page.dart'; // Make sure this path is correct
import 'stores_home_order.dart'; // تأكد أن اسم الملف مطابق تماماً
import 'package:url_launcher/url_launcher.dart';
import 'dart:async';
import 'privacy_policy_page.dart';

class CreateStoreOrderPage extends StatefulWidget {
  final String storePhone; // سنستخدم رقم الهاتف كمعرف
  final String storeName;
  final String? initialStoreAddress; // 1. أضف هذا السطر
  final String managerId; // <--- تعريف المتغير
  const CreateStoreOrderPage({
    super.key,
    required this.storePhone,
    required this.storeName,
    required this.initialStoreAddress,
    required this.managerId, // <--- إضافته في الكونستراكتور
  });

  @override
  State<CreateStoreOrderPage> createState() => _CreateStoreOrderPageState();
}

class _CreateStoreOrderPageState extends State<CreateStoreOrderPage> {
  final Map<String, String> _addressHistory = {}; // Key: العنوان, Value: السعر
  StreamSubscription? _orderSubscription;
  String finalOrderId = "";
  late String activeManagerId;
  String currentManagerName = "اختيار الشركة";
  DateTime? _lastPressedAt;
  double _calculateDistanceInKm(double agentLat, double agentLng) {
    if (_currentLat == null || _currentLng == null) return 9999.0;
    final Distance distance = const Distance();
    return distance.as(
      LengthUnit.Kilometer,
      LatLng(_currentLat!, _currentLng!),
      LatLng(agentLat, agentLng),
    );
  }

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
  final TextEditingController _shippingPriceCtrl = TextEditingController();
  final TextEditingController _addressCtrl =
      TextEditingController(); // حقل العنوان
  String _currentAgentSearchQuery = '';
  double? _currentLat;
  double? _currentLng;
  bool _isGettingLocation = true;

  bool _isLoading = false;
  @override
  void initState() {
    super.initState();
    activeManagerId = widget.managerId;
    _loadHistory();
    _loadSavedCompany();
    String storeInfo =
        "${widget.storeName}\n${widget.initialStoreAddress ?? ''}\n${widget.storePhone}";
    _fromController.text = storeInfo;
    _getCurrentLocation();
    _checkPendingRatings();
  }

  @override
  void dispose() {
    _orderSubscription?.cancel(); // إغلاق المراقبة عند الخروج من الصفحة
    _fromController.dispose();
    _toController.dispose();
    _detailsController.dispose();
    _deliveryPriceController.dispose();
    _searchAgentController.dispose();
    _shippingPriceCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  // 1. تأكد من تعريف Controller لسعر التوصيل
  // 2. دالة تحميل التاريخ
  Future<void> _loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    List<String>? historyList = prefs.getStringList('address_history');
    if (historyList != null) {
      setState(() {
        for (var item in historyList) {
          var parts = item.split('|'); // هنحفظهم بالشكل "العنوان|السعر"
          if (parts.length == 2) {
            _addressHistory[parts[0]] = parts[1];
          }
        }
      });
    }
  }

  // 3. دالة حفظ العنوان الجديد
  Future<void> _saveToHistory(String address, String price) async {
    if (address.isEmpty || price.isEmpty) return;
    setState(() {
      _addressHistory[address] = price;
    });
    final prefs = await SharedPreferences.getInstance();
    List<String> listToSave = _addressHistory.entries
        .map((e) => "${e.key}|${e.value}")
        .toList();
    await prefs.setStringList('address_history', listToSave);
  }

  // دالة للتحقق من الأوردرات القديمة المكتملة عند فتح الصفحة
  Future<void> _checkPendingRatings() async {
    // 1. استعلام لجلب الأوردرات المكتملة ولم يتم تقييمها بعد لهذا المحل
    var querySnapshot = await FirebaseFirestore.instance
        .collection('client_orders')
        .where('manager_store_id', isEqualTo: widget.storePhone)
        .where('status', isEqualTo: 'completed')
        .where('isRated', isNotEqualTo: true)
        .get();

    // 2. التحقق من وجود نتائج
    if (querySnapshot.docs.isNotEmpty) {
      var doc = querySnapshot.docs.first; // نأخذ أول طلب غير مقيم

      if (mounted) {
        _showRatingDialog(doc, doc['agentId'], doc['customerAddress']);
      }
    }
  }

  void _showShippingRatesDialogs(String storeId) {
    bool isLoading = false;
    List<Map<String, dynamic>> rows = [];
    final collectionRef = FirebaseFirestore.instance
        .collection('pnges_stores')
        .doc(storeId)
        .collection('shipping_rates');

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          // جلب البيانات مرة واحدة فقط عند فتح النافذة
          return FutureBuilder<QuerySnapshot>(
            future: collectionRef.get(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting &&
                  rows.isEmpty) {
                return const AlertDialog(
                  content: SizedBox(
                    height: 100,
                    child: Center(child: CircularProgressIndicator()),
                  ),
                );
              }

              // تهيئة البيانات عند التحميل لأول مرة
              if (rows.isEmpty && snapshot.hasData) {
                for (var doc in snapshot.data!.docs) {
                  rows.add({
                    'name': TextEditingController(text: doc['name']),
                    'price': TextEditingController(text: doc['price']),
                    'id': doc.id,
                  });
                }
              }

              return AlertDialog(
                title: const Text(
                  'إدارة مناطق التوصيل',
                  textAlign: TextAlign.center,
                ),
                content: SizedBox(
                  width: double.maxFinite,
                  height: 400,
                  child: isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : ListView.separated(
                          itemCount: rows.length,
                          separatorBuilder: (ctx, i) => const Divider(),
                          itemBuilder: (context, index) => Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: rows[index]['name'],
                                  decoration: const InputDecoration(
                                    labelText: 'اسم المنطقة',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextField(
                                  controller: rows[index]['price'],
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'السعر',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_forever,
                                  color: Colors.red,
                                ),
                                onPressed: () async {
                                  bool? confirm = await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: const Text('تأكيد الحذف'),
                                      content: const Text(
                                        'هل أنت متأكد من حذف هذه المنطقة؟',
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, false),
                                          child: const Text('إلغاء'),
                                        ),
                                        ElevatedButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, true),
                                          child: const Text('حذف'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirm == true) {
                                    if (confirm == true) {
                                      final row = rows[index];

                                      if (row['id'] != null) {
                                        await collectionRef
                                            .doc(row['id'])
                                            .delete();
                                      }

                                      setDialogState(() {
                                        rows.remove(row);
                                      });
                                    }
                                    setDialogState(() => rows.removeAt(index));
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('إلغاء'),
                  ),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.add),
                    label: const Text('إضافة منطقة'),
                    onPressed: () => setDialogState(
                      () => rows.add({
                        'name': TextEditingController(),
                        'price': TextEditingController(),
                      }),
                    ),
                  ),
                  SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: isLoading
                        ? null
                        : () async {
                            // التحقق من البيانات
                            for (var row in rows) {
                              if (row['name'].text.isEmpty ||
                                  row['price'].text.isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('يجب ملء جميع الحقول!'),
                                    backgroundColor: Colors.red,
                                  ),
                                );
                                return;
                              }
                            }

                            // منع تكرار الأسماء
                            // استبدل السطر الموجود عندك بهذا السطر:
                            Set<String> names = rows
                                .map((r) => r['name'].text.trim() as String)
                                .toSet();
                            if (names.length != rows.length) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('لا يمكن تكرار أسماء المناطق!'),
                                  backgroundColor: Colors.red,
                                ),
                              );
                              return;
                            }

                            setDialogState(() => isLoading = true);
                            WriteBatch batch = FirebaseFirestore.instance
                                .batch();
                            for (var row in rows) {
                              var docRef = row.containsKey('id')
                                  ? collectionRef.doc(row['id'])
                                  : collectionRef.doc();
                              batch.set(docRef, {
                                'name': row['name'].text.trim(),
                                'price': row['price'].text.trim(),
                              });
                            }
                            await batch.commit();
                            if (mounted) {
                              Navigator.pop(context);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('تم الحفظ بنجاح!'),
                                  backgroundColor: Colors.green,
                                ),
                              );
                            }
                          },
                    child: const Text('حفظ الكل'),
                  ),
                ],
              );
            },
          );
        },
      ),
    ).then((_) {
      // تنظيف الـ Controllers عند إغلاق النافذة
      for (var row in rows) {
        row['name'].dispose();
        row['price'].dispose();
      }
    });
  }

  void _showCompanySelectionDialog() async {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("اختر الشركة التابعة"),
        content: StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('pnges_stores')
              .doc(widget.storePhone)
              .collection('companies')
              .snapshots(),
          builder: (context, snapshot) {
            if (!snapshot.hasData) return const CircularProgressIndicator();
            return SizedBox(
              width: double.maxFinite,
              child: ListView(
                shrinkWrap: true, // ضرورية لمنع أخطاء الحجم داخل الـ Dialog
                children: snapshot.data!.docs.map((doc) {
                  final data = doc.data() as Map<String, dynamic>?;
                  if (data == null) return Container();

                  return ListTile(
                    title: Text(data['name'] ?? 'بدون اسم'),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                    onTap: () async {
                      String newManagerId = doc['manager_id'];
                      String newName = doc['name'];

                      // 1. تحديث البيانات في الـ SharedPreferences
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.setString('managerId', newManagerId);
                      await prefs.setString(
                        'managerName',
                        newName,
                      ); // حفظ الاسم أيضاً

                      // 2. تحديث الحالة في الواجهة الحالية
                      setState(() {
                        currentManagerName = newName;
                        activeManagerId =
                            newManagerId; // 💡 التحديث هنا هو الأهم
                      });

                      // 3. إغلاق الـ Dialog فقط
                      if (!mounted) return;
                      Navigator.pop(context);

                      // 4. إظهار رسالة تأكيد (بدون إعادة تشغيل التطبيق)
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text("تم التبديل إلى شركة: $newName"),
                        ),
                      );

                      // اختياري: يمكنك استدعاء دالة لجلب الأوردرات الجديدة هنا مباشرة
                      // _fetchOrders();
                    },
                  );
                }).toList(),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _loadSavedCompany() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      activeManagerId = prefs.getString('managerId') ?? widget.managerId;
      currentManagerName = prefs.getString('managerName') ?? "اختر الشركة";
    });
  }

  // 2. دالة عرض المناطق
  void _showShippingRatesDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('اختر منطقة'),
            // 💡 الزرار الصغير اللي بيفتح صفحة الإدارة
            IconButton(
              icon: const Icon(Icons.edit_note, color: Colors.teal),
              onPressed: () {
                Navigator.pop(context); // قفل ديالوج الاختيار
                _showShippingRatesDialogs(
                  widget.storePhone,
                ); // فتح ديالوج الإدارة (اللي بعتهولي)
              },
            ),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('pnges_stores')
                .doc(widget.storePhone) // معرف المحل
                .collection('shipping_rates')
                .snapshots(),
            builder: (context, snapshot) {
              if (!snapshot.hasData) return const CircularProgressIndicator();

              return GridView.builder(
                shrinkWrap: true,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  childAspectRatio: 3,
                ),
                itemCount: snapshot.data!.docs.length,
                itemBuilder: (context, index) {
                  var data = snapshot.data!.docs[index];
                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        // تحديث كل الحقول لضمان ظهور البيانات
                        _toController.text = data['name'];
                        _deliveryPriceController.text = data['price'];
                      });
                      _saveToHistory(data['name'], data['price']);
                      Navigator.pop(context);
                      FocusManager.instance.primaryFocus?.unfocus();
                    },
                    child: Card(
                      color: Colors.deepPurple.shade50,
                      child: Center(child: Text(data['name'])),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  void _showRatingDialog(
    DocumentSnapshot orderDoc,
    String agentId,
    String customerAddress,
  ) {
    Timestamp start = orderDoc['acceptedAt'];
    Timestamp end = orderDoc['deliveredAt'];
    Duration diff = end.toDate().difference(start.toDate());
    String timeSpent = "${diff.inMinutes} دقيقة";

    double rating = 0;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            // 💡 إضافة SingleChildScrollView لحل مشكلة الـ Overflow نهائياً
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min, // النافذة تأخذ حجم المحتوى فقط
                children: [
                  const Text(
                    'تقييم المندوب',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'أوردر منطقة: $customerAddress',
                    textAlign: TextAlign.center,
                  ),
                  Text('استغرق وقت: $timeSpent'),
                  const Divider(),
                  const Text('إلى أي مدى أنت راضٍ عن الطيار؟'),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(5, (index) {
                      return IconButton(
                        icon: Icon(
                          index < rating ? Icons.star : Icons.star_border,
                          color: Colors.amber,
                          size: 40,
                        ),
                        onPressed: () {
                          // تحديث حالة النجوم فوراً داخل الـ Dialog
                          setDialogState(() {
                            rating = index + 1.0;
                          });
                        },
                      );
                    }),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () async {
                  if (rating > 0) {
                    await FirebaseFirestore.instance
                        .collection('agents')
                        .doc(agentId)
                        .update({
                          'rating': FieldValue.increment(rating),
                          'ratingCount': FieldValue.increment(1),
                        });

                    await FirebaseFirestore.instance
                        .collection('client_orders')
                        .doc(orderDoc.id)
                        .update({'isRated': true});

                    if (!mounted) return;
                    Navigator.pop(context);
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('من فضلك اختر تقييماً أولاً!'),
                      ),
                    );
                  }
                },
                child: const Text('إرسال التقييم'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _calculateRating(Map<String, dynamic> agentData) {
    // الحصول على المجموع وعدد التقييمات من قاعدة البيانات
    double rating = (agentData['rating'] as num? ?? 0).toDouble();
    int count = (agentData['ratingCount'] as num? ?? 0).toInt();

    if (count == 0) return 'جديد'; // لو مفيش تقييمات

    double average = rating / count;
    return average.toStringAsFixed(1); // إظهار رقم واحد بعد العلامة (مثلاً 4.5)
  }

  Future<void> _getCurrentLocation() async {
    try {
      LocationPermission permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always) {
        // استخدام LocationSettings بدلاً من desiredAccuracy المباشر
        Position position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high, // يمكنك تعديل الدقة هنا
            distanceFilter: 10, // تحديث الموقع عند التحرك 10 أمتار
          ),
        );

        setState(() {
          _currentLat = position.latitude;
          _currentLng = position.longitude;
          _isGettingLocation = false;
        });
      }
    } catch (e) {
      setState(() => _isGettingLocation = false);
    }
  }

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

    double? parsedPrice = double.tryParse(_deliveryPriceController.text);
    if (parsedPrice == null || parsedPrice < 25) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'خطأ: سعر التوصيل يجب أن يكون رقماً صحيحاً ولا يقل عن 25 جنيه!',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    // 2. تفعيل حالة التحميل
    setState(() {
      _isLoading = true;
    });

    try {
      // 3. إعداد بيانات الأوردر (مطابقة تماماً لهيكلية قاعدة البيانات)
      Map<String, dynamic> orderData = {
        'manager_id':
            activeManagerId, // 💡 استخدم المتغير الجديد        'orderType': 'اوردر توصيل',
        'customerAddress': _toController.text.trim(),
        'storeAddress': _fromController.text.trim(),
        'customerLocation': {
          'latitude': _currentLat ?? 0.0,
          'longitude': _currentLng ?? 0.0,
        },
        'orderDescription': _detailsController.text.trim(),
        'deliveryPrice': parsedPrice,
        'manager_store_id': widget.storePhone,
        'status': assignedAgentId != null ? 'accepted' : 'pending',
        'timestamp': FieldValue.serverTimestamp(),
        'agentId': assignedAgentId,
        'isManagerAssigned': assignedAgentId != null ? true : false,
        'deliveredAt': null, // حقل أساسي لعمليات الفلترة لاحقاً
        'acceptedAt': assignedAgentId != null
            ? FieldValue.serverTimestamp()
            : null,
      };

      // 4. إضافة الأوردر لقاعدة البيانات
      DocumentReference docRef = await FirebaseFirestore.instance
          .collection('client_orders')
          .add(orderData);
      finalOrderId = docRef.id;
      // 5. تحديث حالة المندوب إذا كان هناك إسناد مباشر
      if (assignedAgentId != null) {
        await FirebaseFirestore.instance
            .collection('agents')
            .doc(assignedAgentId)
            .update({
              'status': 'delivering',
              'hasActiveOrder': true,

              'activeOrderId': docRef.id,
              'active_orders_count': FieldValue.increment(
                1,
              ), // زيادة عداد الأوردرات
            });
        _orderSubscription = FirebaseFirestore.instance
            .collection('client_orders')
            .doc(finalOrderId)
            .snapshots()
            .listen((snapshot) {
              if (snapshot.exists && snapshot.data() != null) {
                var data = snapshot.data() as Map<String, dynamic>;
                if (data['status'] == 'completed' && data['isRated'] != true) {
                  _orderSubscription?.cancel();
                  _showRatingDialog(
                    snapshot,
                    data['agentId'],
                    data['customerAddress'],
                  );
                }
              }
            });
      }

      // 6. نجاح الإرسال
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
        _saveToHistory(
          _toController.text.trim(),
          _deliveryPriceController.text.trim(),
        );
        _detailsController.clear();
        _toController.clear();
        _deliveryPriceController.clear();
        _shippingPriceCtrl.clear();
        _addressCtrl.clear();
      }
    } catch (e) {
      // طباعة الخطأ للـ Debugging
      debugPrint("Error in _submitOrder: $e");

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('حدث خطأ أثناء الإرسال: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      // 7. التأكد من إغلاق علامة التحميل دائماً
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false, // نمنع الرجوع الافتراضي
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) return;

        final now = DateTime.now();
        final maxDuration = const Duration(seconds: 2);
        final isWarning =
            _lastPressedAt == null ||
            now.difference(_lastPressedAt!) > maxDuration;

        if (isWarning) {
          _lastPressedAt = now;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('اضغط مرة أخرى للخروج من التطبيق')),
          );
        } else {
          // هنا نقوم بالخروج الفعلي
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.teal.shade500,
          iconTheme: const IconThemeData(color: Colors.white),
          title: Text(
            'مرحباً ${widget.storeName}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          actions: [
            // زر الشركة يظهر الأيقونة والاسم
            TextButton.icon(
              onPressed: null, //_showCompanySelectionDialog,
              icon: const Icon(Icons.business_rounded, color: Colors.white),
              label: Text(
                currentManagerName,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            // زر التتبع
            IconButton(
              icon: const Icon(Icons.map_outlined, color: Colors.white),
              onPressed: _isGettingLocation
                  ? null
                  : () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => StoresMapScreen(
                            managerId: activeManagerId,
                            storeLat: _currentLat ?? 30.0444,
                            storeLng: _currentLng ?? 31.2357,
                          ),
                        ),
                      );
                    },
            ),
          ],
        ),
        drawer: Drawer(
          width:
              MediaQuery.of(context).size.width * 0.9, // تم توسيع العرض لـ 0.9
          child: Column(
            children: [
              DrawerHeader(
                decoration: BoxDecoration(color: Colors.teal.shade500),
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.store,
                          size: 45,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        widget.storeName,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black26,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          widget.storePhone,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 14,
                            letterSpacing: 1.1,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // 💡 قسم الأوردرات المعلقة المدمج في الدرج
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8.0),
                child: Text(
                  "الأوردرات المعلقة",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: Colors.teal,
                  ),
                ),
              ),
              Expanded(
                child: StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection('client_orders')
                      .where('manager_store_id', isEqualTo: widget.storePhone)
                      .where('status', isEqualTo: 'pending')
                      .orderBy('timestamp', descending: true)
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.data!.docs.isEmpty) {
                      return const Center(
                        child: Text("لا توجد أوردرات حالياً"),
                      );
                    }
                    return ListView.builder(
                      itemCount: snapshot.data!.docs.length,
                      itemBuilder: (context, index) {
                        return PendingOrderCard(
                          orderDoc: snapshot.data!.docs[index],
                          onAssign:
                              _showAssignAgentDialog, // تأكد من وجود هذه الدالة في الكلاس
                        );
                      },
                    );
                  },
                ),
              ),

              const Divider(),
              ListTile(
                leading: const Icon(Icons.history, color: Colors.teal),
                title: const Text('سجل الطلبات'),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          StoresHomeOrder(storeId: widget.storePhone),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.support_agent, color: Colors.indigo),
                title: const Text('الدعم والمساعدة'),
                onTap: () async {
                  String phone = "+201556798005";
                  String message =
                      "أنا محل ${widget.storeName}، أحتاج للمساعدة في التطبيق.";
                  var whatsappUrl =
                      "whatsapp://send?phone=$phone&text=${Uri.encodeComponent(message)}";
                  if (await canLaunchUrl(Uri.parse(whatsappUrl))) {
                    await launchUrl(Uri.parse(whatsappUrl));
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.privacy_tip, color: Colors.blueGrey),
                title: const Text('سياسة الخصوصية'),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const PrivacyPolicyPage(),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.logout, color: Colors.red),
                title: const Text(
                  'تسجيل خروج',
                  style: TextStyle(color: Colors.red),
                ),
                onTap: () async {
                  bool? confirmLogout = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('تسجيل الخروج'),
                      content: const Text('هل أنت متأكد من تسجيل الخروج؟'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('إلغاء'),
                        ),
                        ElevatedButton(
                          onPressed: () => Navigator.pop(context, true),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red,
                          ),
                          child: const Text(
                            'نعم',
                            style: TextStyle(color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  );
                  if (confirmLogout == true) {
                    final SharedPreferences prefs =
                        await SharedPreferences.getInstance();
                    await prefs.clear();
                    if (!mounted) return;
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const MandoobLoginPage(),
                      ),
                    );
                  }
                },
              ),
              const SizedBox(height: 50),
            ],
          ),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 20.0),
          child: Column(
            children: [
              // 1. ملاحظات الطلب - بحجم مريح
              TextField(
                controller: _detailsController,
                maxLines: 2, // زدت المساحة قليلاً لتكون أوضح
                decoration: InputDecoration(
                  labelText: 'ملاحظات عالطلب (اختياري)',
                  prefixIcon: const Icon(
                    Icons.description_outlined,
                    color: Colors.deepPurple,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                  filled: true,
                  fillColor: Colors.deepPurple.shade50,
                  contentPadding: const EdgeInsets.all(16),
                ),
              ),

              const SizedBox(height: 24), // مساحة مريحة
              // 2. المنطقة والسعر في صف واحد مع مساحة كافية
              // 2. المنطقة والسعر (المنطقة بالعرض كامل، والسعر تحتها)
              Column(
                children: [
                  // حقل السعر الآن في الأعلى بنفس التنسيق
                  Align(
                    alignment: Alignment.centerRight,
                    child: SizedBox(
                      width: MediaQuery.of(context).size.width * 0.3,
                      child: TextField(
                        controller: _deliveryPriceController,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.green,
                          fontWeight: FontWeight.bold,
                        ),
                        decoration: InputDecoration(
                          labelText: 'السعر',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                          filled: true,
                          fillColor: Colors.green.shade50,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 16), // مسافة بين الحقلين
                  // حقل المنطقة الآن في الأسفل بنفس التنسيق
                  Autocomplete<String>(
                    optionsBuilder: (TextEditingValue textEditingValue) {
                      if (textEditingValue.text.isEmpty) {
                        return const Iterable<String>.empty();
                      }
                      return _addressHistory.keys.where((String option) {
                        return option.contains(textEditingValue.text);
                      });
                    },
                    onSelected: (String selection) {
                      _toController.text = selection;
                      _deliveryPriceController.text =
                          _addressHistory[selection] ?? "";
                    },
                    fieldViewBuilder:
                        (context, controller, focusNode, onFieldSubmitted) {
                          // ربط الـ controller اللي الـ Autocomplete بيوفره بالـ _toController
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (controller.text != _toController.text) {
                              controller.text = _toController.text;
                            }
                          });

                          return TextField(
                            controller:
                                controller, // استخدم الـ controller بتاع الـ Autocomplete
                            focusNode: focusNode,
                            autocorrect: false, // منع التصحيح التلقائي
                            enableSuggestions: false, // منع اقتراحات الكيبورد
                            decoration: InputDecoration(
                              labelText: 'منطقة التوصيل',
                              prefixIcon: const Icon(
                                Icons.location_on,
                                color: Colors.teal,
                              ),
                              suffixIcon: IconButton(
                                icon: const Icon(
                                  Icons.apps,
                                  color: Colors.teal,
                                ),
                                onPressed: _showShippingRatesDialog,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(15),
                              ),
                              filled: true,
                              fillColor: Colors.grey.shade100,
                            ),
                            onChanged: (value) {
                              _toController.text =
                                  value; // تحديث الـ controller الأساسي
                            },
                          );
                        },
                  ),
                ],
              ),

              const SizedBox(height: 32), // مساحة أكبر قبل الأزرار
              // 3. الأزرار - بتوزيع طولي مريح أو عرضي حسب رغبتك
              // قمت بزيادة الارتفاع لـ 55 لسهولة الضغط
              SizedBox(
                height: 55,
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _isLoading ? null : _submitOrder,
                  icon: const Icon(Icons.send, color: Colors.white),
                  label: Text(
                    _isLoading ? 'جاري الإرسال...' : 'إرسال لكل المناديب',
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.teal.shade700,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 16), // مسافة بين الزرين

              SizedBox(
                height: 55,
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    if (_toController.text.trim().isEmpty ||
                        _deliveryPriceController.text.trim().isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('من فضلك اكتب اسم المنطقة والسعر!'),
                          backgroundColor: Colors.red,
                        ),
                      );
                      return;
                    }
                    _showAssignAgentDialog(null, 'client_orders', 'طلب جديد');
                  },
                  icon: const Icon(Icons.person_pin, color: Colors.white),
                  label: const Text('إسناد مباشر لمندوب'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.indigo.shade600,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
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
                        stream:
                            (activeManagerId.isEmpty ||
                                activeManagerId == 'all')
                            ? FirebaseFirestore.instance
                                  .collection('agents')
                                  .where('isOnline', isEqualTo: true)
                                  .snapshots()
                            : FirebaseFirestore.instance
                                  .collection('agents')
                                  .where(
                                    'manager_id',
                                    isEqualTo: activeManagerId,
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
                            double dist = _calculateDistanceInKm(
                              (agentData['latitude'] as num?)?.toDouble() ?? 0,
                              (agentData['longitude'] as num?)?.toDouble() ?? 0,
                            );

                            // 2. شرط الفلترة: المندوب الذي يبعد أكثر من 15 كم يتم استبعاده
                            bool isWithinRange = dist <= 15.0;
                            final agentName = (agentData['agentName'] ?? '')
                                .toLowerCase();
                            final agentPhone = (agentData['agentPhone'] ?? '')
                                .toLowerCase();
                            final agentId = doc.id.toLowerCase();

                            return isWithinRange &&
                                (agentName.contains(_currentAgentSearchQuery) ||
                                    agentPhone.contains(
                                      _currentAgentSearchQuery,
                                    ) ||
                                    agentId.contains(_currentAgentSearchQuery));
                          }).toList();
                          filteredAgents.sort((a, b) {
                            final dataA = a.data() as Map<String, dynamic>;
                            final dataB = b.data() as Map<String, dynamic>;

                            double distA = _calculateDistanceInKm(
                              (dataA['latitude'] as num?)?.toDouble() ?? 0,
                              (dataA['longitude'] as num?)?.toDouble() ?? 0,
                            );
                            double distB = _calculateDistanceInKm(
                              (dataB['latitude'] as num?)?.toDouble() ?? 0,
                              (dataB['longitude'] as num?)?.toDouble() ?? 0,
                            );

                            return distA.compareTo(distB);
                          });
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

                              // 💡 ضع الكود هنا (حساب المسافة لكل مندوب)
                              double dist = _calculateDistanceInKm(
                                (agentData['latitude'] as num?)?.toDouble() ??
                                    0,
                                (agentData['longitude'] as num?)?.toDouble() ??
                                    0,
                              );
                              String agentName =
                                  agentData['agentName'] ?? 'غير معروف';
                              // 1. تأكد من جلب بيانات المندوب من الـ Map أولاً
                              String agentPhone =
                                  agentData['agentPhone'] ??
                                  'غير متاح'; // 💡 تأكد من تعريف المتغير هنا أولاً

                              // 2. الآن استخدمه في الـ Row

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
                                  enabled:
                                      !isProcessing, // 💡 تعطيل الضغط أثناء التحميل
                                  title: Text(
                                    agentName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  trailing: isProcessing
                                      ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.arrow_forward_ios,
                                          size: 16,
                                        ),
                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      // 💡 هنا وضعنا رقم الهاتف وأيقونة الاتصال معاً في Row
                                      Row(
                                        children: [
                                          Text('رقم الهاتف: $agentPhone'),
                                          const SizedBox(width: 8),
                                          InkWell(
                                            onTap: () async {
                                              final Uri telUri = Uri(
                                                scheme: 'tel',
                                                path: agentPhone,
                                              );
                                              if (await canLaunchUrl(telUri)) {
                                                await launchUrl(telUri);
                                              }
                                            },
                                            child: const Icon(
                                              Icons.phone,
                                              color: Colors.green,
                                              size: 20,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),

                                      // --- 🌟 هذا هو المكان الذي يجب أن تضع فيه كود التقييم 🌟 ---
                                      Row(
                                        children: [
                                          const Icon(
                                            Icons.star,
                                            color: Colors.amber,
                                            size: 16,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            _calculateRating(
                                              agentData,
                                            ), // ⬅️ الدالة التي ستقوم بحساب التقييم
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),

                                      // ---------------------------------------------------------
                                      const SizedBox(height: 4),
                                      Text(
                                        dist < 1
                                            ? 'على بعد ${(dist * 1000).round()} متر'
                                            : 'على بعد ${dist.toStringAsFixed(1)} كم',
                                        style: TextStyle(
                                          color: dist < 2
                                              ? Colors.green.shade700
                                              : Colors.blueGrey,
                                          fontWeight: FontWeight.bold,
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
      if (orderId == null) {
        // إنشاء أوردر جديد
        DocumentReference newDoc = await FirebaseFirestore.instance
            .collection('client_orders')
            .add({
              'manager_id': activeManagerId, // 💡 استخدم المتغير الجديد
              'orderType': 'اوردر توصيل',
              'customerAddress': _toController.text.trim(),
              'storeAddress': _fromController.text.trim(),
              'customerLocation': {
                'latitude': _currentLat ?? 0.0,
                'longitude': _currentLng ?? 0.0,
              },
              'orderDescription': _detailsController.text.trim(),
              'deliveryPrice':
                  double.tryParse(_deliveryPriceController.text) ?? 0,
              'manager_store_id': widget.storePhone, 'status': 'accepted',
              'agentId': agentId,
              'agentName': agentName,
              'agentPhone': agentPhone,
              'assignedAgentPhone': agentPhone,
              'isManagerAssigned': true,
              'agentLocationAtAccept_latitude': _currentLat,
              'agentLocationAtAccept_longitude': _currentLng,
              'timestamp': FieldValue.serverTimestamp(),
              'acceptedAt': FieldValue.serverTimestamp(),
              'deliveredAt': null, // <--- أضفتها هنا يا بطل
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
              'agentLocationAtAccept_latitude': _currentLat,
              'agentLocationAtAccept_longitude': _currentLng,
              'assignedAgentPhone': agentPhone,
              'isManagerAssigned': true,
              'acceptedAt': FieldValue.serverTimestamp(),
              'manager_id':
                  activeManagerId, // 💡 استخدم المتغير الجديد              'manager_store_id': widget.storePhone,
              'deliveredAt': null, // <--- وأضفتها هنا كمان عشان التحديث
            });
        finalOrderId = orderId;
      }
      _orderSubscription = FirebaseFirestore.instance
          .collection('client_orders')
          .doc(finalOrderId)
          .snapshots()
          .listen((snapshot) {
            if (snapshot.exists && snapshot.data() != null) {
              var data = snapshot.data() as Map<String, dynamic>;
              if (data['status'] == 'completed' && data['isRated'] != true) {
                FirebaseFirestore.instance
                    .collection('client_orders')
                    .doc(finalOrderId)
                    .update({'isRated': true});
                _orderSubscription?.cancel();
                _showRatingDialog(snapshot, agentId, data['customerAddress']);
              }
            }
          });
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم إسناد الطلب للمندوب $agentName بنجاح!')),
        );
        String addressToSave = _toController.text.trim();
        String priceToSave = _deliveryPriceController.text.trim();

        // 2. استدعِ دالة الحفظ
        await _saveToHistory(addressToSave, priceToSave);
        _saveToHistory(
          _toController.text.trim(),
          _deliveryPriceController.text.trim(),
        );
        _detailsController.clear();
        _toController.clear();
        _deliveryPriceController.clear();
        _shippingPriceCtrl.clear();
        _addressCtrl.clear();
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

class PendingOrderCard extends StatelessWidget {
  final DocumentSnapshot orderDoc;
  final Function(String, String, String) onAssign;

  const PendingOrderCard({
    super.key,
    required this.orderDoc,
    required this.onAssign,
  });

  @override
  Widget build(BuildContext context) {
    Map<String, dynamic> data = orderDoc.data() as Map<String, dynamic>;
    Timestamp? timestamp = data['timestamp'] as Timestamp?;
    DateTime orderTime = timestamp?.toDate() ?? DateTime.now();

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      child: InkWell(
        onTap: () => onAssign(orderDoc.id, 'client_orders', 'إسناد الطلب'),
        borderRadius: BorderRadius.circular(15),
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      data['customerAddress'] ?? 'عنوان غير محدد',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade100,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      "${data['deliveryPrice'] ?? 0} ج.م",
                      style: const TextStyle(
                        color: Colors.orange,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    "وقت الانتظار:",
                    style: TextStyle(color: Colors.grey),
                  ),
                  StreamBuilder(
                    stream: Stream.periodic(const Duration(seconds: 1)),
                    builder: (context, snapshot) {
                      final duration = DateTime.now().difference(orderTime);
                      return Text(
                        "${duration.inMinutes} دقيقة و ${duration.inSeconds % 60} ثانية",
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.teal,
                        ),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text("إلغاء الأوردر"),
                        content: const Text(
                          "هل أنت متأكد من إلغاء هذا الأوردر؟",
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context, false),
                            child: const Text("رجوع"),
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.red,
                            ),
                            onPressed: () => Navigator.pop(context, true),
                            child: const Text("إلغاء"),
                          ),
                        ],
                      ),
                    );

                    if (confirm == true) {
                      await FirebaseFirestore.instance
                          .collection('client_orders')
                          .doc(orderDoc.id)
                          .update({
                            'status': 'canceled',
                            'cancelledAt': FieldValue.serverTimestamp(),
                          });
                    }
                  },
                  icon: const Icon(Icons.cancel_outlined),
                  label: const Text("إلغاء الأوردر"),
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
  }
}
