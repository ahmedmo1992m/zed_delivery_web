// ignore_for_file: use_build_context_synchronously
import 'package:photo_view/photo_view.dart' as photo_view;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import '../services/cart_provider.dart';
import 'package:latlong2/latlong.dart' as latlong;
import 'package:zed/order_tracking_page.dart';
import 'package:flutter/services.dart';
import 'package:cloud_functions/cloud_functions.dart';

class BngezTheme {
  static const Color primaryNavy = Color(0xFF0F172A); // كحلي غامق
  static const Color accentOrange = Color(0xFFFF6600); // برتقالي حيوي
  static const Color backgroundLight = Color(0xFFF8FAFC); // خلفية فاتحة ونظيفة
}

// صفحة السلة الاحترافية مع حساب التوصيل الديناميكي ورسالة تأكيد
class CartPage extends StatefulWidget {
  final double storeLatitude;
  final double storeLongitude;
  final String storeName;
  final String storeAddress;
  final String storeRegion;
  final double profitPercentage;
  final String storePhone;

  const CartPage({
    super.key,
    required this.storeLatitude,
    required this.storeLongitude,
    required this.storeName,
    required this.storeAddress,
    required this.storeRegion,
    required this.profitPercentage,
    required this.storePhone,
  });

  @override
  State<CartPage> createState() => _CartPageState();
}

class _CartPageState extends State<CartPage> {
  int clientPoints = 0;
  bool usePoints = false;

  String paymentMethod = 'cash';
  String vodafoneCashNumber = '01500083403';
  double pointsRatio = 0.0;
  ValueNotifier<latlong.LatLng?> selectedLocation =
      ValueNotifier<latlong.LatLng?>(null);
  final _couponController = TextEditingController();
  double couponDiscount = 0.0;
  bool couponApplied = false;

  double? _deliveryFee;
  bool _isLoadingDeliveryFee = true;

  @override
  void initState() {
    super.initState();
    _loadClientPoints();
    _loadAppConfig();
    _initDeliveryFee();
  }

  Future<void> _initDeliveryFee() async {
    setState(() {
      _isLoadingDeliveryFee = true;
    });
    _deliveryFee = await _calculateDeliveryFee();
    if (mounted) {
      setState(() {
        _isLoadingDeliveryFee = false;
      });
    }
  }

  Future<void> _loadAppConfig() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('settings')
          .doc('app_config')
          .get();

