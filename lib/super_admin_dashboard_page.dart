// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:zed_delivery/super_admin_manage_agents.dart';
import 'package:zed_delivery/super_admin_manage_stores.dart';
import 'package:zed_delivery/super_admin_earnings_dues_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zed_delivery/mandoob_login_page.dart';
import 'package:zed_delivery/add_coupon_page.dart';
import 'package:zed_delivery/all_orders_monitor_page.dart';
import 'delivery_stores_page.dart';

class SuperAdminDashboardPage extends StatefulWidget {
  final String adminName;

  const SuperAdminDashboardPage({super.key, required this.adminName});

  @override
  State<SuperAdminDashboardPage> createState() =>
      _SuperAdminDashboardPageState();
}

class _SuperAdminDashboardPageState extends State<SuperAdminDashboardPage> {
  Future<void> _logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear(); // مسح كل البيانات المسجلة أفضل

    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (context) => const MandoobLoginPage()),
      (Route<dynamic> route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    // تحديد عدد الأعمدة بناءً على عرض الشاشة
    final screenWidth = MediaQuery.of(context).size.width;
    int crossAxisCount = screenWidth > 600
        ? 3
        : 2; // 3 أعمدة للتابلت، 2 للموبايل

    return Scaffold(
      backgroundColor: Colors.grey[100], // خلفية هادية تبرز الكروت
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'لوحة التحكم',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w300),
            ),
            Text(
              widget.adminName,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        elevation: 0,
        centerTitle: false,
        backgroundColor: Colors.indigo[800],
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout_rounded),
            onPressed: _logout,
            tooltip: 'تسجيل الخروج',
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "الخدمات الأساسية",
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 16),
            GridView.count(
              shrinkWrap: true, // مهم علشان إحنا جوه SingleChildScrollView
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: crossAxisCount,
              mainAxisSpacing: 16,
              crossAxisSpacing: 16,
              childAspectRatio: 1.1, // بيخلي شكل الكارت متناسق
              children: [
                _buildDashboardCard(
                  context,
                  title: 'إدارة المناديب',
                  icon: Icons.delivery_dining_rounded,
                  color: Colors.teal,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const SuperAdminManageAgentsPage(),
                    ),
                  ),
                ),
                _buildDashboardCard(
                  context,
                  title: 'إدارة المحلات',
                  icon: Icons.store_rounded,
                  color: Colors.purple,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const SuperAdminManageStoresPage(),
                    ),
                  ),
                ),
                _buildDashboardCard(
                  context,
                  title: 'كوبونات الخصم',
                  icon: Icons.confirmation_number_rounded,
                  color: Colors.orange,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const AddCouponPage()),
                  ),
                ),
                _buildDashboardCard(
                  context,
                  title: 'الأرباح والمستحقات',
                  icon: Icons.account_balance_wallet_rounded,
                  color: Colors.green,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const SuperAdminEarningsDuesPage(),
                    ),
                  ),
                ),
                _buildDashboardCard(
                  context,
                  title: 'مراقبة الطلبات',
                  icon: Icons.analytics_rounded,
                  color: Colors.blueGrey,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const AllOrdersMonitorPage(),
                    ),
                  ),
                ),
                _buildDashboardCard(
                  context,
                  title: 'إدارة محلات التوصيل',
                  icon: Icons.store_mall_directory,
                  color: const Color(0xFF673AB7),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const ManagerStoresPage(
                          managerId: 'pngez', // تم تثبيت القيمة هنا
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDashboardCard(
    BuildContext context, {
    required String title,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.1),
            blurRadius: 10,
            spreadRadius: 2,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 35, color: color),
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
