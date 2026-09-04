// ignore_for_file: use_build_context_synchronously
import 'package:intl/intl.dart';
import 'package:zed/pages/client_auth_screen.dart';
import 'customer_chat_page.dart'; // أو المسار الكامل للملف لو كان جوه فولدر معين
import 'package:firebase_messaging/firebase_messaging.dart';
import 'dart:async'; // تم إضافة الاستيراد ده للـ Timer
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart'; // لإجراء المكالمات
import 'privacy_policy_page.dart';
import 'add_items_page.dart'; // لو في نفس المجلد
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:badges/badges.dart' as badges;
import 'package:zed/store_orders_page.dart';
import 'package:audioplayers/audioplayers.dart'; // استيراد مكتبة audioplayers
import 'add_offer_page.dart'; // تأكد إن المسار صحيح بالنسبة لمجلد lib

class _EditableField extends StatefulWidget {
  final String initialValue;
  final String label;
  final Function(String) onSave;
  final TextInputType keyboardType;
  final bool isLoading;
  final double fontSize;
  final FontWeight fontWeight;

  const _EditableField({
    required this.initialValue,
    required this.label,
    required this.onSave,
    this.keyboardType = TextInputType.text,
    required this.isLoading,
    this.fontSize = 22,
    this.fontWeight = FontWeight.bold,
  });

  @override
  State<_EditableField> createState() => _EditableFieldState();
}

class _EditableFieldState extends State<_EditableField> {
  late TextEditingController _controller;
  bool _isEditing = false;
  final FocusNode _focusNode = FocusNode();
  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
    _focusNode.addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(covariant _EditableField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialValue != widget.initialValue && !_isEditing) {
      _controller.text = widget.initialValue;
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (!_focusNode.hasFocus && _isEditing) {
      _toggleEdit(context);
    }
  }

  void _toggleEdit(BuildContext context) {
    if (_isEditing) {
      if (_controller.text.trim() != widget.initialValue.trim() &&
          _controller.text.trim().isNotEmpty) {
        widget.onSave(_controller.text.trim());
      }
    }
    setState(() {
      _isEditing = !_isEditing;
      if (_isEditing) {
        FocusScope.of(context).requestFocus(_focusNode);
        _controller.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _controller.text.length,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          onPressed: widget.isLoading ? null : () => _toggleEdit(context),
          icon: widget.isLoading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white70),
                  ),
                )
              : Icon(
                  _isEditing ? Icons.check_circle : Icons.edit,
                  color: Colors.white70,
                  size: 20,
                ),
        ),
        Expanded(
          child: TextFormField(
            controller: _controller,
            focusNode: _focusNode,
            readOnly: !_isEditing,
            enabled: !widget.isLoading,
            keyboardType: widget.keyboardType,
            style: TextStyle(
              fontSize: widget.fontSize,
              fontWeight: widget.fontWeight,
              color: _isEditing ? Colors.white : Colors.white70,
            ),
            textAlign: TextAlign.right,
            decoration: InputDecoration(
              hintText: widget.label,
              border: InputBorder.none,
              fillColor: _isEditing
                  ? Colors.white.withAlpha((0.1 * 255).round())
                  : Colors.transparent,
              filled: _isEditing,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 4,
              ),
            ),
            onFieldSubmitted: (val) => _toggleEdit(context),
          ),
        ),
      ],
    );
  }
}

