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

  // 💡 متغير لحفظ رابط لوجو المحل
  String? _storeLogoUrl;
  bool _isLoadingLogo = true;
  String? _marketerId;

  // مفتاح للتحكم في فتح وغلق الـ Drawer برمجياً عند الضغط على زر الرجوع
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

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
    _fetchStoreLogo(); // 💡 جلب لوجو المحل عند فتح الصفحة
    String storeInfo =
        "${widget.storeName}\n${widget.initialStoreAddress ?? ''}\n${widget.storePhone}";
    _fromController.text = storeInfo;
    _getCurrentLocation();
    _checkPendingRatings();
  }

  // 💡 دالة لجلب رابط اللوجو من فايرستور بناءً على رقم هاتف المحل أو معرّفه
  Future<void> _fetchStoreLogo() async {
    try {
      DocumentSnapshot storeDoc = await FirebaseFirestore.instance
          .collection('pnges_stores')
          .doc(widget.storePhone)
          .get();

      if (storeDoc.exists && storeDoc.data() != null) {
        var data = storeDoc.data() as Map<String, dynamic>;
        if (data.containsKey('logo') && mounted) {
          setState(() {
            _storeLogoUrl = data['logo'];
            _marketerId = data['marketerId'] ?? '';
            _isLoadingLogo = false;
          });
          return;
        }
      }
    } catch (e) {
      debugPrint("Error fetching store logo: $e");
    }

    if (mounted) {
      setState(() {
        _isLoadingLogo = false;
      });
    }
  }

  @override
  void dispose() {
    _orderSubscription?.cancel();
    _fromController.dispose();
    _toController.dispose();
    _detailsController.dispose();
    _deliveryPriceController.dispose();
    _searchAgentController.dispose();
    _shippingPriceCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    List<String>? historyList = prefs.getStringList('address_history');
    if (historyList != null) {
      setState(() {
        for (var item in historyList) {
          var parts = item.split('|');
          if (parts.length == 2) {
            _addressHistory[parts[0]] = parts[1];
          }
        }
      });
    }
  }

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

  Future<void> _checkPendingRatings() async {
    var querySnapshot = await FirebaseFirestore.instance
        .collection('client_orders')
        .where('manager_store_id', isEqualTo: widget.storePhone)
        .where('status', isEqualTo: 'completed')
        .where('isRated', isNotEqualTo: true)
        .get();

    if (querySnapshot.docs.isNotEmpty) {
      var doc = querySnapshot.docs.first;
      if (mounted) {
        _showRatingDialog(doc.id, doc['agentId'], doc['customerAddress']);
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
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: const Color(
                                              0xFFff7700,
                                            ),
                                            foregroundColor: Colors.white,
                                          ),
                                          onPressed: () =>
                                              Navigator.pop(ctx, true),
                                          child: const Text('حذف'),
                                        ),
                                      ],
                                    ),
                                  );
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
                                },
                              ),
                            ],
                          ),
                        ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text(
                      'إلغاء',
                      style: TextStyle(color: Color(0xFF1b263b)),
                    ),
                  ),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.add, color: Colors.white),
                    label: const Text(
                      'إضافة منطقة',
                      style: TextStyle(color: Colors.white),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFff7700),
                    ),
                    onPressed: () => setDialogState(
                      () => rows.add({
                        'name': TextEditingController(),
                        'price': TextEditingController(),
                      }),
                    ),
                  ),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.map_rounded, color: Colors.white),
                    label: const Text(
                      'اختيار زون',
                      style: TextStyle(color: Colors.white),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1b263b),
                    ),
                    onPressed: isLoading
                        ? null
                        : () async {
                            try {
                              // فلترة الزونات بناءً على مدير الشركة الحالي
                              var zonesSnapshot = await FirebaseFirestore
                                  .instance
                                  .collection('zones')
                                  .where(
                                    'manager_id',
                                    isEqualTo: activeManagerId,
                                  ) // إضافة الفلتر هنا
                                  .get();

                              if (zonesSnapshot.docs.isEmpty) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'لا توجد زونات مضافة لشركتك بعد!',
                                      ),
                                      backgroundColor: Colors.orange,
                                    ),
                                  );
                                }
                                return;
                              }

                              if (!context.mounted) return;

                              showDialog(
                                context: context,
                                builder: (selectZoneContext) => AlertDialog(
                                  title: const Text(
                                    'اختر الزون المناسب للمحل',
                                    textAlign: TextAlign.center,
                                  ),
                                  content: SizedBox(
                                    width: double.maxFinite,
                                    child: ListView.builder(
                                      shrinkWrap: true,
                                      itemCount: zonesSnapshot.docs.length,
                                      itemBuilder: (ctx, idx) {
                                        var zoneDoc = zonesSnapshot.docs[idx];
                                        String zoneName =
                                            zoneDoc.data()['zone_name'] ??
                                            zoneDoc.id;

                                        return ListTile(
                                          leading: const Icon(
                                            Icons.location_city,
                                            color: Color(0xFFff7700),
                                          ),
                                          title: Text(
                                            zoneName,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          onTap: () async {
                                            Navigator.pop(selectZoneContext);
                                            setDialogState(
                                              () => isLoading = true,
                                            );

                                            var ratesCollection = await zoneDoc
                                                .reference
                                                .collection('shipping_rates')
                                                .get();

                                            setDialogState(() {
                                              for (var doc
                                                  in ratesCollection.docs) {
                                                var data = doc.data();
                                                String name =
                                                    data['name'] ?? '';
                                                String price =
                                                    (data['price'] ?? '')
                                                        .toString();

                                                bool exists = rows.any(
                                                  (r) =>
                                                      r['name'].text.trim() ==
                                                      name,
                                                );
                                                if (!exists &&
                                                    name.isNotEmpty) {
                                                  rows.add({
                                                    'name':
                                                        TextEditingController(
                                                          text: name,
                                                        ),
                                                    'price':
                                                        TextEditingController(
                                                          text: price,
                                                        ),
                                                  });
                                                }
                                              }
                                              isLoading = false;
                                            });

                                            if (context.mounted) {
                                              ScaffoldMessenger.of(
                                                context,
                                              ).showSnackBar(
                                                SnackBar(
                                                  content: Text(
                                                    'تم استيراد مناطق ($zoneName) بنجاح!',
                                                  ),
                                                  backgroundColor: Colors.green,
                                                ),
                                              );
                                            }
                                          },
                                        );
                                      },
                                    ),
                                  ),
                                ),
                              );
                            } catch (e) {
                              debugPrint("Error fetching zones: $e");
                            }
                          },
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFff7700),
                      foregroundColor: Colors.white,
                    ),
                    onPressed: isLoading
                        ? null
                        : () async {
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
                shrinkWrap: true,
                children: snapshot.data!.docs.map((doc) {
                  final data = doc.data() as Map<String, dynamic>?;
                  if (data == null) return Container();

                  return ListTile(
                    title: Text(data['name'] ?? 'بدون اسم'),
                    trailing: const Icon(
                      Icons.arrow_forward_ios,
                      size: 16,
                      color: Color(0xFFff7700),
                    ),
                    onTap: () async {
                      String newManagerId = doc['manager_id'];
                      String newName = doc['name'];

                      final prefs = await SharedPreferences.getInstance();
                      await prefs.setString('managerId', newManagerId);
                      await prefs.setString('managerName', newName);

                      setState(() {
                        currentManagerName = newName;
                        activeManagerId = newManagerId;
                      });

                      if (!mounted) return;
                      Navigator.pop(context);

                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text("تم التبديل إلى شركة: $newName"),
                        ),
                      );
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

  void _showShippingRatesDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('اختر منطقة'),
            IconButton(
              icon: const Icon(Icons.edit_note, color: Color(0xFFff7700)),
              onPressed: () {
                Navigator.pop(context);
                _showShippingRatesDialogs(widget.storePhone);
              },
            ),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('pnges_stores')
                .doc(widget.storePhone)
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
                        _toController.text = data['name'];
                        _deliveryPriceController.text = data['price'];
                      });
                      _saveToHistory(data['name'], data['price']);
                      Navigator.pop(context);
                      FocusManager.instance.primaryFocus?.unfocus();
                    },
                    child: Card(
                      color: const Color(0xFF1b263b).withValues(alpha: 0.08),
                      child: Center(
                        child: Text(
                          data['name'],
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1b263b),
                          ),
                        ),
                      ),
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
    String orderId,
    String agentId,
    String customerAddress,
  ) async {
    DocumentSnapshot orderDoc = await FirebaseFirestore.instance
        .collection('client_orders')
        .doc(orderId)
        .get();

    if (!orderDoc.exists) return;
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
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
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
                          color: const Color(0xFFff7700),
                          size: 40,
                        ),
                        onPressed: () {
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
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFff7700),
                  foregroundColor: Colors.white,
                ),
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
    double rating = (agentData['rating'] as num? ?? 0).toDouble();
    int count = (agentData['ratingCount'] as num? ?? 0).toInt();

    if (count == 0) return 'جديد';

    double average = rating / count;
    return average.toStringAsFixed(1);
  }

  Future<void> _getCurrentLocation() async {
    try {
      LocationPermission permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always) {
        Position position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 10,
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

    setState(() {
      _isLoading = true;
    });

    try {
      Map<String, dynamic> orderData = {
        'manager_id': activeManagerId,
        'orderType': 'اوردر توصيل',
        'marketerId': _marketerId ?? '',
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
        'deliveredAt': null,
        'acceptedAt': assignedAgentId != null
            ? FieldValue.serverTimestamp()
            : null,
      };

      DocumentReference docRef = await FirebaseFirestore.instance
          .collection('client_orders')
          .add(orderData);
      finalOrderId = docRef.id;

      if (assignedAgentId != null) {
        await FirebaseFirestore.instance
            .collection('agents')
            .doc(assignedAgentId)
            .update({
              'status': 'delivering',
              'hasActiveOrder': true,
              'activeOrderId': docRef.id,
              'active_orders_count': FieldValue.increment(1),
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
                    finalOrderId,
                    data['agentId'],
                    data['customerAddress'],
                  );
                }
              }
            });
      }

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
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) return;

        // التحقق مما إذا كان الدرج الجانبي مفتوحاً لغلقه أولاً عند الضغط على زر الرجوع
        if (_scaffoldKey.currentState != null &&
            _scaffoldKey.currentState!.isDrawerOpen) {
          Navigator.of(context).pop();
          return;
        }

        // منطق الخروج المعتاد (مرتين للخروج من التطبيق)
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
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        key: _scaffoldKey, // ربط الـ Scaffold المفتاح للتحكم بالدرج برمجياً
        appBar: AppBar(
          backgroundColor: const Color(
            0xFF1b263b,
          ), // لون كحلي متوافق مع اللوجو[cite: 7]
          iconTheme: const IconThemeData(color: Colors.white),
          title: Text(
            ' ${widget.storeName}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          actions: [
            TextButton.icon(
              onPressed: _showCompanySelectionDialog,
              icon: const Icon(
                Icons.business_rounded,
                color: Color(0xFFff7700),
              ),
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
            IconButton(
              icon: const Icon(Icons.map_outlined, color: Color(0xFFff7700)),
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
          width: MediaQuery.of(context).size.width * 0.9,
          child: SafeArea(
            child: Column(
              children: [
                DrawerHeader(
                  decoration: const BoxDecoration(
                    color: Color(0xFF1b263b),
                  ), // لون كحلي متوافق مع اللوجو[cite: 7]
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.1),
                                blurRadius: 6,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: CircleAvatar(
                            radius: 28,
                            backgroundColor: Colors.white,
                            child: ClipOval(
                              child:
                                  (_storeLogoUrl != null &&
                                      _storeLogoUrl!.isNotEmpty)
                                  ? Image.network(
                                      _storeLogoUrl!,
                                      width: 56,
                                      height: 56,
                                      fit: BoxFit.cover,
                                      errorBuilder:
                                          (context, error, stackTrace) =>
                                              Image.asset(
                                                'assets/images/app_icon.png',
                                                width: 56,
                                                height: 56,
                                                fit: BoxFit.cover,
                                              ),
                                    )
                                  : Image.asset(
                                      'assets/images/app_icon.png',
                                      width: 56,
                                      height: 56,
                                      fit: BoxFit.cover,
                                    ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          widget.storeName,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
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
                            color: Colors.white24,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            widget.storePhone,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                              letterSpacing: 1.1,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8.0),
                          child: Text(
                            "الأوردرات المعلقة",
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              color: Color(
                                0xFFff7700,
                              ), // لون برتقالي مأخوذ من اللوجو[cite: 7]
                            ),
                          ),
                        ),
                        StreamBuilder<QuerySnapshot>(
                          stream: FirebaseFirestore.instance
                              .collection('client_orders')
                              .where(
                                'manager_store_id',
                                isEqualTo: widget.storePhone,
                              )
                              .where('status', isEqualTo: 'pending')
                              .orderBy('timestamp', descending: true)
                              .snapshots(),
                          builder: (context, snapshot) {
                            if (!snapshot.hasData) {
                              return const Padding(
                                padding: EdgeInsets.all(20.0),
                                child: Center(
                                  child: CircularProgressIndicator(),
                                ),
                              );
                            }
                            if (snapshot.data!.docs.isEmpty) {
                              return const Padding(
                                padding: EdgeInsets.all(20.0),
                                child: Center(
                                  child: Text("لا توجد أوردرات حالياً"),
                                ),
                              );
                            }
                            return ListView.builder(
                              itemCount: snapshot.data!.docs.length,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemBuilder: (context, index) {
                                return PendingOrderCard(
                                  orderDoc: snapshot.data!.docs[index],
                                  onAssign: _showAssignAgentDialog,
                                );
                              },
                            );
                          },
                        ),
                        const Divider(),
                        ListTile(
                          leading: const Icon(
                            Icons.history,
                            color: Color(0xFF1b263b),
                          ),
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
                          leading: const Icon(
                            Icons.support_agent,
                            color: Color(0xFFff7700),
                          ),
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
                          leading: const Icon(
                            Icons.privacy_tip,
                            color: Colors.blueGrey,
                          ),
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
                                content: const Text(
                                  'هل أنت متأكد من تسجيل الخروج؟',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pop(context, false),
                                    child: const Text('إلغاء'),
                                  ),
                                  ElevatedButton(
                                    onPressed: () =>
                                        Navigator.pop(context, true),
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
                                  builder: (context) =>
                                      const MandoobLoginPage(),
                                ),
                              );
                            }
                          },
                        ),
                        const SizedBox(height: 50),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 20.0),
          child: Column(
            children: [
              Builder(
                builder: (context) {
                  final double screenWidth = MediaQuery.of(context).size.width;
                  final double logoSize = screenWidth * 0.40;

                  return Column(
                    children: [
                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              colors: [
                                Color(0xFF1b263b), // كحلي
                                Color(0xFFff7700), // برتقالي
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.1),
                                blurRadius: 10,
                                offset: const Offset(0, 5),
                              ),
                            ],
                          ),
                          child: CircleAvatar(
                            radius: logoSize / 2,
                            backgroundColor: Colors.white,
                            child: _isLoadingLogo
                                ? SizedBox(
                                    width: logoSize * 0.3,
                                    height: logoSize * 0.3,
                                    child: const CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : ClipOval(
                                    child:
                                        (_storeLogoUrl != null &&
                                            _storeLogoUrl!.isNotEmpty)
                                        ? Image.network(
                                            _storeLogoUrl!,
                                            width: logoSize,
                                            height: logoSize,
                                            fit: BoxFit.cover,
                                            errorBuilder:
                                                (
                                                  context,
                                                  error,
                                                  stackTrace,
                                                ) => Image.asset(
                                                  'assets/images/app_icon.png',
                                                  width: logoSize,
                                                  height: logoSize,
                                                  fit: BoxFit.cover,
                                                ),
                                          )
                                        : Image.asset(
                                            'assets/images/app_icon.png',
                                            width: logoSize,
                                            height: logoSize,
                                            fit: BoxFit.cover,
                                          ),
                                  ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        widget.storeName,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1b263b),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                  );
                },
              ),
              Column(
                children: [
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

                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Autocomplete<String>(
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
                              (
                                context,
                                controller,
                                focusNode,
                                onFieldSubmitted,
                              ) {
                                WidgetsBinding.instance.addPostFrameCallback((
                                  _,
                                ) {
                                  if (controller.text != _toController.text) {
                                    controller.text = _toController.text;
                                  }
                                });

                                return TextField(
                                  controller: controller,
                                  focusNode: focusNode,
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  decoration: InputDecoration(
                                    labelText: 'منطقة التوصيل',
                                    prefixIcon: const Icon(
                                      Icons.location_on,
                                      color: Color(0xFFff7700),
                                    ),
                                    suffixIcon: IconButton(
                                      icon: const Icon(
                                        Icons.apps,
                                        color: Color(0xFF1b263b),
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
                                    _toController.text = value;
                                  },
                                );
                              },
                        ),
                      ),

                      const SizedBox(width: 10),

                      InkWell(
                        onTap: _showNotesDialog,
                        borderRadius: BorderRadius.circular(15),
                        child: Container(
                          height: 56,
                          width: 56,
                          decoration: BoxDecoration(
                            color: _detailsController.text.trim().isNotEmpty
                                ? const Color(
                                    0xFFff7700,
                                  ).withValues(alpha: 0.15)
                                : const Color(
                                    0xFF1b263b,
                                  ).withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(15),
                            border: Border.all(
                              color: _detailsController.text.trim().isNotEmpty
                                  ? const Color(0xFFff7700)
                                  : const Color(
                                      0xFF1b263b,
                                    ).withValues(alpha: 0.3),
                              width: 1.5,
                            ),
                          ),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              const Icon(
                                Icons.note_alt_outlined,
                                color: Color(0xFF1b263b),
                                size: 26,
                              ),
                              if (_detailsController.text.trim().isNotEmpty)
                                Positioned(
                                  top: 10,
                                  right: 10,
                                  child: Container(
                                    width: 10,
                                    height: 10,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFFff7700),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
        bottomNavigationBar: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 10,
                offset: const Offset(0, -5),
              ),
            ],
          ),
          child: SafeArea(
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: SizedBox(
                    height: 55,
                    child: ElevatedButton.icon(
                      onPressed: _isLoading ? null : _submitOrder,
                      icon: const Icon(
                        Icons.send,
                        color: Colors.white,
                        size: 20,
                      ),
                      label: Text(
                        _isLoading ? 'جاري الإرسال...' : 'بنجز مندوب',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(
                          0xFFff7700,
                        ), // لون برتقالي مميز[cite: 7]
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                      ),
                    ),
                  ),
                ),

                const SizedBox(width: 10),
                Expanded(
                  flex: 1,
                  child: SizedBox(
                    height: 55,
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
                        _showAssignAgentDialog(
                          null,
                          'client_orders',
                          'طلب جديد',
                        );
                      },
                      icon: const Icon(
                        Icons.person_pin,
                        color: Colors.white,
                        size: 20,
                      ),
                      label: const Text(
                        'إسناد مباشر',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(
                          0xFF1b263b,
                        ), // لون كحلي متناسق مع اللوجو[cite: 7]
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showNotesDialog() {
    TextEditingController tempNotesController = TextEditingController(
      text: _detailsController.text,
    );

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: const [
            Icon(Icons.note_alt_outlined, color: Color(0xFFff7700)),
            SizedBox(width: 8),
            Text('ملاحظات الطلب'),
          ],
        ),
        content: TextField(
          controller: tempNotesController,
          maxLines: 4,
          autofocus: true,
          decoration: InputDecoration(
            hintText: 'اكتب الملاحظات هنا...',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            filled: true,
            fillColor: Colors.grey.shade100,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'إلغاء',
              style: TextStyle(color: Color(0xFF1b263b)),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFff7700),
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              setState(() {
                _detailsController.text = tempNotesController.text;
              });
              Navigator.pop(context);
            },
            child: const Text('حفظ الملاحظة'),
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

                              double dist = _calculateDistanceInKm(
                                (agentData['latitude'] as num?)?.toDouble() ??
                                    0,
                                (agentData['longitude'] as num?)?.toDouble() ??
                                    0,
                              );
                              String agentName =
                                  agentData['agentName'] ?? 'غير معروف';
                              String agentPhone =
                                  agentData['agentPhone'] ?? 'غير متاح';

                              bool isOnline = agentData['isOnline'] ?? false;
                              final int activeOrdersCount =
                                  (agentData['active_orders_count'] as num?)
                                      ?.toInt() ??
                                  0;

                              return Card(
                                margin: const EdgeInsets.symmetric(
                                  vertical: 4.0,
                                ),
                                elevation: 2,
                                child: ListTile(
                                  enabled: !isProcessing,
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
                                          color: Color(0xFFff7700),
                                        ),
                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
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
                                      Row(
                                        children: [
                                          const Icon(
                                            Icons.star,
                                            color: Color(0xFFff7700),
                                            size: 16,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            _calculateRating(agentData),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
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
                                      Text(
                                        'الحالة: ${isOnline ? 'متصل' : 'غير متصل'} ${isOnline ? (activeOrdersCount > 0 ? '(أوردرات نشطة: $activeOrdersCount)' : '(بدون أوردر)') : ''}',
                                        style: TextStyle(
                                          color: isOnline
                                              ? (activeOrdersCount > 0
                                                    ? Colors.orange
                                                    : Colors.green)
                                              : Colors.red,
                                        ),
                                      ),
                                    ],
                                  ),
                                  onTap: isProcessing
                                      ? null
                                      : () async {
                                          setState(() {
                                            isProcessing = true;
                                          });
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
                                                      style:
                                                          ElevatedButton.styleFrom(
                                                            backgroundColor:
                                                                const Color(
                                                                  0xFFff7700,
                                                                ),
                                                            foregroundColor:
                                                                Colors.white,
                                                          ),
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
                  child: const Text(
                    'إغلاق',
                    style: TextStyle(color: Color(0xFF1b263b)),
                  ),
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
        DocumentReference newDoc = await FirebaseFirestore.instance
            .collection('client_orders')
            .add({
              'manager_id': activeManagerId,
              'orderType': 'اوردر توصيل',
              'marketerId': _marketerId ?? '',
              'customerAddress': _toController.text.trim(),
              'storeAddress': _fromController.text.trim(),
              'customerLocation': {
                'latitude': _currentLat ?? 0.0,
                'longitude': _currentLng ?? 0.0,
              },
              'orderDescription': _detailsController.text.trim(),
              'deliveryPrice':
                  double.tryParse(_deliveryPriceController.text) ?? 0,
              'manager_store_id': widget.storePhone,
              'status': 'accepted',
              'agentId': agentId,
              'agentName': agentName,
              'agentPhone': agentPhone,
              'assignedAgentPhone': agentPhone,
              'isManagerAssigned': true,
              'agentLocationAtAccept_latitude': _currentLat,
              'agentLocationAtAccept_longitude': _currentLng,
              'timestamp': FieldValue.serverTimestamp(),
              'acceptedAt': FieldValue.serverTimestamp(),
              'deliveredAt': null,
            });
        finalOrderId = newDoc.id;
      } else {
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
              'manager_id': activeManagerId,
              'manager_store_id': widget.storePhone,
              'deliveredAt': null,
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
                    .doc(finalOrderId);
                _orderSubscription?.cancel();
                _showRatingDialog(
                  finalOrderId,
                  data['agentId'],
                  data['customerAddress'],
                );
              }
            }
          });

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

        await _saveToHistory(addressToSave, priceToSave);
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
                      color: const Color(0xFFff7700).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      "${data['deliveryPrice'] ?? 0} ج.م",
                      style: const TextStyle(
                        color: Color(0xFFff7700),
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
                          color: Color(0xFF1b263b),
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
                            child: const Text(
                              "إلغاء",
                              style: TextStyle(color: Colors.white),
                            ),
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
