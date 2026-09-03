// ignore_for_file: use_build_context_synchronously

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'dart:math';

// 🎨 الألوان الموحدة لهوية بنجز بناءً على الشعار الرسمي الجديد
class BngezTheme {
  static const Color primaryNavy = Color(0xFF0F172A); // كحلي غامق
  static const Color accentOrange = Color(0xFFFF6600); // برتقالي حيوي
  static const Color backgroundLight = Color(0xFFF8FAFC); // خلفية فاتحة ونظيفة
}

// إحداثيات مركز مدينة المنصورة
const double centerLat = 31.0409;
const double centerLng = 31.3785;

// دالة لحساب المسافة بين نقطتين بالكيلومتر (Haversine)
double calculateDistance(double lat1, double lng1, double lat2, double lng2) {
  const double R = 6371; // نصف قطر الأرض بالكيلومتر
  final double dLat = (lat2 - lat1) * (3.141592653589793 / 180);
  final double dLng = (lng2 - lng1) * (3.141592653589793 / 180);
  final double a =
      (sin(dLat / 2) * sin(dLat / 2)) +
      (cos(lat1 * (3.141592653589793 / 180)) *
          cos(lat2 * (3.141592653589793 / 180)) *
          sin(dLng / 2) *
          sin(dLng / 2));
  final double c = 2 * atan2(sqrt(a), sqrt(1 - a));
  return R * c;
}

// إعدادات ImageKit
class ImageKitConfig {
  static const String publicKey = 'public_DdZaQNVPnIkcdTeeu+GlqFVn1hM=';
  static const String privateKey = 'private_XVb2nRDWt1k6eOf1UB306WjwIoY=';
  static const String uploadUrl =
      'https://upload.imagekit.io/api/v1/files/upload';
  static const String folder = '/stores_logos';
}

// ================== صفحة إنشاء الحساب ==================
class AddStorePage extends StatefulWidget {
  const AddStorePage({super.key});

  @override
  AddStorePageState createState() => AddStorePageState();
}

class AddStorePageState extends State<AddStorePage> {
  final storeNameController = TextEditingController();
  final addressController = TextEditingController();
  final storeRegionController = TextEditingController();
  final phoneController = TextEditingController();
  final passwordController = TextEditingController();

  XFile? _logoXFile; // استخدام XFile لضمان التوافق التام مع الويب والموبايل
  String? _uploadedLogoUrl;
  LatLng? _selectedLocation;
  bool _isProcessing = false;
  bool _isUploadingLogo = false;

  @override
  void dispose() {
    storeNameController.dispose();
    addressController.dispose();
    storeRegionController.dispose();
    phoneController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  // ================== اختيار ورفع اللوجو ==================
  Future<void> _pickLogo() async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
    );
    if (pickedFile == null) return;

    setState(() {
      _logoXFile = pickedFile;
      _uploadedLogoUrl = null;
    });