// Custom widget للعداد التنازلي لكل طلب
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
  Duration _remainingTime = Duration.zero;
  Timer? _timer;
  String _displayText = '';
  double _progress = 1.0; // للـ CircularProgressIndicator

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant OrderCountdownWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.createdAt != oldWidget.createdAt ||
        widget.acceptedAt != oldWidget.acceptedAt ||
        widget.status != oldWidget.status) {
      _timer?.cancel();
      _startTimer();
    }
  }

  void _startTimer() {
    if (widget.status == 'pending' || widget.status == 'accepted') {
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        _updateCountdown();
      });
      _updateCountdown();
    } else {
      _updateDisplayForFinalStatus();
    }
  }

  void _updateCountdown() {
    final now = DateTime.now();
    DateTime startTime;
    Duration totalDuration;

    if (widget.status == 'pending') {
      startTime = widget.createdAt;
      totalDuration = const Duration(minutes: 5);
      _displayText = 'لللقبول: ';
    } else if (widget.status == 'accepted' && widget.acceptedAt != null) {
      startTime = widget.acceptedAt!;
      totalDuration = const Duration(minutes: 25);
      _displayText = 'للتسليم: ';
    } else {
      _timer?.cancel();
      _displayText = 'انتهى';
      _progress = 0.0;
      setState(() {});
      return;
    }

    final endTime = startTime.add(totalDuration);
    if (now.isBefore(endTime)) {
      _remainingTime = endTime.difference(now);
      _progress = _remainingTime.inSeconds / totalDuration.inSeconds;
      setState(() {
        _displayText +=
            '${_remainingTime.inMinutes.remainder(60).toString().padLeft(2, '0')}:${_remainingTime.inSeconds.remainder(60).toString().padLeft(2, '0')}';
      });
    } else {
      _timer?.cancel();
      _displayText = 'انتهى';
      _progress = 0.0;
      setState(() {});
    }
  }

  void _updateDisplayForFinalStatus() {
    if (widget.status == 'completed') {
      _displayText = 'تم التسليم';
      _progress = 0.0;
    } else if (widget.status == 'rejected' || widget.status == 'cancelled') {
      _displayText = 'انتهى';
      _progress = 0.0;
    } else {
      _displayText = 'انتهى';
      _progress = 0.0;
    }
    setState(() {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Color countdownColor;
    Color progressColor;
    Widget leadingIcon;

    if (widget.status == 'pending') {
      countdownColor = const Color(0xFFE65100);
      progressColor = const Color(0xFFE65100);
      leadingIcon = SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(
          value: _progress,
          strokeWidth: 2,
          valueColor: AlwaysStoppedAnimation<Color>(
            _remainingTime.inSeconds <= 60 ? Colors.red : progressColor,
          ),
          backgroundColor: Colors.orange.shade100,
        ),
      );
    } else if (widget.status == 'accepted') {
      countdownColor = const Color(0xFF101C38);
      progressColor = const Color(0xFF101C38);
      leadingIcon = SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(
          value: _progress,
          strokeWidth: 2,
          valueColor: AlwaysStoppedAnimation<Color>(
            _remainingTime.inSeconds <= 60 ? Colors.red : progressColor,
          ),
          backgroundColor: Colors.blue.shade100,
        ),
      );
    } else if (widget.status == 'completed') {
      countdownColor = Colors.green;
      leadingIcon = const Icon(
        Icons.check_circle,
        color: Colors.green,
        size: 20,
      );
    } else {
      countdownColor = Colors.grey;
      leadingIcon = const Icon(
        Icons.info_outline,
        color: Colors.grey,
        size: 20,
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        leadingIcon,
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

class OrderPage extends StatefulWidget {
  final String storeName;
  final String address;
  final String phone;
  final String storeRegion;
  final bool isGuest;
  final String storeId;
  final String? storeLogo;
  final double lat;
  final double lng;
  final double averageRating;
  final String createdAt;
  final bool isOpen;
  final String logoUrl;
  final double totalRating;
  const OrderPage({
    super.key,
    required this.storeId,
    required this.storeName,
    required this.address,
    required this.phone,
    required this.storeRegion,
    this.storeLogo,
    required this.lat,
    required this.lng,
    required this.averageRating,
    required this.createdAt,
    required this.isOpen,
    required this.logoUrl,
    required this.totalRating,
    this.isGuest = false,
  });

  @override
  OrderPageState createState() => OrderPageState();
}

class OrderPageState extends State<OrderPage> {
  File? _storeLogoFile;
  final ImagePicker picker = ImagePicker();
  final _audioPlayer = AudioPlayer();
  int _previousOrdersCount = 0;
  bool isChatActive = false;
  bool _isStoreOpen = false;

  @override
  void initState() {
    super.initState();
    _isStoreOpen = widget.isOpen;
    _setupOrdersStream();
    _updateStoreFcmToken();
  }

  Future<void> _updateStoreFcmToken() async {
    try {
      String? token = await FirebaseMessaging.instance.getToken();
      if (token != null) {
        await FirebaseFirestore.instance
            .collection('stores')
            .doc(widget.storeId)
            .update({'fcmToken': token});
      }
    } catch (e) {
      debugPrint('Error updating FCM Token: $e');
    }
  }

  // 💡 دالة مسح التوكين من الفايرستور والجهاز عند تسجيل الخروج
  Future<void> _clearStoreFcmToken() async {
    try {
      // 1. مسح التوكين من وثيقة المتجر في الفايرستور
      await FirebaseFirestore.instance
          .collection('stores')
          .doc(widget.storeId)
          .update({'fcmToken': FieldValue.delete()});

      // 2. مسح التوكين الخاص بـ FCM من جهاز الموبايل
      await FirebaseMessaging.instance.deleteToken();

      debugPrint('تم مسح FCM Token للمتجر بنجاح عند تسجيل الخروج');
    } catch (e) {
      debugPrint('Error clearing FCM Token: $e');
    }
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    super.dispose();
  }

  void _setupOrdersStream() {
    FirebaseFirestore.instance
        .collection('stores')
        .doc(widget.storeId)
        .collection('orders')
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .listen((snapshot) {
          final newOrdersCount = snapshot.docs.length;
          if (newOrdersCount > _previousOrdersCount) {
            _playOrderSound();
          }
          _previousOrdersCount = newOrdersCount;
        });
  }

  Future<void> _playOrderSound() async {
    await _audioPlayer.play(AssetSource('sounds/new_order_sound.mp3'));
  }

  static const String imagekitPublicKey = 'public_DdZaQNVPnIkcdTeeu+GlqFVn1hM=';
  static const String imagekitUploadUrl =
      'https://upload.imagekit.io/api/v1/files/upload';
  static const String imagekitFolder = '/stores_logos';
  static const String imagekitPrivateKey =
      'private_XVb2nRDWt1k6eOf1UB306WjwIoY=';

  Future<void> _pickAndUploadLogo() async {
    try {
      final pickedFile = await picker.pickImage(source: ImageSource.gallery);
      if (pickedFile != null) {
        setState(() {
          _storeLogoFile = File(pickedFile.path);
        });
        await uploadLogoToImageKit();
      }
    } catch (e) {
      debugPrint('Error picking image: $e');
    }
  }

  Future<void> uploadLogoToImageKit() async {
    if (_storeLogoFile == null) return;

    try {
      final uri = Uri.parse(OrderPageState.imagekitUploadUrl);
      final request = http.MultipartRequest('POST', uri);
      request.headers['Authorization'] =
          'Basic ${base64.encode(utf8.encode('${OrderPageState.imagekitPrivateKey}:'))}';

      request.files.add(
        await http.MultipartFile.fromPath(
          'file',
          _storeLogoFile!.path,
          filename: _storeLogoFile!.path.split('/').last,
        ),
      );

      request.fields['publicKey'] = OrderPageState.imagekitPublicKey;
      request.fields['fileName'] = _storeLogoFile!.path.split('/').last;
      request.fields['folder'] = OrderPageState.imagekitFolder;

      final streamedResponse = await request.send();
      final resp = await http.Response.fromStream(streamedResponse);

      if (resp.statusCode == 200 || resp.statusCode == 201) {
        final Map<String, dynamic> data = json.decode(resp.body);
        final imageUrl = data['url'] as String?;
        if (imageUrl != null) {
          setState(() {});
          await FirebaseFirestore.instance
              .collection('stores')
              .doc(widget.storeId)
              .update({'logoUrl': imageUrl});

          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('تم تحديث ورفع لوجو المحل بنجاح.')),
            );
          }
        } else {
          throw Exception('رفع فشل: لم يرجع رابط الصورة.');
        }
      } else {
        throw Exception('خطأ أثناء الرفع: ${resp.statusCode} ${resp.body}');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('خطأ في رفع اللوجو: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  bool isSending = false;
  final ordersCountController = TextEditingController();
  List<TextEditingController> destinationControllers = [];
  List<TextEditingController> priceControllers = [];

  double? _currentLatitude;
  double? _currentLongitude;

  String get _storeDocId => widget.storeId;

  String _medalForCount(int count) {
    if (count >= 100) return "🥇";
    if (count >= 50) return "🥈";
    if (count >= 1) return "🥉";
    return "⏳";
  }

  Future<void> _logout() async {
    try {
      // 💡 مسح توكين الإشعارات قبل الخروج لمنع استقبال الإشعارات
      await _clearStoreFcmToken();

      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();

      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const ClientAuthScreen()),
        (Route<dynamic> route) => false,
      );
    } catch (e) {
      debugPrint('Error during logout: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('حدث خطأ أثناء تسجيل الخروج: $e')));
    }
  }

  void generateFields() {
    int count = int.tryParse(ordersCountController.text.trim()) ?? 0;
    if (count == destinationControllers.length) {
      return;
    }
    for (var controller in destinationControllers) {
      controller.dispose();
    }
    for (var controller in priceControllers) {
      controller.dispose();
    }
    destinationControllers = List.generate(count, (index) {
      final controller = TextEditingController();
      controller.addListener(() {
        _updatePriceForDestination(controller.text, index);
      });
      return controller;
    });
    priceControllers = List.generate(count, (_) => TextEditingController());
    setState(() {});
  }

  void _updatePriceForDestination(String destinationAddress, int index) {
    if (destinationAddress.isEmpty) {
      priceControllers[index].text = '';
      setState(() {});
    }
  }

  Future<void> previewOrder() async {
    List<Map<String, String>> orders = [];
    for (int i = 0; i < destinationControllers.length; i++) {
      orders.add({
        'destination': destinationControllers[i].text.trim(),
        'price': priceControllers[i].text.trim(),
      });
    }

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text(
          'معاينة الطلب',
          style: TextStyle(color: Color(0xFF101C38)),
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('اسم المحل: ${widget.storeName}'),
              Text('العنوان: ${widget.address}'),
              Text('المنطقة: ${widget.storeRegion}'),
              Text('الهاتف: ${widget.phone}'),
              if (_currentLatitude != null && _currentLongitude != null)
                Text(
                  'موقع المحل: ${_currentLatitude!.toStringAsFixed(4)}, ${_currentLongitude!.toStringAsFixed(4)}',
                )
              else
                const Text('موقع المحل: غير متاح حالياً'),
              const SizedBox(height: 10),
              const Text(
                'تفاصيل الطلب:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              ...orders.map(
                (e) => Text(
                  '    - الى: ${e['destination']} - السعر: ${e['price']} جنيه',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'حسناً',
              style: TextStyle(color: Color(0xFF101C38)),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> sendOrder() async {
    var connectivityResult = await Connectivity().checkConnectivity();
    if (connectivityResult.contains(ConnectivityResult.none)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('لا يوجد اتصال بالإنترنت. يرجى التحقق من الشبكة.'),
        ),
      );
      return;
    }

    if (destinationControllers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الرجاء إدخال وجهة واحدة على الأقل.')),
      );
      return;
    }

    Map<String, dynamic> storeDetails = {
      'address': widget.address,
      'averageRating': widget.averageRating,
      'createdAt': widget.createdAt,
      'isOpen': widget.isOpen,
      'location': {'lat': widget.lat, 'lng': widget.lng},
      'logoUrl': widget.logoUrl,
      'phone': widget.phone,
      'storeName': widget.storeName,
      'storeRegion': widget.storeRegion,
      'totalRating': widget.totalRating,
    };

    try {
      for (int i = 0; i < destinationControllers.length; i++) {
        String destination = destinationControllers[i].text.trim();
        String price = priceControllers[i].text.trim();

        if (destination.isNotEmpty && price.isNotEmpty) {
          Map<String, dynamic> orderData = {
            'destination': destination,
            'deliveryPrice': double.parse(price),
            'storeDetails': storeDetails,
            'status': 'pending',
            'timestamp': FieldValue.serverTimestamp(),
          };

          await FirebaseFirestore.instance
              .collection('store_orders')
              .add(orderData);
        }
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إرسال كل الطلبات بنجاح!')),
      );

      ordersCountController.clear();
      destinationControllers.clear();
      priceControllers.clear();
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('حصل خطأ أثناء الإرسال: $e')));
    }
  }

  void calculateTotal() {
    double total = 0;
    for (var controller in priceControllers) {
      total += double.tryParse(controller.text.trim()) ?? 0;
    }
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text(
          'إجمالي سعر التوصيل',
          style: TextStyle(color: Color(0xFF101C38)),
        ),
        content: Text(
          'الإجمالي: ${total.toStringAsFixed(2)} جنيه',
          style: const TextStyle(fontSize: 18),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'حسناً',
              style: TextStyle(color: Color(0xFF101C38)),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _fetchPreviousOrders() async {
    if (!mounted) return;
    debugPrint('DEBUG: _fetchPreviousOrders started.');

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const AlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: Color(0xFF101C38)),
            SizedBox(height: 16),
            Text('جاري تحميل الطلبات السابقة...'),
          ],
        ),
      ),
    );

    try {
      final completedOrdersQuery = await FirebaseFirestore.instance
          .collection('stores')
          .doc(widget.storeId)
          .collection('orders')
          .where('status', whereIn: ['completed'])
          .orderBy('timestamp', descending: true)
          .limit(20)
          .get();

      if (!mounted) return;
      Navigator.pop(context);

      List<Widget> orderWidgets = [];

      if (completedOrdersQuery.docs.isEmpty) {
        orderWidgets.add(
          const Text(
            'لا توجد طلبات سابقة مكتملة.',
            style: TextStyle(fontSize: 16),
          ),
        );
      } else {
        for (var doc in completedOrdersQuery.docs) {
          final data = doc.data();
          final orderNumber = data['orderNumber']?.toString() ?? doc.id;
          final customerName = data['customerName'] ?? 'غير معروف';
          final customerPhone = data['customerPhone'] ?? 'غير معروف';
          final timestamp =
              (data['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now();
          final totalItemsPrice =
              (data['totalItemsPrice'] as num?)?.toDouble() ?? 0.0;
          final profitPercentage =
              (data['profitPercentage'] as num?)?.toDouble() ?? 0.0;
          final originalTotal = totalItemsPrice > 0 && profitPercentage >= 0
              ? totalItemsPrice / (1 + profitPercentage)
              : totalItemsPrice;

          final items =
              (data['items'] as List?)?.cast<Map<String, dynamic>>() ?? [];

          orderWidgets.add(
            Card(
              elevation: 4,
              margin: const EdgeInsets.symmetric(vertical: 8.0),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'طلب رقم: ${orderNumber.length > 5 ? orderNumber.substring(0, 5) : orderNumber}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'العميل: $customerName',
                      style: const TextStyle(fontSize: 14),
                    ),
                    Text(
                      'رقم الهاتف: $customerPhone',
                      style: const TextStyle(fontSize: 14),
                    ),
                    Text(
                      'إجمالي الطلب: ${originalTotal.toStringAsFixed(2)} ج.م',
                      style: const TextStyle(
                        fontSize: 14,
                        color: Colors.green,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'التاريخ: ${DateFormat('yyyy-MM-dd – kk:mm').format(timestamp)}',
                      style: const TextStyle(fontSize: 13, color: Colors.grey),
                    ),
                    const Divider(height: 10),
                    const Text(
                      'تفاصيل الأصناف:',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ...items.map((item) {
                      final name = item['name'] ?? 'منتج غير معروف';
                      final quantity = item['quantity'] ?? 1;
                      return Text(
                        '- $name × $quantity',
                        style: const TextStyle(fontSize: 13),
                      );
                    }),
                  ],
                ),
              ),
            ),
          );
        }
      }

      if (!mounted) return;
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text(
            'الطلبات السابقة المكتملة',
            style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold),
          ),
          content: SizedBox(
            width: double.maxFinite,
            height: MediaQuery.of(context).size.height * 0.6,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: orderWidgets,
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إغلاق', style: TextStyle(color: Colors.green)),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context);
      debugPrint('ERROR: Failed to fetch previous orders: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('حدث خطأ أثناء تحميل الطلبات السابقة: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final storeDocStream = FirebaseFirestore.instance
        .collection('stores')
        .doc(_storeDocId)
        .snapshots();

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F9),
      appBar: AppBar(
        title: StreamBuilder<DocumentSnapshot>(
          stream: storeDocStream,
          builder: (context, snapshot) {
            String currentStoreName = widget.storeName;
            if (snapshot.hasData && snapshot.data!.exists) {
              final data = snapshot.data!.data() as Map<String, dynamic>;
              currentStoreName = data['storeName'] ?? widget.storeName;
            }
            return Text(
              currentStoreName,
              style: const TextStyle(
                color: Color(0xFF101C38),
                fontWeight: FontWeight.bold,
                fontSize: 20,
              ),
            );
          },
        ),
        backgroundColor: Colors.white,
        elevation: 1,
        iconTheme: const IconThemeData(color: Color(0xFF101C38)),
        actions: [
          Row(
            children: [
              Text(
                _isStoreOpen ? 'المحل مفتوح' : 'المحل مغلق',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: _isStoreOpen ? Colors.green : Colors.red,
                ),
              ),
              Switch(
                value: _isStoreOpen,
                activeThumbColor: Colors.green,
                inactiveThumbColor: Colors.red,
                onChanged: (value) async {
                  setState(() {
                    _isStoreOpen = value;
                  });
                  try {
                    await FirebaseFirestore.instance
                        .collection('stores')
                        .doc(widget.storeId)
                        .update({'isOpen': _isStoreOpen});
                  } catch (e) {
                    setState(() {
                      _isStoreOpen = !_isStoreOpen;
                    });
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('خطأ في تحديث حالة المحل: $e')),
                      );
                    }
                  }
                },
              ),
            ],
          ),
          Builder(
            builder: (BuildContext builderContext) {
              return IconButton(
                icon: const Icon(
                  Icons.account_circle,
                  color: Color(0xFFE65100),
                  size: 28,
                ),
                onPressed: () {
                  Scaffold.of(builderContext).openEndDrawer();
                },
              );
            },
          ),
        ],
      ),

      endDrawer: Drawer(
        width: MediaQuery.of(context).size.width * 0.75,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(25),
            bottomLeft: Radius.circular(25),
          ),
        ),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
          child: Container(
            height: MediaQuery.of(context).size.height,
            color: Colors.white.withAlpha(230),
            child: StreamBuilder<DocumentSnapshot>(
              stream: storeDocStream,
              builder: (context, snap) {
                int ordersCount = 0;
                String? logoUrl;
                String storeName = widget.storeName;
                String storeAddress = widget.address;
                String phone = widget.phone;
                Map<String, dynamic>? location;
                bool isLoading = false;

                if (snap.hasData && snap.data!.exists) {
                  final m = snap.data!.data() as Map<String, dynamic>;
                  ordersCount = (m['ordersCount'] as num?)?.toInt() ?? 0;
                  logoUrl = m['logoUrl'] as String?;
                  storeName = m['storeName'] ?? storeName;
                  storeAddress = m['address'] ?? storeAddress;
                  phone = m['phone'] ?? phone;
                  location = m['location'] as Map<String, dynamic>?;
                }

                final medal = _medalForCount(ordersCount);

                Future<void> updateField(String field, dynamic value) async {
                  setState(() => isLoading = true);
                  try {
                    await FirebaseFirestore.instance
                        .collection('stores')
                        .doc(widget.storeId)
                        .update({field: value});
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'تم تحديث ${field == 'storeName'
                              ? 'اسم المتجر'
                              : field == 'address'
                              ? 'العنوان'
                              : 'رقم الهاتف'} بنجاح',
                        ),
                      ),
                    );
                  } catch (e) {
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('حدث خطأ أثناء التحديث')),
                    );
                  } finally {
                    setState(() => isLoading = false);
                  }
                }

                return SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          vertical: 25,
                          horizontal: 16,
                        ),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF101C38), Color(0xFFE65100)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(25),
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Stack(
                              children: [
                                CircleAvatar(
                                  radius: 45,
                                  backgroundColor: Colors.white,
                                  backgroundImage:
                                      logoUrl != null && logoUrl.isNotEmpty
                                      ? NetworkImage(logoUrl)
                                      : null,
                                  child: (logoUrl == null || logoUrl.isEmpty)
                                      ? const Icon(
                                          Icons.store,
                                          size: 40,
                                          color: Color(0xFF101C38),
                                        )
                                      : null,
                                ),
                                Positioned(
                                  bottom: 0,
                                  right: 0,
                                  child: CircleAvatar(
                                    radius: 15,
                                    backgroundColor: Colors.white,
                                    child: IconButton(
                                      padding: EdgeInsets.zero,
                                      icon: const Icon(Icons.edit, size: 18),
                                      color: const Color(0xFFE65100),
                                      onPressed: _pickAndUploadLogo,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              medal,
                              style: const TextStyle(
                                fontSize: 36,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 8),
                            _EditableField(
                              initialValue: storeName,
                              label: 'اسم المحل',
                              onSave: (val) => updateField('storeName', val),
                              isLoading: isLoading,
                            ),
                            const SizedBox(height: 4),
                            _EditableField(
                              initialValue: storeAddress,
                              label: 'العنوان',
                              onSave: (val) => updateField('address', val),
                              isLoading: isLoading,
                              fontSize: 14,
                              fontWeight: FontWeight.normal,
                            ),
                            const SizedBox(height: 4),
                            _EditableField(
                              initialValue: phone,
                              label: 'رقم الهاتف',
                              onSave: (val) => updateField('phone', val),
                              keyboardType: TextInputType.phone,
                              isLoading: isLoading,
                              fontSize: 14,
                              fontWeight: FontWeight.normal,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      ListTile(
                        leading: const Icon(
                          Icons.location_on,
                          color: Color(0xFF101C38),
                        ),
                        title: Text(
                          'العنوان: $storeAddress',
                          style: const TextStyle(fontSize: 16),
                        ),
                      ),
                      ListTile(
                        leading: const Icon(
                          Icons.map,
                          color: Color(0xFF101C38),
                        ),
                        title: Text(
                          'المنطقة: ${widget.storeRegion}',
                          style: const TextStyle(fontSize: 16),
                        ),
                      ),
                      ListTile(
                        leading: const Icon(
                          Icons.phone,
                          color: Color(0xFF101C38),
                        ),
                        title: Text(
                          'رقم الهاتف: $phone',
                          style: const TextStyle(fontSize: 16),
                        ),
                      ),
                      if (location != null) ...[
                        ListTile(
                          leading: const Icon(
                            Icons.my_location,
                            color: Color(0xFF101C38),
                          ),
                          title: Text(() {
                            final lat = (location?['lat'] as num?)?.toDouble();
                            final lng = (location?['lng'] as num?)?.toDouble();
                            return 'الموقع: ${lat?.toStringAsFixed(4) ?? ''}, ${lng?.toStringAsFixed(4) ?? ''}';
                          }(), style: const TextStyle(fontSize: 16)),
                        ),
                      ],
                      const Divider(color: Colors.blueGrey, height: 30),
                      ListTile(
                        leading: const Icon(
                          Icons.support_agent,
                          color: Color(0xFFE65100),
                          size: 26,
                        ),
                        title: const Text(
                          'الدعم والمساعدة',
                          style: TextStyle(
                            fontSize: 18,
                            color: Color(0xFFE65100),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        onTap: () async {
                          Navigator.pop(context);
                          const phoneNum = '0201556798005';
                          final Uri whatsappUri = Uri.parse(
                            'https://wa.me/$phoneNum',
                          );
                          if (await canLaunchUrl(whatsappUri)) {
                            await launchUrl(
                              whatsappUri,
                              mode: LaunchMode.externalApplication,
                            );
                          } else {
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'لا يمكن فتح واتساب على هذا الجهاز',
                                ),
                              ),
                            );
                          }
                        },
                      ),
                      ListTile(
                        leading: const Icon(
                          Icons.history,
                          color: Color(0xFF101C38),
                        ),
                        title: const Text(
                          'الطلبات السابقة',
                          style: TextStyle(
                            fontSize: 18,
                            color: Color(0xFF101C38),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        onTap: () {
                          Navigator.pop(context);
                          _fetchPreviousOrders();
                        },
                      ),
                      const Divider(color: Colors.blueGrey, height: 30),
                      ListTile(
                        leading: const Icon(
                          Icons.privacy_tip,
                          color: Colors.grey,
                        ),
                        title: const Text(
                          'السياسات والخصوصية',
                          style: TextStyle(
                            fontSize: 18,
                            color: Colors.grey,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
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
                      const Divider(color: Colors.blueGrey, height: 30),
                      ListTile(
                        leading: const Icon(Icons.logout, color: Colors.red),
                        title: const Text(
                          'تسجيل الخروج',
                          style: TextStyle(
                            fontSize: 18,
                            color: Colors.red,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        onTap: () {
                          Navigator.pop(context);
                          _logout();
                        },
                      ),
                      const SizedBox(height: 30),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),

      // === تحسين جسم الشاشة وتنسيق الأزرار باحترافية ===
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12.0),
            child: Column(
              children: [
                // === هيدر المحل واللوجو ===
                StreamBuilder<DocumentSnapshot>(
                  stream: storeDocStream,
                  builder: (context, snapshot) {
                    String? activeLogoUrl;
                    String currentStoreName = widget.storeName;

                    if (snapshot.hasData && snapshot.data!.exists) {
                      final data =
                          snapshot.data!.data() as Map<String, dynamic>;
                      activeLogoUrl = data['logoUrl'] as String?;
                      currentStoreName = data['storeName'] ?? widget.storeName;
                    }

                    final double screenWidth = MediaQuery.of(
                      context,
                    ).size.width;
                    final double logoRadius = screenWidth < 400
                        ? screenWidth * 0.18
                        : screenWidth * 0.15;

                    return Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 16.0),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.04),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          GestureDetector(
                            onTap: _pickAndUploadLogo,
                            child: Stack(
                              alignment: Alignment.bottomRight,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(3),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: const Color(0xFFE65100),
                                      width: 2.5,
                                    ),
                                  ),
                                  child: CircleAvatar(
                                    radius: logoRadius,
                                    backgroundColor: Colors.grey.shade100,
                                    backgroundImage:
                                        activeLogoUrl != null &&
                                            activeLogoUrl.isNotEmpty
                                        ? NetworkImage(activeLogoUrl)
                                        : null,
                                    child:
                                        (activeLogoUrl == null ||
                                            activeLogoUrl.isEmpty)
                                        ? Icon(
                                            Icons.storefront,
                                            size: logoRadius * 1.0,
                                            color: const Color(0xFF101C38),
                                          )
                                        : null,
                                  ),
                                ),
                                const CircleAvatar(
                                  radius: 14,
                                  backgroundColor: Color(0xFFE65100),
                                  child: Icon(
                                    Icons.camera_alt,
                                    size: 14,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            currentStoreName,
                            style: const TextStyle(
                              fontSize: 19,
                              color: Color(0xFF101C38),
                              fontWeight: FontWeight.bold,
                              fontFamily: 'Cairo',
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),

                const SizedBox(height: 18),

                // === كارت "الطلبات المطلوبة" الرئيسي بتصميم Gradient ظريف ===
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: const LinearGradient(
                        colors: [Color(0xFF101C38), Color(0xFF1E3A5F)],
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF101C38).withValues(alpha: 0.3),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  StoreOrdersPage(storeId: widget.storeId),
                            ),
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20.0,
                            vertical: 18.0,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.12,
                                      ),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Icon(
                                      Icons.shopping_bag_rounded,
                                      color: Colors.white,
                                      size: 26,
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  const Text(
                                    'الطلبات الجديدة',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      fontFamily: 'Cairo',
                                    ),
                                  ),
                                ],
                              ),
                              StreamBuilder<QuerySnapshot>(
                                stream: FirebaseFirestore.instance
                                    .collection('stores')
                                    .doc(widget.storeId)
                                    .collection('orders')
                                    .where('status', isEqualTo: 'pending')
                                    .snapshots(),
                                builder: (context, snapshot) {
                                  if (snapshot.connectionState ==
                                      ConnectionState.waiting) {
                                    return const SizedBox();
                                  }
                                  if (snapshot.hasError) {
                                    return const Icon(
                                      Icons.error,
                                      color: Colors.red,
                                    );
                                  }
                                  final docs = snapshot.data?.docs ?? [];
                                  int ordersCount = docs.length;
                                  return badges.Badge(
                                    showBadge: ordersCount > 0,
                                    badgeStyle: const badges.BadgeStyle(
                                      badgeColor: Color(0xFFE65100),
                                      padding: EdgeInsets.all(8),
                                    ),
                                    badgeContent: Text(
                                      ordersCount.toString(),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    child: const SizedBox(width: 8),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // === زر إضافة صنف وزر إضافة عروض متناسقان ===
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Row(
                    children: [
                      // زر إضافة صنف
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.04),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) =>
                                        AddItemsPage(storeId: widget.storeId),
                                  ),
                                );
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 18.0,
                                  horizontal: 12.0,
                                ),
                                child: Column(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: Colors.green.shade50,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.add_shopping_cart_rounded,
                                        color: Colors.green,
                                        size: 28,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    const Text(
                                      'إضافة صنف',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                        color: Color(0xFF101C38),
                                        fontFamily: 'Cairo',
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      // زر إضافة عروض
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.04),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => AddOfferPage(
                                      storeId: widget.storeId,
                                      storeName: widget.storeName,
                                    ),
                                  ),
                                );
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 18.0,
                                  horizontal: 12.0,
                                ),
                                child: Column(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: Colors.orange.shade50,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.local_offer_rounded,
                                        color: Color(0xFFE65100),
                                        size: 28,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    const Text(
                                      'إضافة عروض',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                        color: Color(0xFF101C38),
                                        fontFamily: 'Cairo',
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // === زيادة المسافة الهامشية قبل زر المندوب ليزاح للأسفل بوضوح ===
                const SizedBox(height: 45),

                // === زر "عاوز مندوب توصيل" بتصميم ممتاز وعصري ===
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: const LinearGradient(
                        colors: [Color(0xFFE65100), Color(0xFFFF7043)],
                        begin: Alignment.centerRight,
                        end: Alignment.centerLeft,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(
                            0xFFE65100,
                          ).withValues(alpha: 0.35),
                          blurRadius: 12,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const ChatPage(),
                          ),
                        );
                      },
                      icon: const Icon(
                        Icons.delivery_dining_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                      label: const Text(
                        'عاوز مندوب توصيل',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          fontFamily: 'Cairo',
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        padding: const EdgeInsets.symmetric(vertical: 16.0),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 30),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
