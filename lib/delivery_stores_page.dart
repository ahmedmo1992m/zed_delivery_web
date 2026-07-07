// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class ManagerStoresPage extends StatefulWidget {
  final String managerId;

  const ManagerStoresPage({super.key, required this.managerId});

  @override
  State<ManagerStoresPage> createState() => _ManagerStoresPageState();
}

class _ManagerStoresPageState extends State<ManagerStoresPage> {
  @override
  void initState() {
    super.initState();
  }

  void _showCompaniesDialog(String storeId) {
    // قائمة المتحكمات (احتفظ بها داخل الدالة)
    final List<Map<String, dynamic>> companyRows = [];
    bool isSaving = false;

    final collectionRef = FirebaseFirestore.instance
        .collection('pnges_stores')
        .doc(storeId)
        .collection('companies');

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return FutureBuilder<QuerySnapshot>(
            future: collectionRef.get(),
            builder: (context, snapshot) {
              // تحميل البيانات لأول مرة فقط
              if (snapshot.connectionState == ConnectionState.waiting &&
                  companyRows.isEmpty) {
                return const AlertDialog(
                  content: SizedBox(
                    height: 100,
                    child: Center(child: CircularProgressIndicator()),
                  ),
                );
              }

              if (companyRows.isEmpty && snapshot.hasData) {
                for (var doc in snapshot.data!.docs) {
                  companyRows.add({
                    'name': TextEditingController(text: doc['name']),
                    'manager_id': TextEditingController(
                      text: doc['manager_id'],
                    ),
                    'id': doc.id,
                  });
                }
              }

              return AlertDialog(
                title: const Text(
                  'إدارة الشركات التابعة',
                  textAlign: TextAlign.center,
                ),
                content: SizedBox(
                  width: double.maxFinite,
                  child: isSaving
                      ? const SizedBox(
                          height: 200,
                          child: Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                CircularProgressIndicator(),
                                SizedBox(height: 10),
                                Text("جاري الحفظ..."),
                              ],
                            ),
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          itemCount: companyRows.length,
                          separatorBuilder: (context, index) => const Divider(),
                          itemBuilder: (context, index) => Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: companyRows[index]['name'],
                                  decoration: const InputDecoration(
                                    labelText: 'اسم الشركة',
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: companyRows[index]['manager_id'],
                                  decoration: const InputDecoration(
                                    labelText: 'Manager ID',
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_forever,
                                  color: Colors.red,
                                ),
                                onPressed: () => setDialogState(
                                  () => companyRows.removeAt(index),
                                ),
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
                    label: const Text('إضافة'),
                    onPressed: () => setDialogState(
                      () => companyRows.add({
                        'name': TextEditingController(),
                        'manager_id': TextEditingController(),
                      }),
                    ),
                  ),
                  SizedBox(height: 12),

                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.teal,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: isSaving
                        ? null
                        : () async {
                            setDialogState(() => isSaving = true);
                            try {
                              WriteBatch batch = FirebaseFirestore.instance
                                  .batch();

                              // 1. حذف القديم (اختياري، أو يمكنك التعامل مع التعديل فقط)
                              // هنا نقوم بتحديث الكل بناءً على المصفوفة الحالية
                              for (var row in companyRows) {
                                var docRef = row.containsKey('id')
                                    ? collectionRef.doc(row['id'])
                                    : collectionRef.doc();
                                batch.set(docRef, {
                                  'name': row['name'].text.trim(),
                                  'manager_id': row['manager_id'].text.trim(),
                                });
                              }
                              await batch.commit();
                              if (mounted) Navigator.pop(context);
                            } catch (e) {
                              setDialogState(() => isSaving = false);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text("خطأ: $e")),
                              );
                            }
                          },
                    child: const Text('حفظ التعديلات'),
                  ),
                ],
              );
            },
          );
        },
      ),
    ).then((_) {
      for (var row in companyRows) {
        row['name'].dispose();
        row['manager_id'].dispose();
      }
    });
  }

  final List<Map<String, dynamic>> _fieldDefinitions = [
    {'key': 'storeName', 'label': 'اسم المحل', 'icon': Icons.store},
    {'key': 'address', 'label': 'عنوان المحل', 'icon': Icons.location_on},
    {'key': 'phone', 'label': 'رقم الهاتف', 'icon': Icons.phone},
    {
      'key': 'password',
      'label': 'كلمة السر',
      'icon': Icons.lock,
      'obscure': true,
    },
  ];

  final Map<String, TextEditingController> _controllers = {};
  @override
  void dispose() {
    for (var controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _initializeControllers(DocumentSnapshot? store) {
    _controllers.clear();
    for (var field in _fieldDefinitions) {
      String initialValue = store != null ? (store[field['key']] ?? '') : '';
      _controllers[field['key']] = TextEditingController(text: initialValue);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إدارة المحلات')),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('pnges_stores')
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final stores = snapshot.data!.docs;
          if (stores.isEmpty) {
            return const Center(child: Text('لا توجد محلات مضافة'));
          }

          return ListView.builder(
            itemCount: stores.length,
            itemBuilder: (context, index) {
              final store = stores[index];
              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                child: ListTile(
                  title: Text(store['storeName'] ?? 'بدون اسم'),
                  subtitle: Text(store['address'] ?? ''),
                  leading: const Icon(Icons.store, color: Colors.deepPurple),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.business,
                          color: Colors.orange,
                        ), // زر إضافة الشركات
                        onPressed: () => _showCompaniesDialog(store.id),
                      ),
                      IconButton(
                        icon: const Icon(Icons.edit, color: Colors.blue),
                        onPressed: () => _showStoreDialog(store: store),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.attach_money,
                          color: Colors.green,
                        ),
                        onPressed: () => _showShippingRatesDialog(store.id),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          _showStoreDialog();
        },
        label: const Text('إضافة محل'),
        icon: const Icon(Icons.add),
        backgroundColor: Colors.deepPurple,
        foregroundColor: Colors.white,
        elevation: 6,
      ),
    );
  }

  Future<void> _showStoreDialog({DocumentSnapshot? store}) async {
    _initializeControllers(store);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(store == null ? 'تسجيل محل جديد' : 'تعديل بيانات المحل'),
        content: SingleChildScrollView(
          child: Column(
            children: _fieldDefinitions
                .map(
                  (field) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: TextField(
                      controller: _controllers[field['key']],
                      obscureText: field['obscure'] ?? false,
                      decoration: InputDecoration(
                        labelText: field['label'],
                        prefixIcon: Icon(field['icon']),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          if (store != null)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              onPressed: () async {
                bool? confirm = await showDialog<bool>(
                  context: context,
                  builder: (_) => AlertDialog(
                    title: const Text('حذف المحل'),
                    content: const Text('هل أنت متأكد من حذف هذا المحل؟'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('إلغاء'),
                      ),
                      ElevatedButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('حذف'),
                      ),
                    ],
                  ),
                );

                if (confirm == true) {
                  await FirebaseFirestore.instance
                      .collection('pnges_stores')
                      .doc(store.id)
                      .delete();

                  if (mounted) {
                    Navigator.pop(context);
                  }
                }
              },
              child: const Text('حذف المحل'),
            ),
          ElevatedButton(
            onPressed: () async {
              Map<String, dynamic> dataToSave = {};
              for (var field in _fieldDefinitions) {
                dataToSave[field['key']] = _controllers[field['key']]!.text
                    .trim();
              }
              dataToSave['manager_id'] = '';
              dataToSave['isActive'] = true;

              await FirebaseFirestore.instance
                  .collection('pnges_stores')
                  .doc(store?.id ?? dataToSave['phone'])
                  .set(dataToSave, SetOptions(merge: true));
              if (mounted) Navigator.pop(context);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  void _showShippingRatesDialog(String storeId) {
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
}
