// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart'; // 💡 استيراد مكتبة flutter_map
import 'package:latlong2/latlong.dart'; // 💡 استيراد مكتبة latlong2
import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:ui' as ui; // 💡 تم إعادة استيراد dart:ui لاستخدام Path و Canvas
import 'package:url_launcher/url_launcher.dart';

class StoresMapScreen extends StatefulWidget {
  final String managerId; // 💡 تم إضافة managerId هنا
  final double storeLat; // أضف هذه
  final double storeLng; // أضف هذه
  const StoresMapScreen({
    super.key,
    required this.managerId,
    required this.storeLat,
    required this.storeLng,
  }); // 💡 يجب أن يكون managerId مطلوباً

  @override
  State<StoresMapScreen> createState() => _AgentMapScreenState();
}

class _AgentMapScreenState extends State<StoresMapScreen> {
  final MapController _mapController =
      MapController(); // متحكم الخريطة لـ flutter_map
  final List<Marker> _markers = []; // لتخزين علامات المناديب

  // 💡 تم حذف دالة _fetchAcceptedOrdersCount لتبسيط الكود والاعتماد على حقل active_orders_count

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'مواقع المناديب على الخريطة',
          style: TextStyle(color: Colors.white),
        ),
        backgroundColor: Colors.blue.shade700,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: StreamBuilder<QuerySnapshot>(
        // 💡 بنستمع لتغييرات بيانات المناديب في Firestore التابعين للمدير الحالي
        stream: FirebaseFirestore.instance
            .collection('agents')
            .where(
              'manager_id',
              isEqualTo: widget.managerId,
            ) // 💡 فلترة حسب managerId
            .where('isOnline', isEqualTo: true) // فلترة الحالة (أونلاين)
            .snapshots(),
        builder: (context, agentSnapshot) {
          if (agentSnapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (agentSnapshot.hasError) {
            return Center(
              child: Text(
                'خطأ في تحميل بيانات المناديب: ${agentSnapshot.error}',
              ),
            );
          }
          if (!agentSnapshot.hasData || agentSnapshot.data!.docs.isEmpty) {
            return const Center(
              child: Text('لا توجد بيانات مناديب لعرضها على الخريطة.'),
            );
          }

          // 💡 هنا هنعتمد مباشرة على بيانات المناديب الجاهزة في الـ StreamBuilder
          _markers.clear();

          List<DocumentSnapshot> managerAgents = agentSnapshot.data!.docs;
          final Distance distance = const Distance(); // من مكتبة latlong2
          // 💡 بناء علامات الخريطة
          // 💡 ماركر المحل (أيقونة متجر باللون الأحمر)
          final Marker markerStore = Marker(
            point: LatLng(
              widget.storeLat,
              widget.storeLng,
            ), // هذا هو الـ point المطلوب
            width: 40,
            height: 40,
            child: const Icon(Icons.store, color: Colors.red, size: 40),
          );
          _markers.add(markerStore);
          for (final doc in managerAgents) {
            final agentData = doc.data() as Map<String, dynamic>;
            final agentName = agentData['agentName'] ?? 'مندوب غير معروف';
            // final String agentPhone = agentData['agentPhone'] ?? ''; // لم تعد ضرورية هنا
            final double? latitude = (agentData['latitude'] as num?)
                ?.toDouble();
            final double? longitude = (agentData['longitude'] as num?)
                ?.toDouble();
            final bool isOnline = agentData['isOnline'] ?? false;

            // ⭐⭐ التعديل الرئيسي: جلب عدد الأوردرات النشطة من حقل المندوب ⭐⭐
            final int activeOrdersCount =
                (agentData['active_orders_count'] as num?)?.toInt() ?? 0;
            // 💡 تحديد لون حالة المندوب بناءً على activeOrdersCount
            Color statusColor = Colors.green.shade800;
            String statusText = 'بدون أوردرات';

            if (activeOrdersCount > 0) {
              statusColor = Colors.orange.shade800;
              statusText = 'معه $activeOrdersCount أوردرات';
            } else if (!isOnline) {
              statusColor = Colors.red.shade800;
              statusText = 'غير متصل';
            }

            if (latitude != null && longitude != null && isOnline) {
              final LatLng position = LatLng(latitude, longitude);

              final String phoneNumber = agentData['agentPhone'] ?? '';

              if (isOnline) {
                final LatLng agentPos = LatLng(latitude, longitude);
                final LatLng storePos = LatLng(
                  widget.storeLat,
                  widget.storeLng,
                );

                // حساب المسافة بالأمتار
                final double distInMeters = distance.as(
                  LengthUnit.Meter,
                  storePos,
                  agentPos,
                );

                // 💡 الفلترة: عرض المندوب فقط إذا كان على بعد 20 كم (20000 متر) أو أقل
                if (distInMeters <= 20000) {
                  final marker = Marker(
                    point: position,
                    width: 200,
                    height: 100,
                    alignment: Alignment.topCenter,
                    child: GestureDetector(
                      // 💡 إضافة GestureDetector للاستجابة للضغط
                      onTap: () async {
                        // إظهار تحميل بسيط قبل فتح الديالوج
                        showDialog(
                          context: context,
                          barrierDismissible: false,
                          builder: (context) =>
                              const Center(child: CircularProgressIndicator()),
                        );

                        // في الجزء الخاص بـ orders
                        final ordersSnap = await FirebaseFirestore.instance
                            .collection('orders')
                            .where(
                              'agentId',
                              isEqualTo: doc.id,
                            ) // لاحظ التعديل هنا: agentId بدون شرطة
                            .where('status', isEqualTo: 'accepted')
                            .get();

                        // في الجزء الخاص بـ client_orders
                        final clientOrdersSnap = await FirebaseFirestore
                            .instance
                            .collection('client_orders')
                            .where(
                              'agentId',
                              isEqualTo: doc.id,
                            ) // لاحظ التعديل هنا: agentId بدون شرطة
                            .where('status', isEqualTo: 'accepted')
                            .get();
                        if (!mounted) return;
                        // إغلاق ديالوج التحميل
                        Navigator.pop(context);

                        // دمج النتائج في قائمة واحدة
                        List<QueryDocumentSnapshot> allOrders = [
                          ...ordersSnap.docs,
                          ...clientOrdersSnap.docs,
                        ];
                        if (!mounted) return;
                        // فتح الديالوج بالبيانات
                        showDialog(
                          context: context,
                          builder: (context) => AlertDialog(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15),
                            ),
                            title: Text(
                              'طلبات المندوب: $agentName',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            content: SizedBox(
                              width: double.maxFinite,
                              child: allOrders.isEmpty
                                  ? const Padding(
                                      padding: EdgeInsets.all(20.0),
                                      child: Text(
                                        'لا توجد طلبات نشطة حالياً.',
                                        textAlign: TextAlign.center,
                                      ),
                                    )
                                  : ListView.builder(
                                      shrinkWrap: true,
                                      itemCount: allOrders.length,
                                      itemBuilder: (context, index) {
                                        var orderData =
                                            allOrders[index].data()
                                                as Map<String, dynamic>;
                                        String collection = allOrders[index]
                                            .reference
                                            .parent
                                            .id;
                                        String title = (collection == 'orders')
                                            ? (orderData['storeName'] ??
                                                  'طلب محل')
                                            : (orderData['orderDescription'] ??
                                                  'طلب توصيل');

                                        Timestamp? acceptedAt =
                                            orderData['acceptedAt']
                                                as Timestamp?;
                                        String timePassed = "جاري الحساب...";
                                        if (acceptedAt != null) {
                                          final diff = DateTime.now()
                                              .difference(acceptedAt.toDate());
                                          timePassed =
                                              "${diff.inHours}س و ${diff.inMinutes.remainder(60)}د";
                                        }

                                        return Card(
                                          elevation: 2,
                                          margin: const EdgeInsets.symmetric(
                                            vertical: 6,
                                          ),
                                          child: ListTile(
                                            leading: Icon(
                                              collection == 'orders'
                                                  ? Icons.restaurant
                                                  : Icons.delivery_dining,
                                              color: Colors.blue,
                                            ),
                                            title: Text(
                                              title,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            subtitle: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                const SizedBox(height: 4),
                                                Text(
                                                  'المستلم: ${orderData['customerAddress'] ?? 'غير محدد'}',
                                                ),
                                                Text(
                                                  'مدة التوصيل: $timePassed',
                                                  style: const TextStyle(
                                                    color: Colors.red,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                            ),
                            actionsPadding: const EdgeInsets.all(10),
                            actions: [
                              Wrap(
                                alignment: WrapAlignment.end,
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: const Text('إغلاق'),
                                  ),
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                    icon: const Icon(Icons.phone, size: 18),
                                    label: const Text('اتصال'),
                                    onPressed: () async {
                                      final Uri url = Uri(
                                        scheme: 'tel',
                                        path: phoneNumber,
                                      );
                                      if (await canLaunchUrl(url)) {
                                        await launchUrl(url);
                                      }
                                    },
                                  ),
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.green,
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                    icon: const Icon(Icons.map, size: 18),
                                    label: const Text('الخريطة'),
                                    onPressed: () async {
                                      final Uri url = Uri.parse(
                                        'https://www.google.com/maps/search/?api=1&query=$latitude,$longitude',
                                      );
                                      if (await canLaunchUrl(url)) {
                                        await launchUrl(
                                          url,
                                          mode: LaunchMode.externalApplication,
                                        );
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: const [
                                BoxShadow(color: Colors.black26, blurRadius: 4),
                              ],
                            ),
                            // 💡 استبدل الـ Text القديم بهذا الـ Text.rich:
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: '$agentName\n',
                                    style: TextStyle(
                                      color: statusColor,
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  TextSpan(
                                    text: '$statusText\n',
                                    style: TextStyle(
                                      color: statusColor,
                                      fontSize: 12,
                                    ),
                                  ),
                                  TextSpan(
                                    text: distInMeters < 1000
                                        ? '${distInMeters.round()} متر'
                                        : '${(distInMeters / 1000).toStringAsFixed(1)} كم',
                                    style: const TextStyle(
                                      color: Colors.blueAccent,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                          CustomPaint(
                            painter: _ArrowPainter(),
                            child: const SizedBox(width: 20, height: 10),
                          ),
                        ],
                      ),
                    ),
                  );
                  _markers.add(marker); // إضافة الـ marker للقائمة
                }
              }
            }
          }
          // تحديد موقع الكاميرا الأولي
          LatLng initialCameraPosition = const LatLng(
            30.0444,
            31.2357,
          ); // القاهرة، مصر

          // لو فيه مناديب أون لاين، نركز الخريطة على أول واحد
          if (_markers.isNotEmpty) {
            initialCameraPosition = _markers.first.point;
          } else if (agentSnapshot.data!.docs.isNotEmpty) {
            // لو مفيش علامات (محدش أون لاين)، نرجع لأول مندوب عشان نركز الخريطة في مكانه لو كان موقعه معروف
            final firstAgentData =
                agentSnapshot.data!.docs.first.data() as Map<String, dynamic>;
            final double? lat = (firstAgentData['latitude'] as num?)
                ?.toDouble();
            final double? lng = (firstAgentData['longitude'] as num?)
                ?.toDouble();
            if (lat != null && lng != null) {
              initialCameraPosition = LatLng(lat, lng);
            }
          }

          return FlutterMap(
            mapController: _mapController, // ربط المتحكم بالخريطة
            options: MapOptions(
              initialCenter: initialCameraPosition,
              initialZoom: 12.0,
              maxZoom: 17.0, // قلل الرقم ده شوية عشان الخريطة متبقاش تقيلة
              minZoom: 3.0,
            ),
            children: [
              // 💡 طبقة الـ Tile (الخريطة نفسها)
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.ridersapeq',
                // التعديل هنا:
                tileProvider: NetworkTileProvider(),
                // إضافة خاصية التخزين المؤقت (مهم جداً)
                maxNativeZoom: 19,
                // إضافة هاندلر لتقليل التحميل المفرط
                retinaMode: false, // لو الخريطة بتغيب، جرب تخليها false
              ),
              // 💡 طبقة الـ Markers (علامات المناديب)
              MarkerLayer(
                markers: _markers, // عرض علامات المناديب
              ),
            ],
          );
        },
      ),
    );
  }
}

// 💡 CustomPainter لرسم السهم أسفل العلامة (لم يتغير)
class _ArrowPainter extends CustomPainter {
  @override
  void paint(ui.Canvas canvas, ui.Size size) {
    // 💡 استخدام ui.Canvas و ui.Size
    final ui.Paint paint = ui.Paint()
      ..color = Colors.white; // 💡 استخدام ui.Paint
    final ui.Path path = ui.Path(); // 💡 استخدام ui.Path
    path.moveTo(size.width / 2 - 10, 0);
    path.lineTo(size.width / 2, size.height);
    path.lineTo(size.width / 2 + 10, 0);
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) {
    return false;
  }
}
