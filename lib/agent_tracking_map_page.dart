import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:http/http.dart' as http;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

class AgentTrackingMapPage extends StatefulWidget {
  final String orderId;
  final String agentId;
  final double storeLat;
  final double storeLng;
  final double customerLat;
  final double customerLng;
  final Timestamp? expectedDeliveryTime; // 👈 إضافة هذا الحقل
  const AgentTrackingMapPage({
    super.key,
    required this.orderId,
    required this.agentId,
    required this.storeLat,
    required this.storeLng,
    required this.customerLat,
    required this.customerLng,
    this.expectedDeliveryTime,
  });

  @override
  State<AgentTrackingMapPage> createState() => _AgentTrackingMapPageState();
}

class _AgentTrackingMapPageState extends State<AgentTrackingMapPage> {
  final MapController _mapController = MapController();
  List<LatLng> _routePoints = [];
  StreamSubscription<DocumentSnapshot>? _orderSubscription;
  bool _isLoadingRoute = true;

  @override
  void initState() {
    super.initState();
    _fetchRoadRoute();
    _listenToOrderStatus();
  }

  void _listenToOrderStatus() {
    _orderSubscription = FirebaseFirestore.instance
        .collection('orders')
        .doc(widget.orderId)
        .snapshots()
        .listen((snapshot) {
          if (snapshot.exists && mounted) {
            final status = snapshot.data()?['status'];
            if (status == 'completed' || status == 'canceled') {
              Navigator.pop(context);
            }
          }
        });
  }

