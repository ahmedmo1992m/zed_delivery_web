// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart'; // لإجراء المكالمات
import 'package:file_picker/file_picker.dart'; // لاختيار ملفات الإكسل
import 'package:excel/excel.dart' as excel_lib; // لقراءة ملفات الإكسل
import 'dart:convert';
import 'add_store_page.dart';
import 'dart:typed_data';

// 🎨 الألوان الموحدة لهوية بنجز بناءً على الشعار
class BngezTheme {
  static const Color primaryNavy = Color(0xFF0F172A); // كحلي غامق
  static const Color accentOrange = Color(0xFFFF6600); // برتقالي حيوي
  static const Color backgroundLight = Color(0xFFF8FAFC); // خلفية فاتحة
}

class SuperAdminManageStoresPage extends StatefulWidget {
  const SuperAdminManageStoresPage({super.key});

  @override
  State<SuperAdminManageStoresPage> createState() =>
      _SuperAdminManageStoresPageState();
}

class _SuperAdminManageStoresPageState
    extends State<SuperAdminManageStoresPage> {
  final TextEditingController _searchController =
      TextEditingController(); // متحكم لخانة البحث
  String _searchQuery = ''; // لتخزين نص البحث

  @override
  void initState() {
    super.initState();
    _searchController.addListener(
      _onSearchChanged,
    ); // الاستماع لتغييرات خانة البحث
  }

  @override
  void dispose() {
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    setState(() {
      _searchQuery = _searchController.text
          .toLowerCase(); // تحويل النص لحروف صغيرة للبحث غير الحساس لحالة الأحرف
    });
  }

  /// دالة لفتح تطبيق الاتصال
  Future<void> _launchPhone(String phoneNumber) async {
    final Uri phoneCall = Uri.parse('tel:$phoneNumber');
    final messenger = ScaffoldMessenger.of(context);
    if (await canLaunchUrl(phoneCall)) {
      await launchUrl(phoneCall);
    } else {
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('تعذر الاتصال بالرقم.')),
      );
    }
  }

  // 📥 دالة استيراد ملف الإكسل ورفع الأصناف بمرونة تامة لـ store_items
  Future<void> _importStoreItemsFromExcel(
    String storeId,
    String storeName,
  ) async {
    try {
      // 1. فتح مستعرض الملفات لاختيار ملف الإكسل
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx', 'xls', 'csv'],
        withData: true,
      );

      if (result == null || result.files.single.bytes == null) {
        return; // المستخدم لم يختار ملفاً
      }

      if (!mounted) return;
      // إظهار مؤشر التحميل
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(
          child: CircularProgressIndicator(color: BngezTheme.accentOrange),
        ),
      );

      Uint8List bytes = result.files.single.bytes!;
      excel_lib.Excel? excelFile;
      try {
        excelFile = excel_lib.Excel.decodeBytes(bytes);
      } catch (e) {
        Navigator.pop(context); // إغلاق مؤشر التحميل
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تنسيق ملف الإكسل تالف. جرب حفظه بصيغة CSV. ($e)'),
          ),
        );
        return;
      }

      List<Map<String, dynamic>> parsedItems = [];

      // قراءة الصفوف والأعمدة من أول شيت في الملف
      for (var table in excelFile.tables.keys) {
        var sheet = excelFile.tables[table];
        if (sheet == null || sheet.rows.isEmpty) continue;

        // قراءة العناوين (Headers) من الصف الأول
        List<String> headers = [];
        var headerRow = sheet.rows.first;
        for (var cell in headerRow) {
          headers.add(cell?.value?.toString().trim().toLowerCase() ?? '');
        }

        // قراءة البيانات من الصف الثاني فصاعداً
        for (int i = 1; i < sheet.rows.length; i++) {
          var row = sheet.rows[i];
          if (row.isEmpty) continue;

          Map<String, dynamic> rowData = {};
          for (int j = 0; j < headers.length && j < row.length; j++) {
            String header = headers[j];
            var val = row[j]?.value;
            if (val != null) {
              rowData[header] = val.toString().trim();
            }
          }

          // تخطي الأسطر الفارغة التي لا تحتوي على اسم صنف
          String itemName =
              rowData['name'] ??
              rowData['اسم الصنف'] ??
              rowData['المنتج'] ??
              rowData['item'] ??
              '';

          if (itemName.isEmpty) continue;

          // استخراج السعر بمرونة
          String priceStr =
              rowData['price'] ??
              rowData['السعر'] ??
              rowData['سعر البيع'] ??
              '0';
          double price =
              double.tryParse(priceStr.replaceAll(RegExp(r'[^0-9.]'), '')) ??
              0.0;
          // استخراج الوصف (اختياري)
          String? description =
              rowData['description'] ??
              rowData['الوصف'] ??
              rowData['المواصفات'] ??
              rowData['التفاصيل'];

          // استخراج رابط الصورة بمرونة
          String? imageUrl =
              rowData['image'] ?? rowData['صورة'] ?? rowData['رابط الصورة'];

          // استخراج القسم (Category ID)
          String categoryId =
              rowData['category_id'] ??
              rowData['category'] ??
              rowData['القسم'] ??
              rowData['التصنيف'] ??
              'market';

          // استخراج الأحجام بمرونة
          List<Map<String, dynamic>> sizesList = [];
          String? sizesStr = rowData['sizes'] ?? rowData['الأحجام'];
          if (sizesStr != null && sizesStr.isNotEmpty) {
            try {
              if (sizesStr.startsWith('[')) {
                List decoded = jsonDecode(sizesStr);
                for (var s in decoded) {
                  sizesList.add({
                    'name': s['name']?.toString() ?? '',
                    'price': s['price']?.toString() ?? '0',
                  });
                }
              } else {
                var parts = sizesStr.split(',');
                for (var p in parts) {
                  var sub = p.split(':');
                  sizesList.add({
                    'name': sub[0].trim(),
                    'price': sub.length > 1 ? sub[1].trim() : price.toString(),
                  });
                }
              }
            } catch (_) {}
          }

          // استخراج الإضافات بمرونة (Addons)
          List<Map<String, dynamic>> addonsList = [];
          String? addonsStr = rowData['addons'] ?? rowData['الإضافات'];
          if (addonsStr != null && addonsStr.isNotEmpty) {
            try {
              if (addonsStr.startsWith('[')) {
                // لو مكتوبة بصيغة JSON مباشرة
                List decoded = jsonDecode(addonsStr);
                for (var a in decoded) {
                  addonsList.add({
                    'name': a['name']?.toString() ?? '',
                    'price':
                        double.tryParse(a['price']?.toString() ?? '0') ?? 0.0,
                  });
                }
              } else {
                // لو مكتوبة بالطريقة العادية مثل: "خليها فريش:30, صوص حار:10"
                var parts = addonsStr.split(',');
                for (var p in parts) {
                  var sub = p.split(':');
                  String addonName = sub[0].trim();
                  double addonPrice = sub.length > 1
                      ? (double.tryParse(sub[1].trim()) ?? 0.0)
                      : 0.0;
                  if (addonName.isNotEmpty) {
                    addonsList.add({'name': addonName, 'price': addonPrice});
                  }
                }
              }
            } catch (_) {}
          }

          // بناء هيكل الصنف المطابق تماماً لـ Firestore
          Map<String, dynamic> itemDocData = {
            'name': itemName,
            'price': price,
            'store_id': storeId,
            'category_id': categoryId,
            'available': true,
            'sort_order': parsedItems.length,
            'created_at': FieldValue.serverTimestamp(),
          };

          if (imageUrl != null && imageUrl.isNotEmpty) {
            itemDocData['image'] = imageUrl;
          }
          if (description != null && description.isNotEmpty) {
            itemDocData['description'] = description;
          }
          if (sizesList.isNotEmpty) {
            itemDocData['sizes'] = sizesList;
          }
          if (addonsList.isNotEmpty) {
            itemDocData['addons'] = addonsList;
          }

          parsedItems.add(itemDocData);
        }
        break; // قراءة أول شيت فقط
      }

      if (!mounted) return;
      // إغلاق مؤشر التحميل
      Navigator.pop(context);

      if (parsedItems.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('لم يتم العثور على أصناف صالحة في الملف.'),
          ),
        );
        return;
      }

      // جلب الأصناف الحالية للمحل من فايرستور أولاً لنتمكن من مقارنتها وتحديثها
      var existingSnapshot = await FirebaseFirestore.instance
          .collection('store_items')
          .where('store_id', isEqualTo: storeId)
          .get();

      // خريطة لتخزين اسم الصنف ومعرّفه (ID) لتحديثه بدل تكراره
      Map<String, String> existingItemsMap = {};
      for (var doc in existingSnapshot.docs) {
        String name = doc.data()['name']?.toString().trim() ?? '';
        if (name.isNotEmpty) {
          existingItemsMap[name] = doc.id;
        }
      }

      WriteBatch batch = FirebaseFirestore.instance.batch();
      int updatedCount = 0;
      int addedCount = 0;

      for (var item in parsedItems) {
        String itemName = item['name'].toString().trim();

        if (existingItemsMap.containsKey(itemName)) {
          // الصنف موجود مسبقاً -> نقوم بتحديثه (Upgrade)
          String docId = existingItemsMap[itemName]!;
          DocumentReference docRef = FirebaseFirestore.instance
              .collection('store_items')
              .doc(docId);

          // نحدث الأسعار، الوصف، والصورة والأحجام
          batch.update(docRef, {
            'price': item['price'],
            'description': item['description'] ?? '',
            if (item.containsKey('image')) 'image': item['image'],
            if (item.containsKey('sizes')) 'sizes': item['sizes'],
            if (item.containsKey('addons')) 'addons': item['addons'],
          });
          updatedCount++;
        } else {
          // صنف جديد كلياً -> نقوم بإضافته
          DocumentReference docRef = FirebaseFirestore.instance
              .collection('store_items')
              .doc();
          batch.set(docRef, item);
          addedCount++;
        }
      }

      // تنفيذ عملية الحفظ دفعة واحدة (مرّة واحدة فقط)
      await batch.commit();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم بنجاح: تم تحديث $updatedCount صنف، وإضافة $addedCount صنف جديد لمحل: $storeName',
          ),
        ),
      );
    } catch (e) {
      if (mounted && Navigator.canPop(context)) {
        Navigator.pop(context);
      } // إغلاق اللودينج لو حصل خطأ
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('خطأ أثناء قراءة أو رفع الملف: $e')),
      );
    }
  }

  // 📍 تعديل بيانات محل
  void _showEditStoreDialog(DocumentSnapshot storeDoc) {
    String storeId = storeDoc.id;
    Map<String, dynamic> storeData = storeDoc.data() as Map<String, dynamic>;

    final TextEditingController storeNameCtrl = TextEditingController(
      text: storeData['storeName'],
    );
    final TextEditingController addressCtrl = TextEditingController(
      text: storeData['address'],
    );
    final TextEditingController phoneCtrl = TextEditingController(
      text: storeData['phone'],
    );
    final TextEditingController passwordCtrl = TextEditingController(text: '');
    final TextEditingController storeRegionCtrl = TextEditingController(
      text: storeData['storeRegion'] ?? '',
    );

    bool isStoreOpen = storeData['isOpen'] ?? true;

    final TextEditingController profitPercentageCtrl = TextEditingController(
      text: (storeData['profitPercentage'] ?? 1.0).toString(),
    );

    TimeOfDay parseTime(String? timeStr, TimeOfDay defaultTime) {
      if (timeStr == null || !timeStr.contains(':')) return defaultTime;
      final parts = timeStr.split(':');
      return TimeOfDay(
        hour: int.tryParse(parts[0]) ?? defaultTime.hour,
        minute: int.tryParse(parts[1]) ?? defaultTime.minute,
      );
    }

    TimeOfDay openTime = parseTime(
      storeData['openTime'],
      const TimeOfDay(hour: 9, minute: 0),
    );
    TimeOfDay closeTime = parseTime(
      storeData['closeTime'],
      const TimeOfDay(hour: 23, minute: 0),
    );

    showDialog(
      context: context,
      builder: (context) {
        bool currentIsOpen = isStoreOpen;

        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: const Text(
                'تعديل بيانات المحل',
                style: TextStyle(
                  color: BngezTheme.primaryNavy,
                  fontWeight: FontWeight.bold,
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Store ID: $storeId',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.grey,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: storeNameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'اسم المحل',
                        focusedBorder: UnderlineInputBorder(
                          borderSide: BorderSide(
                            color: BngezTheme.accentOrange,
                          ),
                        ),
                      ),
                    ),
                    TextField(
                      controller: addressCtrl,
                      decoration: const InputDecoration(
                        labelText: 'عنوان المحل',
                        focusedBorder: UnderlineInputBorder(
                          borderSide: BorderSide(
                            color: BngezTheme.accentOrange,
                          ),
                        ),
                      ),
                    ),
                    TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'رقم التليفون',
                        focusedBorder: UnderlineInputBorder(
                          borderSide: BorderSide(
                            color: BngezTheme.accentOrange,
                          ),
                        ),
                      ),
                    ),
                    TextField(
                      controller: passwordCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'كلمة المرور (اتركها فارغة لعدم التغيير)',
                        focusedBorder: UnderlineInputBorder(
                          borderSide: BorderSide(
                            color: BngezTheme.accentOrange,
                          ),
                        ),
                      ),
                    ),
                    TextField(
                      controller: storeRegionCtrl,
                      decoration: const InputDecoration(
                        labelText: 'المنطقة (Store Region)',
                        focusedBorder: UnderlineInputBorder(
                          borderSide: BorderSide(
                            color: BngezTheme.accentOrange,
                          ),
                        ),
                      ),
                    ),
                    TextField(
                      controller: profitPercentageCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'نسبة ربح التطبيق (%)',
                        suffixText: '%',
                        focusedBorder: UnderlineInputBorder(
                          borderSide: BorderSide(
                            color: BngezTheme.accentOrange,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 15),
                    const Text(
                      'مواعيد العمل:',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: BngezTheme.primaryNavy,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: BngezTheme.primaryNavy,
                              side: const BorderSide(
                                color: BngezTheme.accentOrange,
                              ),
                            ),
                            icon: const Icon(
                              Icons.access_time,
                              color: BngezTheme.accentOrange,
                            ),
                            label: Text('فتح: ${openTime.format(context)}'),
                            onPressed: () async {
                              final picked = await showTimePicker(
                                context: context,
                                initialTime: openTime,
                              );
                              if (picked != null) {
                                setState(() => openTime = picked);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: BngezTheme.primaryNavy,
                              side: const BorderSide(
                                color: BngezTheme.accentOrange,
                              ),
                            ),
                            icon: const Icon(
                              Icons.access_time_filled,
                              color: BngezTheme.accentOrange,
                            ),
                            label: Text('غلق: ${closeTime.format(context)}'),
                            onPressed: () async {
                              final picked = await showTimePicker(
                                context: context,
                                initialTime: closeTime,
                              );
                              if (picked != null) {
                                setState(() => closeTime = picked);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 15),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'حالة المحل (مفتوح/مغلق):',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: BngezTheme.primaryNavy,
                          ),
                        ),
                        Switch(
                          value: currentIsOpen,
                          onChanged: (newValue) {
                            setState(() {
                              currentIsOpen = newValue;
                            });
                          },
                          activeThumbColor: BngezTheme.accentOrange,
                          inactiveTrackColor: Colors.red.shade200,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text(
                    'إلغاء',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: BngezTheme.accentOrange,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () async {
                    try {
                      double? profit = double.tryParse(
                        profitPercentageCtrl.text.trim(),
                      );

                      if (profit == null) {
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('الرجاء إدخال نسبة ربح صحيحة'),
                          ),
                        );
                        return;
                      }

                      String openTimeStr =
                          '${openTime.hour.toString().padLeft(2, '0')}:${openTime.minute.toString().padLeft(2, '0')}';
                      String closeTimeStr =
                          '${closeTime.hour.toString().padLeft(2, '0')}:${closeTime.minute.toString().padLeft(2, '0')}';

                      Map<String, dynamic> updates = {
                        'storeName': storeNameCtrl.text.trim(),
                        'address': addressCtrl.text.trim(),
                        'phone': phoneCtrl.text.trim(),
                        'storeRegion': storeRegionCtrl.text.trim(),
                        'isOpen': currentIsOpen,
                        'profitPercentage': profit,
                        'openTime': openTimeStr,
                        'closeTime': closeTimeStr,
                      };

                      if (passwordCtrl.text.trim().isNotEmpty) {
                        updates['password'] = passwordCtrl.text.trim();
                      }

                      await FirebaseFirestore.instance
                          .collection('stores')
                          .doc(storeId)
                          .update(updates);

                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('تم تعديل المحل بنجاح.')),
                      );
                      Navigator.pop(context);
                    } catch (e) {
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('خطأ في التعديل: $e')),
                      );
                    }
                  },
                  child: const Text(
                    'تعديل',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // 📍 تأكيد حذف المحل
  void _confirmDeleteStore(String storeId) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text(
            'تأكيد الحذف',
            style: TextStyle(
              color: BngezTheme.primaryNavy,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Text('هل أنت متأكد من حذف المحل ($storeId)؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              onPressed: () {
                _deleteStore(storeId);
                Navigator.pop(context);
              },
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('حذف', style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );
  }

  Future<void> _deleteStore(String storeId) async {
    try {
      await FirebaseFirestore.instance
          .collection('stores')
          .doc(storeId)
          .delete();

      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تم حذف المحل بنجاح.')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('خطأ في الحذف: $e')));
    }
  }

  void _showFullStoreDetailsDialog(DocumentSnapshot storeDoc) {
    String storeId = storeDoc.id;
    Map<String, dynamic> storeData = storeDoc.data() as Map<String, dynamic>;

    String storeName = storeData['storeName'] ?? 'غير معروف';
    String storeAddress = storeData['address'] ?? 'غير محدد';
    String storePhone = storeData['phone'] ?? 'غير محدد';
    String password = storeData['password'] ?? 'غير متوفر';
    String storeRegion = storeData['storeRegion'] ?? 'غير محددة';
    String openTime = storeData['openTime'] ?? 'غير محدد';
    String closeTime = storeData['closeTime'] ?? 'غير محدد';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'تفاصيل المحل: $storeName',
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: BngezTheme.primaryNavy,
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('معرف المحل (ID): $storeId'),
              const SizedBox(height: 4),
              Text('اسم المحل: $storeName'),
              const SizedBox(height: 4),
              Text('عنوان المحل: $storeAddress'),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(child: Text('رقم الهاتف: $storePhone')),
                  if (storePhone != 'غير محدد' && storePhone.isNotEmpty)
                    IconButton(
                      icon: const Icon(
                        Icons.phone,
                        color: BngezTheme.accentOrange,
                      ),
                      onPressed: () => _launchPhone(storePhone),
                      tooltip: 'الاتصال بالمحل',
                    ),
                ],
              ),
              Text('كلمة المرور: $password'),
              const SizedBox(height: 4),
              Text('المنطقة (Store Region): $storeRegion'),
              const Divider(),
              Text('⏰ موعد الفتح: $openTime'),
              const SizedBox(height: 4),
              Text('🔒 موعد الإغلاق: $closeTime'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'إغلاق',
              style: TextStyle(
                color: BngezTheme.accentOrange,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BngezTheme.backgroundLight,
      appBar: AppBar(
        title: const Text(
          'إدارة المحلات',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: BngezTheme.primaryNavy,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(
              Icons.add_location_alt_outlined,
              color: Colors.white,
            ),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const AddStorePage()),
              );
            },
            tooltip: 'إضافة محل جديد',
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(kToolbarHeight + 10),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 16.0,
              vertical: 8.0,
            ),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'ابحث باسم المحل...',
                hintStyle: TextStyle(
                  color: Colors.white.withAlpha((0.7 * 255).round()),
                ),
                prefixIcon: const Icon(
                  Icons.search,
                  color: BngezTheme.accentOrange,
                ),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, color: Colors.white),
                        onPressed: () {
                          _searchController.clear();
                          _onSearchChanged();
                        },
                      )
                    : null,
                filled: true,
                fillColor: const Color(0xFF1E293B),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30.0),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 10.0),
              ),
              style: const TextStyle(color: Colors.white),
              cursorColor: BngezTheme.accentOrange,
            ),
          ),
        ),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance.collection('stores').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: BngezTheme.accentOrange),
            );
          }
          if (snapshot.hasError) {
            return Center(child: Text('خطأ: ${snapshot.error}'));
          }
          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const Center(child: Text('لا توجد محلات مسجلة.'));
          }

          List<QueryDocumentSnapshot> allStoresDocs = snapshot.data!.docs;
          List<QueryDocumentSnapshot> filteredStores = [];

          for (var storeDoc in allStoresDocs) {
            Map<String, dynamic> storeData =
                storeDoc.data() as Map<String, dynamic>;
            String storeNameLower = (storeData['storeName'] ?? '')
                .toString()
                .toLowerCase();
            String storeIdLower = storeDoc.id.toLowerCase();

            bool matchesSearch = true;
            if (_searchQuery.isNotEmpty) {
              matchesSearch =
                  storeNameLower.contains(_searchQuery) ||
                  storeIdLower.contains(_searchQuery);
            }

            if (matchesSearch) {
              filteredStores.add(storeDoc);
            }
          }

          if (_searchQuery.isNotEmpty) {
            filteredStores.sort((a, b) {
              String nameA = (a['storeName'] ?? '').toString().toLowerCase();
              String idA = a.id.toLowerCase();

              String nameB = (b['storeName'] ?? '').toString().toLowerCase();
              String idB = b.id.toLowerCase();

              bool aStarts =
                  nameA.startsWith(_searchQuery) ||
                  idA.startsWith(_searchQuery);
              bool bStarts =
                  nameB.startsWith(_searchQuery) ||
                  idB.startsWith(_searchQuery);

              if (aStarts && !bStarts) return -1;
              if (!aStarts && bStarts) return 1;

              bool aContains =
                  nameA.contains(_searchQuery) || idA.contains(_searchQuery);
              bool bContains =
                  nameB.contains(_searchQuery) || idB.contains(_searchQuery);

              if (aContains && !bContains) return -1;
              if (!aContains && bContains) return 1;

              return nameA.compareTo(nameB);
            });
          }

          if (filteredStores.isEmpty) {
            return const Center(child: Text('لا توجد محلات مطابقة للبحث.'));
          }

          return ListView.builder(
            padding: const EdgeInsets.all(12.0),
            itemCount: filteredStores.length,
            itemBuilder: (context, index) {
              var storeDoc = filteredStores[index];
              String storeId = storeDoc.id;
              String storeName = storeDoc['storeName'] ?? 'غير معروف';
              String storeAddress = storeDoc['address'] ?? 'غير محدد';
              String storePhone = storeDoc['phone'] ?? 'غير محدد';
              String storeRegion = storeDoc['storeRegion'] ?? 'غير محددة';

              return Card(
                margin: const EdgeInsets.symmetric(vertical: 8.0),
                elevation: 3,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(15),
                  onTap: () => _showFullStoreDetailsDialog(storeDoc),
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.storefront_rounded,
                              color: BngezTheme.accentOrange,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '$storeName ($storeId)',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                  color: BngezTheme.primaryNavy,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text('العنوان: $storeAddress'),
                        Text('المنطقة: $storeRegion'),
                        Row(
                          children: [
                            Expanded(child: Text('رقم الهاتف: $storePhone')),
                            if (storePhone != 'غير محدد' &&
                                storePhone.isNotEmpty)
                              IconButton(
                                icon: const Icon(
                                  Icons.phone,
                                  color: BngezTheme.accentOrange,
                                ),
                                onPressed: () => _launchPhone(storePhone),
                                tooltip: 'الاتصال بالمحل',
                              ),
                          ],
                        ),
                        const Divider(),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            // 📥 زرار استيراد ملف الإكسل الخاص بالمحل
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: BngezTheme.accentOrange,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                              ),
                              icon: const Icon(
                                Icons.upload_file,
                                color: Colors.white,
                                size: 18,
                              ),
                              label: const Text(
                                'استيراد أصناف الإكسل',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                ),
                              ),
                              onPressed: () => _importStoreItemsFromExcel(
                                storeId,
                                storeName,
                              ),
                            ),
                            Row(
                              children: [
                                IconButton(
                                  icon: const Icon(
                                    Icons.edit,
                                    color: BngezTheme.primaryNavy,
                                  ),
                                  onPressed: () =>
                                      _showEditStoreDialog(storeDoc),
                                  tooltip: 'تعديل المحل',
                                ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.delete,
                                    color: Colors.red,
                                  ),
                                  onPressed: () => _confirmDeleteStore(storeId),
                                  tooltip: 'حذف المحل',
                                ),
                              ],
                            ),
                          ],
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
    );
  }
}