    await _uploadLogo(pickedFile);
  }

  Future<void> _uploadLogo(XFile xFile) async {
    setState(() => _isUploadingLogo = true);

    try {
      final bytes = await xFile.readAsBytes();
      final base64Str = base64Encode(bytes);
      final fileName = 'logo_${DateTime.now().millisecondsSinceEpoch}.jpg';

      final response = await http.post(
        Uri.parse(ImageKitConfig.uploadUrl),
        headers: {
          'Authorization':
              'Basic ${base64Encode(utf8.encode('${ImageKitConfig.privateKey}:'))}',
        },
        body: {
          'file': base64Str,
          'fileName': fileName,
          'folder': ImageKitConfig.folder,
        },
      );

      final data = json.decode(response.body);

      if (response.statusCode == 200) {
        setState(() => _uploadedLogoUrl = data['url']);
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('✅ تم رفع اللوجو بنجاح!')));
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('❌ فشل رفع الصورة: ${response.body}')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('❌ حدث خطأ أثناء رفع الصورة: $e')));
    } finally {
      setState(() => _isUploadingLogo = false);
    }
  }

  // ================== تحديد الموقع ==================
  Future<void> _pickLocation() async {
    setState(() => _isProcessing = true);
    LocationPermission permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      setState(() => _isProcessing = false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم رفض صلاحية الوصول للموقع.')),
      );
      return;
    }

    LatLng tempLocation = const LatLng(centerLat, centerLng);
    try {
      Position? pos = await Geolocator.getLastKnownPosition();
      pos ??= await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      tempLocation = LatLng(pos.latitude, pos.longitude);
    } catch (_) {}
    setState(() => _isProcessing = false);

    if (!mounted) return;
    final selectedPoint = await showDialog<LatLng>(
      context: context,
      builder: (context) {
        LatLng? selectedPoint;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text(
                'تحديد موقع المحل',
                style: TextStyle(color: BngezTheme.primaryNavy),
              ),
              content: SingleChildScrollView(
                child: SizedBox(
                  width: double.maxFinite,
                  height: 300,
                  child: FlutterMap(
                    options: MapOptions(
                      initialCenter: _selectedLocation ?? tempLocation,
                      initialZoom: 13.0,
                      onTap: (tapPosition, point) {
                        setDialogState(() => selectedPoint = point);
                      },
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.app.store',
                      ),
                      if (selectedPoint != null)
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: selectedPoint!,
                              width: 40,
                              height: 40,
                              child: const Icon(
                                Icons.location_pin,
                                color: BngezTheme.accentOrange,
                                size: 40,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    if (selectedPoint != null) {
                      Navigator.pop(context, selectedPoint);
                    } else {
                      Navigator.pop(context);
                    }
                  },
                  child: const Text(
                    'تأكيد',
                    style: TextStyle(color: BngezTheme.accentOrange),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    if (selectedPoint != null) {
      setState(() {
        _selectedLocation = selectedPoint;
      });
    }
  }

  // ================== إنشاء الحساب ==================
  Future<void> _createAccount() async {
    final storeName = storeNameController.text.trim();
    final address = addressController.text.trim();
    final storeRegion = storeRegionController.text.trim();
    final phone = phoneController.text.trim();
    final password = passwordController.text.trim();

    if (storeName.isEmpty ||
        address.isEmpty ||
        storeRegion.isEmpty ||
        phone.isEmpty ||
        password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('❌ الرجاء إدخال كل البيانات المطلوبة')),
      );
      return;
    }
    if (_selectedLocation == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('❌ الرجاء تحديد موقع المحل على الخريطة')),
      );
      return;
    }
    if (_uploadedLogoUrl == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('❌ الرجاء اختيار لوجو المحل والانتظار حتى يتم رفعه'),
        ),
      );
      return;
    }

    setState(() => _isProcessing = true);

    try {
      final existingPhone = await FirebaseFirestore.instance
          .collection('stores')
          .where('phone', isEqualTo: phone)
          .limit(1)
          .get();
      if (existingPhone.docs.isNotEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('❌ رقم التليفون هذا مستخدم بالفعل')),
        );
        setState(() => _isProcessing = false);
        return;
      }

      await FirebaseFirestore.instance.collection('stores').add({
        'storeName': storeName,
        'address': address,
        'storeRegion': storeRegion,
        'phone': phone,
        'password': password,
        'logoUrl': _uploadedLogoUrl,
        'location': {
          'lat': _selectedLocation!.latitude,
          'lng': _selectedLocation!.longitude,
        },
        'averageRating': 0.0,
        'ratingsCount': 0,
        'totalRating': 0.0,
        'isOpen': true,
        'profitPercentage': 0.0,
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✅ تم إضافة المحل بنجاح! جاهز لإضافة محل جديد.'),
        ),
      );

      storeNameController.clear();
      addressController.clear();
      storeRegionController.clear();
      phoneController.clear();
      passwordController.clear();

      setState(() {
        _logoXFile = null;
        _uploadedLogoUrl = null;
        _selectedLocation = null;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('❌ حدث خطأ أثناء إنشاء الحساب: $e')),
      );
    } finally {
      setState(() => _isProcessing = false);
    }
  }

  Widget _buildTextField(
    TextEditingController controller,
    String label,
    IconData icon, {
    bool obscureText = false,
  }) {
    return Card(
      elevation: 2,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: TextField(
          controller: controller,
          obscureText: obscureText,
          decoration: InputDecoration(
            border: InputBorder.none,
            labelText: label,
            prefixIcon: Icon(icon, color: BngezTheme.primaryNavy),
            labelStyle: const TextStyle(color: Colors.grey),
            focusedBorder: const UnderlineInputBorder(
              borderSide: BorderSide(color: BngezTheme.accentOrange),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              BngezTheme.primaryNavy, // كحلي غامق متناسق مع هوية بنجز
              BngezTheme.backgroundLight,
            ],
            stops: [0.0, 0.3],
          ),
        ),
        child: Column(
          children: [
            SafeArea(
              child: SizedBox(
                height: kToolbarHeight,
                child: AppBar(
                  title: const Text(
                    'إنشاء محل جديد',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  centerTitle: true,
                  iconTheme: const IconThemeData(color: Colors.white),
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight:
                        MediaQuery.of(context).size.height -
                        kToolbarHeight -
                        40,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildTextField(
                        storeNameController,
                        'اسم المحل',
                        Icons.store,
                      ),
                      _buildTextField(
                        addressController,
                        'العنوان',
                        Icons.location_on,
                      ),
                      _buildTextField(
                        storeRegionController,
                        'المنطقة',
                        Icons.map,
                      ),
                      _buildTextField(
                        phoneController,
                        'رقم التليفون',
                        Icons.phone,
                      ),
                      _buildTextField(
                        passwordController,
                        'كلمة السر',
                        Icons.lock,
                        obscureText: true,
                      ),
                      const SizedBox(height: 10),

                      // 🖼️ حقل لوجو المحل
                      Card(
                        elevation: 2,
                        margin: const EdgeInsets.symmetric(vertical: 6),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'لوجو المحل (صورة)',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: BngezTheme.primaryNavy,
                                ),
                              ),
                              const Divider(),
                              if (_logoXFile != null)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8.0),
                                  child: Row(
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: FutureBuilder<Uint8List>(
                                          future: _logoXFile!.readAsBytes(),
                                          builder: (context, snapshot) {
                                            if (snapshot.connectionState ==
                                                    ConnectionState.done &&
                                                snapshot.hasData) {
                                              return Image.memory(
                                                snapshot.data!,
                                                fit: BoxFit.cover,
                                                width: 80,
                                                height: 80,
                                              );
                                            }
                                            return const SizedBox(
                                              width: 80,
                                              height: 80,
                                              child: Center(
                                                child:
                                                    CircularProgressIndicator(
                                                      color: BngezTheme
                                                          .accentOrange,
                                                    ),
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          _isUploadingLogo
                                              ? '⏳ جاري الرفع...'
                                              : (_uploadedLogoUrl != null
                                                    ? '✅ تم الرفع بنجاح'
                                                    : '❌ فشل الرفع'),
                                          style: TextStyle(
                                            color: _isUploadingLogo
                                                ? BngezTheme.accentOrange
                                                : (_uploadedLogoUrl != null
                                                      ? Colors.green
                                                      : Colors.red),
                                            fontWeight: FontWeight.bold,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              Row(
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: _pickLogo,
                                    icon: const Icon(
                                      Icons.image,
                                      color: BngezTheme.primaryNavy,
                                    ),
                                    label: Text(
                                      _isUploadingLogo
                                          ? 'جاري الرفع...'
                                          : 'اختيار اللوجو',
                                      style: const TextStyle(
                                        color: BngezTheme.primaryNavy,
                                      ),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      side: const BorderSide(
                                        color: BngezTheme.primaryNavy,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),

                      // 📍 حقل تحديد الموقع
                      Card(
                        elevation: 2,
                        margin: const EdgeInsets.symmetric(vertical: 6),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'موقع المحل',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: BngezTheme.primaryNavy,
                                ),
                              ),
                              const Divider(),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      _selectedLocation == null
                                          ? '❌ لم يتم تحديد الموقع'
                                          : '✅ تم التحديد: ${_selectedLocation!.latitude.toStringAsFixed(3)}, ${_selectedLocation!.longitude.toStringAsFixed(3)}',
                                      style: TextStyle(
                                        color: _selectedLocation == null
                                            ? Colors.red
                                            : Colors.green,
                                        fontWeight: FontWeight.bold,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _pickLocation,
                                    icon: Icon(
                                      _selectedLocation == null
                                          ? Icons.map_outlined
                                          : Icons.edit_location_alt,
                                      color: BngezTheme.primaryNavy,
                                    ),
                                    label: Text(
                                      _selectedLocation == null
                                          ? 'تحديد'
                                          : 'تغيير',
                                      style: const TextStyle(
                                        color: BngezTheme.primaryNavy,
                                      ),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      side: const BorderSide(
                                        color: BngezTheme.primaryNavy,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 30),
                      _isProcessing
                          ? const Center(
                              child: CircularProgressIndicator(
                                color: BngezTheme.accentOrange,
                              ),
                            )
                          : ElevatedButton(
                              onPressed: _createAccount,
                              style: ElevatedButton.styleFrom(
                                minimumSize: const Size.fromHeight(50),
                                backgroundColor: BngezTheme.accentOrange,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(15),
                                ),
                                foregroundColor: Colors.white,
                                elevation: 3,
                              ),
                              child: const Text(
                                'إضافة المحل',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
