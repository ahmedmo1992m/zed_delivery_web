import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:device_info_plus/device_info_plus.dart';

class MandoobRegisterPage extends StatefulWidget {
  const MandoobRegisterPage({super.key});

  @override
  State<MandoobRegisterPage> createState() => _MandoobRegisterPageState();
}

class _MandoobRegisterPageState extends State<MandoobRegisterPage> {
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _idCardController = TextEditingController();

  bool _isLoading = false;
  Map<String, dynamic>? _selectedCityData; // لتخزين المنطقة والـ managerId

  Future<void> _register() async {
    final name = _nameController.text.trim();
    final phone = _phoneController.text.trim();
    final pass = _passwordController.text.trim();
    final idCard = _idCardController.text.trim();

    if (name.isEmpty ||
        phone.isEmpty ||
        pass.isEmpty ||
        idCard.length != 14 ||
        _selectedCityData == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ يرجى ملء كافة البيانات واختيار المنطقة'),
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();
      AndroidDeviceInfo androidInfo = await deviceInfo.androidInfo;
      String deviceId = androidInfo.id;

      final existingPhone = await FirebaseFirestore.instance
          .collection('agents')
          .where('agentPhone', isEqualTo: phone)
          .get();

      if (existingPhone.docs.isNotEmpty) {
        throw "رقم الهاتف مسجل بالفعل";
      }

      await FirebaseFirestore.instance.collection('agents').doc(phone).set({
        'agentName': name,
        'agentPhone': phone,
        'password': pass,
        'idCardNumber': idCard,
        'deviceId': deviceId,
        'manager_id': _selectedCityData!['manager_id'] ?? 'غير محدد',
        'cityName': _selectedCityData!['cityName'],
        'commissionRate': 0.15,
        'duesLimit': 200.0,
        'paymentPhoneNumber': '01500083403',
        'isActive': true,
        'isOnline': false,
        'hasActiveOrder': false,
        'currentDues': 0.0,
        'totalEarnings': 0.0,
        'completedOrdersCount': 0,
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('✅ تم إنشاء حساب المندوب بنجاح!')),
      );
      Navigator.pop(context);
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('خطأ: $e')));
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('تسجيل مندوب جديد')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'الاسم الكامل',
                prefixIcon: Icon(Icons.person),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _phoneController,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(11),
              ],
              decoration: const InputDecoration(
                labelText: 'رقم الهاتف',
                prefixIcon: Icon(Icons.phone),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _passwordController,
              decoration: const InputDecoration(
                labelText: 'كلمة السر',
                prefixIcon: Icon(Icons.lock),
              ),
              obscureText: true,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _idCardController,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(14),
              ],
              decoration: const InputDecoration(
                labelText: 'الرقم القومي',
                prefixIcon: Icon(Icons.credit_card),
              ),
            ),
            const SizedBox(height: 15),
            // قائمة اختيار المنطقة ديناميكياً
            StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('cities_config')
                  .snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) return const LinearProgressIndicator();

                return DropdownButtonFormField<Map<String, dynamic>>(
                  decoration: const InputDecoration(
                    labelText: 'اختر المنطقة',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.map),
                  ),
                  items: snapshot.data!.docs.map((doc) {
                    Map<String, dynamic> data =
                        doc.data() as Map<String, dynamic>;
                    return DropdownMenuItem(
                      value: data,
                      child: Text(data['cityName']),
                    );
                  }).toList(),
                  onChanged: (value) =>
                      setState(() => _selectedCityData = value),
                );
              },
            ),
            const SizedBox(height: 20),
            _isLoading
                ? const CircularProgressIndicator()
                : ElevatedButton(
                    onPressed: _register,
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 50),
                    ),
                    child: const Text('إنشاء الحساب'),
                  ),
          ],
        ),
      ),
    );
  }
}
