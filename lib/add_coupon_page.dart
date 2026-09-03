import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// تعريف ثابت لاسم مجموعة Firestore
const String _couponsCollection = 'coupons';

class AddCouponPage extends StatefulWidget {
  const AddCouponPage({super.key});

  @override
  State<AddCouponPage> createState() => _AddCouponPageState();
}

class _AddCouponPageState extends State<AddCouponPage> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController codeController = TextEditingController();
  final TextEditingController discountController = TextEditingController();
  final TextEditingController maxUsesController = TextEditingController();
  final TextEditingController minAmountController = TextEditingController();

  DateTime? expiryDate;
  bool loading = false;

  final CollectionReference couponsRef = FirebaseFirestore.instance.collection(
    _couponsCollection,
  );

  @override
  void dispose() {
    codeController.dispose();
    discountController.dispose();
    maxUsesController.dispose();
    minAmountController.dispose();
    super.dispose();
  }

  // دالة مساعدة لعرض رسائل للمستخدم (مثل الأخطاء أو النجاح)
  void _showMessage(String message, [Color? color]) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: color ?? Colors.green),
    );
  }

  // منطق إضافة الكوبون
  Future<void> addCoupon() async {
    // التأكد من صحة الحقول وتاريخ الانتهاء
    if (!_formKey.currentState!.validate() || expiryDate == null) {
      _showMessage('يرجى ملء جميع الحقول واختيار تاريخ الانتهاء.', Colors.red);
      return;
    }

    setState(() => loading = true);

    try {
      final couponCode = codeController.text.trim();
      final discount = double.tryParse(discountController.text) ?? 0.0;
      final maxUses = int.tryParse(maxUsesController.text) ?? 0;
      final minOrderAmount = double.tryParse(minAmountController.text) ?? 0.0;

      // التأكد الإضافي من أن التحويلات الرقمية كانت ناجحة وذات قيم منطقية (موجبة)
      if (couponCode.isEmpty ||
          discount <= 0 ||
          maxUses <= 0 ||
          minOrderAmount < 0) {
        _showMessage('يرجى إدخال قيم صحيحة وموجبة.', Colors.red);
        setState(() => loading = false);
        return;
      }

      await couponsRef.doc(couponCode).set({
        'discount': discount,
        'maxUses': maxUses,
        'expiry': Timestamp.fromDate(expiryDate!),
        'usedBy': [],
        'active': true,
        'minOrderAmount': minOrderAmount,
        'createdAt': FieldValue.serverTimestamp(), // إضافة طابع زمني للإنشاء
      });

      _showMessage('تمت إضافة الكوبون بنجاح!');

      // مسح الحقول بعد الإضافة الناجحة
      codeController.clear();
      discountController.clear();
      maxUsesController.clear();
      minAmountController.clear();
      expiryDate = null;
    } on FirebaseException catch (e) {
      // التعامل مع أخطاء Firestore
      _showMessage('حدث خطأ في قاعدة البيانات: ${e.message}', Colors.red);
    } catch (e) {
      // التعامل مع الأخطاء العامة الأخرى
      _showMessage('حدث خطأ غير متوقع: $e', Colors.red);
    } finally {
      setState(() => loading = false);
    }
  }

  // دالة تبديل حالة الكوبون (تفعيل/إلغاء تفعيل)
  Future<void> toggleCouponStatus(String docId, bool currentStatus) async {
    try {
      await couponsRef.doc(docId).update({'active': !currentStatus});
      _showMessage('تم تحديث حالة الكوبون.', Colors.blue);
    } on FirebaseException catch (e) {
      _showMessage('فشل تحديث الحالة: ${e.message}', Colors.red);
    }
  }

  // دالة حذف الكوبون
  Future<void> deleteCoupon(String docId) async {
    bool confirm =
        await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('تأكيد الحذف'),
            content: Text('هل أنت متأكد من حذف الكوبون $docId؟'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('لا'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('نعم', style: TextStyle(color: Colors.red)),
              ),
            ],
          ),
        ) ??
        false;

    if (confirm) {
      try {
        await couponsRef.doc(docId).delete();
        _showMessage('تم حذف الكوبون بنجاح.', Colors.orange);
      } on FirebaseException catch (e) {
        _showMessage('فشل حذف الكوبون: ${e.message}', Colors.red);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'إدارة كوبونات الخصم',
          style: TextStyle(color: Colors.white),
        ),
        backgroundColor: Colors.orange,
        iconTheme: const IconThemeData(
          color: Colors.white,
        ), // لون الأيقونات في الـ AppBar
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // نموذج إضافة الكوبون
            Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment.stretch, // لجعل الأزرار ممتدة
                children: [
                  _buildTextFormField(
                    controller: codeController,
                    label: 'كود الكوبون',
                    keyboardType: TextInputType.text,
                    validator: (v) =>
                        v!.trim().isEmpty ? 'كود الكوبون مطلوب' : null,
                  ),
                  const SizedBox(height: 12),
                  _buildTextFormField(
                    controller: discountController,
                    label: 'قيمة الخصم ',
                    keyboardType: TextInputType.number,
                    validator: _numberValidator,
                  ),
                  const SizedBox(height: 12),
                  _buildTextFormField(
                    controller: maxUsesController,
                    label: 'الحد الأقصى لمرات الاستخدام',
                    keyboardType: TextInputType.number,
                    validator: _numberValidator,
                  ),
                  const SizedBox(height: 12),
                  _buildTextFormField(
                    controller: minAmountController,
                    label: 'الحد الأدنى للطلب (0 للإلغاء)',
                    hint: 'أدخل 0 إذا لم يكن هناك حد أدنى',
                    keyboardType: TextInputType.number,
                    validator: _optionalNumberValidator,
                  ),
                  const SizedBox(height: 12),
                  // اختيار تاريخ الانتهاء
                  _buildExpiryDateTile(),
                  const SizedBox(height: 20),
                  // زر الإضافة
                  ElevatedButton(
                    onPressed: loading ? null : addCoupon,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.orange,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: loading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Text(
                            'إضافة الكوبون',
                            style: TextStyle(fontSize: 18),
                          ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const Divider(),
            // عرض قائمة الكوبونات
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                // ترتيب الكوبونات حسب تاريخ الإنشاء (الأحدث أولاً)
                stream: couponsRef
                    .orderBy('createdAt', descending: true)
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(
                      child: Text('خطأ في جلب البيانات: ${snapshot.error}'),
                    );
                  }
                  if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                    return const Center(child: Text('لا توجد كوبونات حالياً.'));
                  }

                  final docs = snapshot.data!.docs;

                  return ListView.builder(
                    itemCount: docs.length,
                    itemBuilder: (context, index) {
                      final doc = docs[index];
                      // استخدام حماية ضد البيانات المفقودة باستخدام .data() كـ Map
                      final data = (doc.data() as Map<String, dynamic>?) ?? {};

                      // التأكد من وجود البيانات الأساسية
                      final discount = data['discount'] ?? 0.0;
                      final maxUses = data['maxUses'] ?? 0;
                      final minOrderAmount = data['minOrderAmount'] ?? 0.0;
                      final expiryTimestamp = data['expiry'] as Timestamp?;
                      final isActive = data['active'] ?? false;

                      final expiryDateString = expiryTimestamp != null
                          ? expiryTimestamp.toDate().toString().split(
                              ' ',
                            )[0] // عرض التاريخ فقط
                          : 'غير محدد';

                      return Card(
                        margin: const EdgeInsets.symmetric(vertical: 8),
                        elevation: 2,
                        child: ListTile(
                          title: Text(
                            doc.id,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: isActive ? Colors.black : Colors.grey,
                            ),
                          ),
                          subtitle: Text(
                            'خصم: $discount | استهلاك: $maxUses | حد أدنى: $minOrderAmount\nانقضاء: $expiryDateString',
                            style: TextStyle(
                              color: isActive ? Colors.black54 : Colors.red,
                              fontSize: 12,
                            ),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // زر تفعيل/إلغاء تفعيل
                              IconButton(
                                icon: Icon(
                                  isActive ? Icons.toggle_on : Icons.toggle_off,
                                  color: isActive ? Colors.green : Colors.grey,
                                  size: 36,
                                ),
                                onPressed: () =>
                                    toggleCouponStatus(doc.id, isActive),
                              ),
                              // زر الحذف
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_forever,
                                  color: Colors.red,
                                ),
                                onPressed: () => deleteCoupon(doc.id),
                              ),
                            ],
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
    );
  }

  // ويجت مُساعد لتنسيق حقول النص
  Widget _buildTextFormField({
    required TextEditingController controller,
    required String label,
    String? hint,
    required TextInputType keyboardType,
    required String? Function(String?) validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      textAlign: TextAlign.right, // محاذاة النص لليمين
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 15,
        ),
      ),
      validator: validator,
    );
  }

  // ويجت مُساعد لاختيار التاريخ
  Widget _buildExpiryDateTile() {
    return ListTile(
      tileColor: Colors.grey[100],
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(5),
        side: BorderSide(color: expiryDate == null ? Colors.red : Colors.grey),
      ),
      title: Text(
        expiryDate == null
            ? '⚠️  اختر تاريخ الانتهاء (مطلوب)'
            : 'تاريخ الانتهاء: ${expiryDate!.toString().split(' ')[0]}',
        style: TextStyle(
          color: expiryDate == null ? Colors.red : Colors.black,
          fontWeight: expiryDate == null ? FontWeight.bold : FontWeight.normal,
        ),
        textAlign: TextAlign.right,
      ),
      trailing: const Icon(Icons.calendar_today, color: Colors.orange),
      onTap: () async {
        final date = await showDatePicker(
          context: context,
          initialDate: DateTime.now().add(const Duration(days: 1)),
          firstDate: DateTime.now(),
          lastDate: DateTime(2035),
        );

        if (date != null) {
          setState(() {
            expiryDate = DateTime(date.year, date.month, date.day, 23, 59, 59);
          });
        }
      },
    );
  }

  // دالة تحقق لأي رقم يجب أن يكون أكبر من صفر
  String? _numberValidator(String? value) {
    if (value == null || value.trim().isEmpty) return 'مطلوب';
    final num = double.tryParse(value);
    if (num == null) return 'أدخل رقم صحيح';
    if (num <= 0) return 'يجب أن يكون الرقم أكبر من 0';
    return null;
  }

  // دالة تحقق للحد الأدنى للمشتريات (يجب أن يكون صفر أو أكبر)
  String? _optionalNumberValidator(String? value) {
    if (value == null || value.trim().isEmpty) return 'مطلوب';
    final num = double.tryParse(value);
    if (num == null) return 'أدخل رقم صحيح';
    if (num < 0) return 'لا يمكن أن يكون الرقم سالباً';
    return null;
  }
}