  Future<void> _fetchRoadRoute() async {
    final url =
        'https://router.project-osrm.org/route/v1/driving/${widget.storeLng},${widget.storeLat};${widget.customerLng},${widget.customerLat}?geometries=geojson';
    try {
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final coords = data['routes'][0]['geometry']['coordinates'] as List;
        if (mounted) {
          setState(() {
            _routePoints = coords.map((c) => LatLng(c[1], c[0])).toList();
            _isLoadingRoute = false;
          });
          _fitMapBounds();
        }
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingRoute = false);
    }
  }

  void _fitMapBounds() {
    final bounds = LatLngBounds.fromPoints([
      LatLng(widget.storeLat, widget.storeLng),
      LatLng(widget.customerLat, widget.customerLng),
    ]);
    _mapController.fitCamera(
      CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(50)),
    );
  }

  @override
  void dispose() {
    _orderSubscription?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final storeLocation = LatLng(widget.storeLat, widget.storeLng);
    final customerLocation = LatLng(widget.customerLat, widget.customerLng);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text(
          'تتبع المندوب',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Color(0xFF1B233A),
          ),
        ),
        backgroundColor: Colors.white.withAlpha(220),
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new,
            color: Color(0xFF1B233A),
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance
            .collection('agents')
            .doc(widget.agentId)
            .snapshots(),
        builder: (context, agentSnapshot) {
          LatLng? agentLocation;
          Map<String, dynamic>? agentData;

          if (agentSnapshot.hasData && agentSnapshot.data!.exists) {
            agentData = agentSnapshot.data!.data() as Map<String, dynamic>;
            if (agentData['latitude'] != null &&
                agentData['longitude'] != null) {
              agentLocation = LatLng(
                (agentData['latitude'] as num).toDouble(),
                (agentData['longitude'] as num).toDouble(),
              );
            }
          }

          return Stack(
            children: [
              FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: customerLocation,
                  initialZoom: 14.5,
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.pngez.app',
                  ),
                  if (_routePoints.isNotEmpty)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: _routePoints,
                          color: const Color(0xFFFF7A00),
                          strokeWidth: 4.5,
                        ),
                      ],
                    ),
                  MarkerLayer(
                    markers: [
                      // ماركر المتجر
                      Marker(
                        point: storeLocation,
                        width: 45,
                        height: 45,
                        child: _buildMapMarker(Icons.storefront, Colors.orange),
                      ),
                      // ماركر العميل
                      Marker(
                        point: customerLocation,
                        width: 45,
                        height: 45,
                        child: _buildMapMarker(
                          Icons.home_rounded,
                          Colors.green,
                        ),
                      ),
                      // ماركر المندوب
                      if (agentLocation != null)
                        Marker(
                          point: agentLocation,
                          width: 50,
                          height: 50,
                          child: _buildAgentMarker(),
                        ),
                    ],
                  ),
                ],
              ),

              if (_isLoadingRoute)
                const Positioned(
                  top: 100,
                  left: 20,
                  right: 20,
                  child: Card(
                    elevation: 4,
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: 16,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Color(0xFFFF7A00),
                            ),
                          ),
                          SizedBox(width: 12),
                          Text(
                            'جاري حساب أسرع مسار...',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              // Bottom Sheet السفلي الاحترافي
              if (agentData != null)
                Positioned(
                  // 💡 يضمن رفع الكارت فوق أزرار النظام مهما كان نوع الهاتف
                  bottom: MediaQuery.of(context).padding.bottom + 16,
                  left: 16,
                  right: 16,
                  child: _buildAgentBottomCard(agentData),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildMapMarker(IconData icon, Color color) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6)],
        border: Border.all(color: color, width: 2),
      ),
      child: Icon(icon, color: color, size: 24),
    );
  }

  Widget _buildAgentMarker() {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF1B233A),
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(color: Colors.black38, blurRadius: 8, offset: Offset(0, 3)),
        ],
      ),
      child: const Center(
        child: Icon(Icons.two_wheeler, color: Color(0xFFFF7A00), size: 30),
      ),
    );
  }

  Widget _buildAgentBottomCard(Map<String, dynamic> agentData) {
    final phone = agentData['agentPhone'] ?? agentData['phone'] ?? '';

    // ⏱️ حساب الدقائق المتبقية بدلاً من الساعة
    String etaText = 'جاري توصيل الطلب...';
    if (widget.expectedDeliveryTime != null) {
      final now = DateTime.now();
      final deliveryTime = widget.expectedDeliveryTime!.toDate();
      final differenceInMinutes = deliveryTime.difference(now).inMinutes;

      if (differenceInMinutes > 0) {
        etaText = 'متبقي على الوصول: $differenceInMinutes دقيقة';
      } else if (differenceInMinutes >= -5) {
        etaText = 'المندوب قارب على الوصول جداً';
      } else {
        etaText = 'وصل المندوب أو قارب على الوصول';
      }
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 15,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          const CircleAvatar(
            radius: 22,
            backgroundColor: Color(0xFFF7F9FC),
            child: Icon(Icons.person, color: Color(0xFF1B233A), size: 26),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  agentData['agentName'] ?? 'المندوب',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1B233A),
                  ),
                ),
                const SizedBox(height: 2),
                // ⭐ عرض الوقت المتوقع للوصول باللون البرتقالي المميز
                Text(
                  etaText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFFF7A00),
                  ),
                ),
              ],
            ),
          ),
          if (phone.isNotEmpty) ...[
            const SizedBox(width: 6),
            // 📞 زر الاتصال الهاتفي
            IconButton.filledTonal(
              constraints: const BoxConstraints(),
              padding: const EdgeInsets.all(8),
              style: IconButton.styleFrom(
                backgroundColor: Colors.green.shade50,
              ),
              icon: const Icon(Icons.call, color: Colors.green, size: 18),
              onPressed: () async {
                final uri = Uri(scheme: 'tel', path: phone);
                if (await canLaunchUrl(uri)) await launchUrl(uri);
              },
            ),
            const SizedBox(width: 6),

            // 💬 زر محادثة الواتساب
            IconButton.filledTonal(
              constraints: const BoxConstraints(),
              padding: const EdgeInsets.all(8),
              style: IconButton.styleFrom(
                backgroundColor: Colors.green.shade50,
              ),
              icon: const FaIcon(
                FontAwesomeIcons.whatsapp,
                color: Colors.green,
                size: 18,
              ),
              onPressed: () async {
                String cleanPhone = phone
                    .toString()
                    .replaceAll('+', '')
                    .replaceAll(' ', '')
                    .trim();

                if (!cleanPhone.startsWith('20')) {
                  cleanPhone = '20$cleanPhone';
                }

                final whatsappUrl = Uri.parse('https://wa.me/$cleanPhone');

                if (await canLaunchUrl(whatsappUrl)) {
                  await launchUrl(
                    whatsappUrl,
                    mode: LaunchMode.externalApplication,
                  );
                }
              },
            ),
          ],
        ],
      ),
    );
  }
}
