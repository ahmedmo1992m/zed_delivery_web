import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart'; // لا تنسَ إضافة هذا السطر في الأعلى

class TrackingMapScreen extends StatelessWidget {
  final String agentId;
  const TrackingMapScreen({super.key, required this.agentId});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text("تتبع المندوب ")),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance
            .collection('agents')
            .doc(agentId)
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return Center(child: CircularProgressIndicator());
          }

          var data = snapshot.data!.data() as Map<String, dynamic>;
          LatLng driverPos = LatLng(
            data['latitude'] ?? 31.0364,
            data['longitude'] ?? 31.3807,
          );

          // بدل سطر return FlutterMap(... حط الـ Column دي:
          return Column(
            children: [
              Expanded(
                child: FlutterMap(
                  options: MapOptions(
                    initialCenter: driverPos,
                    initialZoom: 16.0,
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.sapeqbd456new.app',
                    ),
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: driverPos,
                          child: Icon(
                            Icons.motorcycle,
                            color: Colors.blue,
                            size: 40,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // هنا بنضيف الكارد بتاع المعلومات اللي طلبتها
              Container(
                padding: EdgeInsets.all(16),
                color: Colors.white,
                child: Row(
                  children: [
                    CircleAvatar(child: Icon(Icons.person)),
                    SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          data['agentName'] ?? "اسم المندوب",
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(data['agentPhone'] ?? "01xxxxxxxxx"),
                      ],
                    ),

                    Spacer(),
                    IconButton(
                      icon: Icon(Icons.call, color: Colors.green),
                      onPressed: () async {
                        final Uri phoneUri = Uri(
                          scheme: 'tel',
                          path: data['agentPhone'],
                        );
                        if (await canLaunchUrl(phoneUri)) {
                          await launchUrl(phoneUri);
                        }
                      },
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