      if (doc.exists && doc.data() != null) {
        final data = doc.data()!;
        final fetchedNumber =
            data['vodafoneCashNumber'] ??
            data['vodafone_cash_number'] ??
            '01500083403';

        final fetchedRatio =
            (data['points_ratio'] ?? data['pointsRatio'] ?? 0.0).toDouble();

        if (mounted) {
          setState(() {
            vodafoneCashNumber = fetchedNumber.toString();
            pointsRatio = fetchedRatio;
          });
        }
      }
    } catch (e) {
      debugPrint('Error loading app config: $e');
    }
  }

  Future<void> _loadClientPoints() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final doc = await FirebaseFirestore.instance
          .collection('clients')
          .doc(user.uid)
          .get();

      if (doc.exists && doc.data()!.containsKey('points')) {
        if (mounted) {
          setState(() {
            clientPoints = doc['points'];
          });
        }
      }
    } catch (e) {
      debugPrint('Error loading client points: $e');
    }
  }

  @override
  void dispose() {
    selectedLocation.dispose();
    _couponController.dispose();
    super.dispose();
  }

  // 🚲 دالة حساب رسوم التوصيل ديناميكياً بناءً على إعدادات Firestore
  Future<double> _calculateDeliveryFee() async {
    try {
      // 1. جلب إعدادات التوصيل من فايربيس (مجموعة settings -> مستند delivery_config)
      double baseFee = 20.0;
      double baseKm = 1.0;
      double extraKmRate = 5.0; // قيمة افتراضية احتياطية

      try {
        final configDoc = await FirebaseFirestore.instance
            .collection('settings')
            .doc('delivery_config')
            .get();

        if (configDoc.exists && configDoc.data() != null) {
          final data = configDoc.data()!;
          baseFee = (data['baseFee'] ?? 20.0).toDouble();
          baseKm = (data['baseKm'] ?? 1.0).toDouble();
          extraKmRate = (data['extraKmRate'] ?? 3.0).toDouble();
        }
      } catch (e) {
        debugPrint('Error loading delivery config, using defaults: $e');
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          return baseFee;
        }
      }
      if (permission == LocationPermission.deniedForever) {
        return baseFee;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      selectedLocation.value = latlong.LatLng(
        position.latitude,
        position.longitude,
      );

      double distanceInMeters = Geolocator.distanceBetween(
        widget.storeLatitude,
        widget.storeLongitude,
        position.latitude,
        position.longitude,
      );
      double distanceInKm = distanceInMeters / 1000;

      double fee = 0;
      double remainingDistance = distanceInKm;

      // حساب رسوم المسافة الأساسية
      if (remainingDistance > 0) {
        fee += baseFee;
        remainingDistance -= baseKm;
      }

      // حساب المسافات الإضافية بناءً على السعر المسترجع من قاعدة البيانات
      if (remainingDistance > 0) {
        fee += remainingDistance.ceil() * extraKmRate;
      }

      return fee;
    } catch (e) {
      debugPrint('Delivery fee calculation failed: $e');
      return 20.0;
    }
  }

  void _showZoomableImage(BuildContext context, String imageUrl) {
    if (imageUrl.isEmpty) return;

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => Scaffold(
          appBar: AppBar(
            backgroundColor: Colors.black,
            iconTheme: const IconThemeData(color: Colors.white),
            title: const Text(
              'تفاصيل الصورة',
              style: TextStyle(color: Colors.white),
            ),
          ),
          body: photo_view.PhotoView(
            imageProvider: NetworkImage(imageUrl),
            backgroundDecoration: const BoxDecoration(color: Colors.black),
            minScale: photo_view.PhotoViewComputedScale.contained * 0.8,
            maxScale: photo_view.PhotoViewComputedScale.covered * 2,
            initialScale: photo_view.PhotoViewComputedScale.contained,
            heroAttributes: photo_view.PhotoViewHeroAttributes(tag: imageUrl),
          ),
        ),
      ),
    );
  }

  Future<void> _sendOrder(BuildContext context, CartProvider cart) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return const AlertDialog(
          content: Row(
            children: [
              CircularProgressIndicator(color: BngezTheme.accentOrange),
              SizedBox(width: 20),
              Text("جاري إرسال الطلب..."),
            ],
          ),
        );
      },
    );

    final connectivityResult = await (Connectivity().checkConnectivity());
    if (connectivityResult.contains(ConnectivityResult.none)) {
      if (context.mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('لا يوجد اتصال بالإنترنت. يرجى التحقق من اتصالك.'),
          ),
        );
      }
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (context.mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('من فضلك سجل الدخول أولاً.')),
        );
      }
      return;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        if (context.mounted) {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('صلاحية الموقع مرفوضة.')),
          );
        }
        return;
      }
    }
    if (permission == LocationPermission.deniedForever) {
      if (context.mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('صلاحية الموقع مرفوضة بشكل دائم.')),
        );
      }
      return;
    }
    _deliveryFee ??= await _calculateDeliveryFee();
    if (!mounted) {
      return;
    }

    final Map<String, dynamic>? userData = await _showOrderDetailsDialog(
      context,
    );
    if (context.mounted) Navigator.pop(context);

    if (userData == null ||
        userData['name'] == null ||
        userData['phone'] == null ||
        userData['address'] == null ||
        userData['location'] == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('الرجاء إدخال جميع البيانات المطلوبة.')),
        );
      }
      return;
    }

    if (userData['saveData'] == true) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('customer_name', userData['name']);
      await prefs.setString('customer_phone', userData['phone']);
      await prefs.setString('customer_address', userData['address']);
      await prefs.setString('customer_notes', userData['notes']);
    }

    try {
      await FirebaseFirestore.instance.collection('clients').doc(user.uid).set({
        'name': userData['name'],
        'phone': userData['phone'],
        'address': userData['address'],
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('خطأ في حفظ بيانات العميل بالبروفايل: $e');
    }

    double pointsDiscount = 0;
    if (usePoints && clientPoints > 0) {
      pointsDiscount = clientPoints.toDouble();
      if (pointsDiscount > cart.totalAmount) {
        pointsDiscount = cart.totalAmount;
      }
    }

    final double finalTotal =
        cart.totalAmount -
        pointsDiscount -
        couponDiscount +
        (_deliveryFee ?? 20.0);

    final confirm =
        await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text(
              'تأكيد الطلب',
              style: TextStyle(
                color: BngezTheme.primaryNavy,
                fontWeight: FontWeight.bold,
              ),
            ),
            content: Text(
              'طريقة الدفع: ${paymentMethod == 'vodafone_cash' ? 'فودافون كاش ($vodafoneCashNumber)' : 'كاش عند الاستلام'}\n'
              'سعر التوصيل: ${(_deliveryFee ?? 20.0).toStringAsFixed(2)} جنيه\n'
              'خصم النقاط: ${pointsDiscount.toStringAsFixed(2)} جنيه\n'
              'خصم الكوبون: ${couponDiscount.toStringAsFixed(2)} جنيه\n'
              'الإجمالي النهائي: ${finalTotal.toStringAsFixed(2)} جنيه\n'
              'هل تريد تأكيد الطلب؟',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text(
                  'إلغاء',
                  style: TextStyle(color: Colors.grey),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: BngezTheme.accentOrange,
                ),
                onPressed: () => Navigator.pop(context, true),
                child: const Text(
                  'تأكيد',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
        ) ??
        false;

    if (!confirm) return;

    final orderItems = cart.items.values.map((item) {
      return {
        'id': item.id,
        'name': item.name,
        'priceOriginal': item.price,
        'quantity': item.quantity,
        'size': item.size,
        'addons': item.addons,
        'subtotal': item.price * item.quantity,
        'imageUrl': item.imageUrl,
      };
    }).toList();

    double lat = 0.0, lng = 0.0;
    final loc = userData['location'];
    if (loc is latlong.LatLng) {
      lat = loc.latitude;
      lng = loc.longitude;
    } else if (loc is Map) {
      lat = (loc['latitude'] ?? 0.0).toDouble();
      lng = (loc['longitude'] ?? 0.0).toDouble();
    }

    try {
      HttpsCallable callable = FirebaseFunctions.instance.httpsCallable(
        'createOrderSecure',
      );

      final results = await callable.call({
        'storeId': cart.currentStoreId,
        'items': orderItems,
        'customerLocation': {'latitude': lat, 'longitude': lng},
        'storeLocation': {
          'latitude': widget.storeLatitude,
          'longitude': widget.storeLongitude,
        },
        'usePoints': usePoints,
        'paymentMethod': paymentMethod,
        'vodafoneCashNumber': paymentMethod == 'vodafone_cash'
            ? vodafoneCashNumber
            : null,
        'couponCode': couponApplied ? _couponController.text.trim() : null,
        'profitPercentage': widget.profitPercentage,
        'storeName': widget.storeName,
        'storeAddress': widget.storeAddress,
        'storeRegion': widget.storeRegion,
        'storePhone': widget.storePhone,
        'userData': {
          'name': userData['name'],
          'phone': userData['phone'],
          'address': userData['address'],
          'notes': userData['notes'] ?? '',
        },
      });

      final data = results.data as Map<dynamic, dynamic>;
      final String orderId = data['orderId'];

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('active_order_id', orderId);
      await prefs.setString('active_store_id', cart.currentStoreId ?? '');

      if (context.mounted) {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => OrderTrackingPage(orderId: orderId),
          ),
        );
      }
      cart.clearCart();
    } catch (e) {
      if (context.mounted) {
        String errorMessage = 'حدث خطأ أثناء إرسال الطلب: $e';
        if (e is FirebaseFunctionsException) {
          errorMessage = 'خطأ من الخادم: ${e.message}';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(errorMessage), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _applyCoupon() async {
    final code = _couponController.text.trim();
    if (code.isEmpty) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('من فضلك سجل الدخول أولاً لاستخدام الكوبون.'),
          ),
        );
      }
      return;
    }

    try {
      final doc = await FirebaseFirestore.instance
          .collection('coupons')
          .doc(code)
          .get();

      if (!mounted) return;

      if (doc.exists) {
        final data = doc.data()!;

        final List<dynamic> usedBy = data['usedBy'] ?? [];
        if (usedBy.contains(user.uid)) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'لقد قمت باستخدام هذا الكوبون من قبل ولا يمكنك استخدامه مرة أخرى',
              ),
              backgroundColor: Colors.red,
            ),
          );
          return;
        }

        final discount = data['discount'] ?? 0;
        final minOrderAmount = (data['minOrderAmount'] ?? 0).toDouble();
        final cart = Provider.of<CartProvider>(context, listen: false);

        if (cart.totalAmount < minOrderAmount) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'لا يمكن استخدام الكوبون إلا عند طلب بقيمة $minOrderAmount جنيه أو أكثر',
              ),
            ),
          );
          return;
        }

        final expiry = data['expiry'] as Timestamp?;
        if (expiry != null && expiry.toDate().isBefore(DateTime.now())) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('الكوبون منتهي الصلاحية')),
          );
          return;
        }

        final maxUses = data['maxUses'] ?? 0;
        if (maxUses > 0 && usedBy.length >= maxUses) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم استخدام الكوبون بالكامل')),
          );
          return;
        }

        setState(() {
          couponDiscount = discount.toDouble();
          couponApplied = true;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم تطبيق الكوبون! خصم $couponDiscount جنيه')),
        );
      } else {
        setState(() {
          couponDiscount = 0;
          couponApplied = false;
        });
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('الكوبون غير صالح')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('خطأ في تطبيق الكوبون: $e')));
      }
    }
  }

  Future<Map<String, dynamic>?> _showOrderDetailsDialog(
    BuildContext context,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final user = FirebaseAuth.instance.currentUser;

    String initialName = prefs.getString('customer_name') ?? '';
    String initialPhone = prefs.getString('customer_phone') ?? '';
    String initialAddress = prefs.getString('customer_address') ?? '';

    if (user != null) {
      try {
        final doc = await FirebaseFirestore.instance
            .collection('clients')
            .doc(user.uid)
            .get();

        if (doc.exists) {
          final data = doc.data() ?? {};
          final firestoreName = data['name']?.toString() ?? '';
          final firestorePhone = data['phone']?.toString() ?? '';
          final firestoreAddress = data['address']?.toString() ?? '';

          if (firestoreName.isNotEmpty && firestoreName != 'غير متوفر') {
            initialName = firestoreName;
          }
          if (firestorePhone.isNotEmpty) {
            initialPhone = firestorePhone;
          }
          if (firestoreAddress.isNotEmpty) {
            initialAddress = firestoreAddress;
          }
        }
      } catch (e) {
        debugPrint('خطأ في جلب بيانات العميل من Firestore: $e');
      }
    }

    final nameController = TextEditingController(text: initialName);
    final phoneController = TextEditingController(text: initialPhone);
    final addressController = TextEditingController(text: initialAddress);
    final notesController = TextEditingController(
      text: prefs.getString('customer_notes') ?? '',
    );

    latlong.LatLng? location = selectedLocation.value;
    if (location == null) {
      try {
        Position pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
          ),
        );
        location = latlong.LatLng(pos.latitude, pos.longitude);
      } catch (e) {
        debugPrint('Error getting current location: $e');
      }
    }

    final saveDetails = ValueNotifier(prefs.getBool('save_details') ?? true);

    InputDecoration customInputDecoration({
      required String label,
      required String hint,
      required IconData icon,
    }) {
      return InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: BngezTheme.accentOrange),
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        counterText: '',
        labelStyle: const TextStyle(
          fontSize: 14,
          color: BngezTheme.primaryNavy,
        ),
        hintStyle: const TextStyle(fontSize: 12, color: Colors.grey),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(
            color: BngezTheme.accentOrange,
            width: 2,
          ),
        ),
      );
    }

    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 8,
          ),
          titlePadding: const EdgeInsets.only(
            top: 20,
            left: 20,
            right: 20,
            bottom: 8,
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: BngezTheme.accentOrange.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.assignment_ind_rounded,
                  color: BngezTheme.accentOrange,
                  size: 26,
                ),
              ),
              const SizedBox(width: 12),
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'بيانات التوصيل',
                    style: TextStyle(
                      color: BngezTheme.primaryNavy,
                      fontWeight: FontWeight.bold,
                      fontSize: 20,
                    ),
                  ),
                  Text(
                    'تأكد من صحة بياناتك لتأكيد الطلب',
                    style: TextStyle(
                      color: Colors.grey,
                      fontSize: 12,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                ],
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const SizedBox(height: 8),
                TextField(
                  controller: nameController,
                  decoration: customInputDecoration(
                    label: 'الاسم الكامل',
                    hint: 'أدخل اسمك الكريم',
                    icon: Icons.person_outline_rounded,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: phoneController,
                  keyboardType: TextInputType.phone,
                  maxLength: 11,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(11),
                  ],
                  decoration: customInputDecoration(
                    label: 'رقم الهاتف',
                    hint: '01xxxxxxxxx',
                    icon: Icons.phone_android_rounded,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: addressController,
                  decoration: customInputDecoration(
                    label: 'العنوان بالتفصيل',
                    hint: 'الشارع / رقم العمارة / الدور / الشقة',
                    icon: Icons.location_on_outlined,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: notesController,
                  maxLines: 2,
                  decoration: customInputDecoration(
                    label: 'ملاحظات إضافية (اختياري)',
                    hint: 'أي تعليمات خاصة بالطلب للطيار',
                    icon: Icons.note_alt_outlined,
                  ),
                ),
                const SizedBox(height: 16),
                ValueListenableBuilder<bool>(
                  valueListenable: saveDetails,
                  builder: (context, isChecked, child) {
                    return InkWell(
                      onTap: () async {
                        final newValue = !isChecked;
                        await prefs.setBool('save_details', newValue);
                        saveDetails.value = newValue;
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Checkbox(
                              activeColor: BngezTheme.accentOrange,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(4),
                              ),
                              value: isChecked,
                              onChanged: (bool? value) async {
                                await prefs.setBool(
                                  'save_details',
                                  value ?? false,
                                );
                                saveDetails.value = value ?? false;
                              },
                            ),
                            const Expanded(
                              child: Text(
                                'حفظ البيانات للطلبات القادمة',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: BngezTheme.primaryNavy,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          actionsPadding: const EdgeInsets.only(
            left: 20,
            right: 20,
            bottom: 20,
            top: 10,
          ),
          actions: <Widget>[
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      side: BorderSide(color: Colors.grey.shade300),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'إلغاء',
                      style: TextStyle(
                        color: Colors.grey,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    onPressed: () => Navigator.pop(context, null),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: BngezTheme.accentOrange,
                      elevation: 2,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.check_circle_outline,
                          color: Colors.white,
                          size: 20,
                        ),
                        SizedBox(width: 6),
                        Text(
                          'تأكيد',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                    onPressed: () {
                      final phone = phoneController.text.trim();
                      final bool isPhoneValid = RegExp(
                        r'^01[0-9]{9}$',
                      ).hasMatch(phone);

                      if (!isPhoneValid) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'رقم الهاتف غير صحيح! يجب أن يبدأ بـ 01 ويتكون من 11 رقم.',
                            ),
                            backgroundColor: Colors.red,
                          ),
                        );
                        return;
                      }

                      if (nameController.text.trim().isNotEmpty &&
                          addressController.text.trim().isNotEmpty &&
                          location != null) {
                        Navigator.pop(context, {
                          'name': nameController.text.trim(),
                          'phone': phone,
                          'address': addressController.text.trim(),
                          'location': location,
                          'saveData': saveDetails.value,
                          'notes': notesController.text.trim(),
                        });
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('الرجاء ملء جميع البيانات المطلوبة'),
                          ),
                        );
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cart = Provider.of<CartProvider>(context);
    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        backgroundColor: const Color(0xFFFF6600),
        centerTitle: true,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [BngezTheme.primaryNavy, Color(0xFF1E293B)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
        ),
        title: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'كل اللي عايزه يوصلك',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 22,
                color: Colors.white,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete, color: Colors.white),
            tooltip: 'مسح السلة',
            onPressed: () async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  title: const Text(
                    'تأكيد المسح',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  content: const Text(
                    'هل أنت متأكد أنك تريد مسح جميع محتويات السلة؟',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('إلغاء'),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                      ),
                      icon: const Icon(Icons.delete, color: Colors.white),
                      label: const Text('مسح'),
                      onPressed: () => Navigator.pop(context, true),
                    ),
                  ],
                ),
              );

              if (confirm == true) {
                final cartProvider = Provider.of<CartProvider>(
                  context,
                  listen: false,
                );
                cartProvider.clearCart();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Row(
                        children: [
                          Icon(Icons.delete, color: Colors.white),
                          SizedBox(width: 8),
                          Text('تم مسح السلة بالكامل'),
                        ],
                      ),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
          ),
        ],
      ),
      extendBodyBehindAppBar: true,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [BngezTheme.primaryNavy, BngezTheme.backgroundLight],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0.0, 0.3],
          ),
        ),
        child: SafeArea(
          child: cart.items.isEmpty
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.shopping_cart_outlined,
                          size: 80,
                          color: Colors.white70,
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'السلة فارغة. أضف بعض المنتجات!',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 24),
                        ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: BngezTheme.accentOrange,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 14,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(30),
                            ),
                            elevation: 5,
                          ),
                          icon: const Icon(Icons.add_shopping_cart, size: 22),
                          label: const Text(
                            'إضافة أصناف جديدة للمحل',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    return SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 800),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Container(
                                margin: const EdgeInsets.only(bottom: 16),
                                child: ElevatedButton.icon(
                                  onPressed: () {
                                    Navigator.pop(context);
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: BngezTheme.accentOrange,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                      horizontal: 16,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    elevation: 3,
                                  ),
                                  icon: const Icon(
                                    Icons.add_circle_outline,
                                    size: 22,
                                  ),
                                  label: const Text(
                                    'إضافة أصناف أخرى من المحل',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                              ListView.builder(
                                physics: const NeverScrollableScrollPhysics(),
                                shrinkWrap: true,
                                itemCount: cart.items.length,
                                itemBuilder: (context, index) {
                                  final item = cart.items.values
                                      .toList()[index];
                                  return Card(
                                    margin: const EdgeInsets.only(bottom: 12),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(15),
                                    ),
                                    elevation: 4,
                                    child: Padding(
                                      padding: const EdgeInsets.all(8.0),
                                      child: ListTile(
                                        leading: GestureDetector(
                                          onTap: () {
                                            _showZoomableImage(
                                              context,
                                              item.imageUrl,
                                            );
                                          },
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            child: item.imageUrl.isNotEmpty
                                                ? Image.network(
                                                    item.imageUrl,
                                                    width: 50,
                                                    height: 50,
                                                    fit: BoxFit.cover,
                                                    loadingBuilder:
                                                        (
                                                          context,
                                                          child,
                                                          loadingProgress,
                                                        ) {
                                                          if (loadingProgress ==
                                                              null) {
                                                            return Hero(
                                                              tag:
                                                                  item.imageUrl,
                                                              child: child,
                                                            );
                                                          }
                                                          return SizedBox(
                                                            width: 50,
                                                            height: 50,
                                                            child: Center(
                                                              child: CircularProgressIndicator(
                                                                color: BngezTheme
                                                                    .accentOrange,
                                                                value:
                                                                    loadingProgress
                                                                            .expectedTotalBytes !=
                                                                        null
                                                                    ? loadingProgress
                                                                              .cumulativeBytesLoaded /
                                                                          loadingProgress
                                                                              .expectedTotalBytes!
                                                                    : null,
                                                              ),
                                                            ),
                                                          );
                                                        },
                                                  )
                                                : Container(
                                                    width: 50,
                                                    height: 50,
                                                    color: Colors.grey[200],
                                                    child: const Icon(
                                                      Icons.fastfood,
                                                      color: Colors.grey,
                                                    ),
                                                  ),
                                          ),
                                        ),
                                        title: Text(
                                          item.name,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        subtitle: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            if (item.size != null &&
                                                item.size!.isNotEmpty)
                                              Text(
                                                "الحجم: ${item.size}",
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color:
                                                      BngezTheme.accentOrange,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            if (item.addons != null &&
                                                item.addons!.isNotEmpty)
                                              Text(
                                                "إضافات: ${item.addons!.map((a) => a['name']).join(', ')}",
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.grey,
                                                ),
                                              ),
                                            const SizedBox(height: 4),
                                            Text(
                                              "السعر: ${item.price.toStringAsFixed(2)} × ${item.quantity} = ${(item.price * item.quantity).toStringAsFixed(2)} جنيه",
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                        trailing: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            IconButton(
                                              icon: const Icon(
                                                Icons.remove_circle,
                                                color: Colors.red,
                                              ),
                                              onPressed: () async {
                                                if (item.quantity == 1) {
                                                  final confirmDelete = await showDialog<bool>(
                                                    context: context,
                                                    builder: (ctx) => AlertDialog(
                                                      shape: RoundedRectangleBorder(
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              16,
                                                            ),
                                                      ),
                                                      title: const Text(
                                                        'حذف الصنف',
                                                        style: TextStyle(
                                                          fontWeight:
                                                              FontWeight.bold,
                                                          color: BngezTheme
                                                              .primaryNavy,
                                                        ),
                                                      ),
                                                      content: Text(
                                                        'هل أنت متأكد من إزالة "${item.name}" من السلة؟',
                                                      ),
                                                      actions: [
                                                        TextButton(
                                                          onPressed: () =>
                                                              Navigator.pop(
                                                                ctx,
                                                                false,
                                                              ),
                                                          child: const Text(
                                                            'إلغاء',
                                                            style: TextStyle(
                                                              color:
                                                                  Colors.grey,
                                                            ),
                                                          ),
                                                        ),
                                                        ElevatedButton(
                                                          style:
                                                              ElevatedButton.styleFrom(
                                                                backgroundColor:
                                                                    Colors.red,
                                                              ),
                                                          onPressed: () =>
                                                              Navigator.pop(
                                                                ctx,
                                                                true,
                                                              ),
                                                          child: const Text(
                                                            'حذف',
                                                            style: TextStyle(
                                                              color:
                                                                  Colors.white,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  );

                                                  if (confirmDelete == true) {
                                                    cart.updateQuantity(
                                                      item.uniqueId,
                                                      0,
                                                    );
                                                  }
                                                } else {
                                                  cart.updateQuantity(
                                                    item.uniqueId,
                                                    item.quantity - 1,
                                                  );
                                                }
                                              },
                                            ),
                                            Text(
                                              '${item.quantity}',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            IconButton(
                                              icon: const Icon(
                                                Icons.add_circle,
                                                color: BngezTheme.accentOrange,
                                              ),
                                              onPressed: () =>
                                                  cart.updateQuantity(
                                                    item.uniqueId,
                                                    item.quantity + 1,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                              const SizedBox(height: 10),
                              _buildTotalsCard(context, cart),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }

  Widget _buildTotalsCard(BuildContext context, CartProvider cart) {
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      elevation: 8,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('إجمالي المنتجات', style: TextStyle(fontSize: 16)),
                Text(
                  '${cart.totalAmount.toStringAsFixed(2)} جنيه',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _isLoadingDeliveryFee
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 10),
                    child: Center(
                      child: CircularProgressIndicator(
                        color: BngezTheme.accentOrange,
                      ),
                    ),
                  )
                : Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'رسوم التوصيل',
                            style: TextStyle(fontSize: 16),
                          ),
                          Text(
                            '${(_deliveryFee ?? 20.0).toStringAsFixed(2)} جنيه',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: BngezTheme.accentOrange,
                            ),
                          ),
                        ],
                      ),
                      if (usePoints && clientPoints > 0) ...[
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'خصم النقاط',
                              style: TextStyle(fontSize: 16),
                            ),
                            Text(
                              '-${(clientPoints > cart.totalAmount ? cart.totalAmount : clientPoints.toDouble()).toStringAsFixed(0)} جنيه',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.red,
                              ),
                            ),
                          ],
                        ),
                      ],
                      const Divider(height: 20),
                      Builder(
                        builder: (context) {
                          double pointsDiscountUI = 0;
                          if (usePoints && clientPoints > 0) {
                            pointsDiscountUI = clientPoints.toDouble();
                            if (pointsDiscountUI > cart.totalAmount) {
                              pointsDiscountUI = cart.totalAmount;
                            }
                          }
                          final finalTotal =
                              cart.totalAmount -
                              pointsDiscountUI -
                              couponDiscount +
                              (_deliveryFee ?? 20.0);

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    'الإجمالي النهائي',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: BngezTheme.primaryNavy,
                                    ),
                                  ),
                                  Text(
                                    '${finalTotal.toStringAsFixed(2)} جنيه',
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.green,
                                    ),
                                  ),
                                ],
                              ),
                              if (pointsDiscountUI > 0)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    'وفّرت ${pointsDiscountUI.toStringAsFixed(0)} جنيه بنقاطك 🎉',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Colors.green,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
            const SizedBox(height: 20),
            if (clientPoints > 0)
              Row(
                children: [
                  Checkbox(
                    activeColor: BngezTheme.accentOrange,
                    value: usePoints,
                    onChanged: (val) {
                      setState(() {
                        usePoints = val ?? false;
                      });
                    },
                  ),
                  Text('استخدم نقاطي ($clientPoints نقطة)'),
                ],
              ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _couponController,
                    decoration: InputDecoration(
                      labelText: 'كود الخصم',
                      prefixIcon: const Icon(
                        Icons.card_giftcard,
                        color: BngezTheme.accentOrange,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      filled: true,
                      fillColor: const Color(0xFFF1F5F9),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 56,
                  child: ElevatedButton(
                    onPressed: _applyCoupon,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: BngezTheme.accentOrange,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'تطبيق',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (couponApplied)
              Text(
                'تم تطبيق الكوبون! خصم $couponDiscount جنيه',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.green,
                  fontWeight: FontWeight.bold,
                ),
              ),
            const SizedBox(height: 20),

            const Text(
              'طريقة الدفع',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: BngezTheme.primaryNavy,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Column(
                children: [
                  RadioGroup<String>(
                    groupValue: paymentMethod,
                    onChanged: (val) {
                      if (val != null) {
                        setState(() {
                          paymentMethod = val;
                        });
                      }
                    },
                    child: Column(
                      children: [
                        RadioListTile<String>(
                          title: const Text(
                            'كاش عند الاستلام',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: const Text(
                            'الدفع نقدًا للطيار عند الاستلام',
                          ),
                          value: 'cash',
                          activeColor: BngezTheme.accentOrange,
                        ),
                        const Divider(height: 1),
                        RadioListTile<String>(
                          title: const Text(
                            'محفظة إلكترونية / إنستا باي',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: const Text(
                            'التحويل مسبقًا من أي محفظة أو تطبيق إنستا باي',
                          ),
                          value: 'vodafone_cash',
                          activeColor: BngezTheme.accentOrange,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            if (paymentMethod == 'vodafone_cash') ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.red.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.phone_android, color: Colors.red),
                        SizedBox(width: 8),
                        Text(
                          'يرجى تحويل المبلغ على الرقم التالي:',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.red,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SelectableText(
                          vodafoneCashNumber,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 20,
                            color: Colors.black,
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          icon: const Icon(
                            Icons.copy,
                            color: BngezTheme.accentOrange,
                            size: 22,
                          ),
                          tooltip: 'نسخ الرقم',
                          onPressed: () {
                            Clipboard.setData(
                              ClipboardData(text: vodafoneCashNumber),
                            );
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('تم نسخ الرقم بنجاح'),
                                  duration: Duration(seconds: 2),
                                  backgroundColor: BngezTheme.primaryNavy,
                                ),
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () => _sendOrder(context, cart),
              style: ElevatedButton.styleFrom(
                backgroundColor: BngezTheme.primaryNavy,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
              ),
              child: const Text(
                'إرسال الطلب',
                style: TextStyle(
                  fontSize: 18,
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
