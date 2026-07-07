import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:rxdart/rxdart.dart';
import 'order_details_page.dart';
import 'admin_logs_page.dart';
import 'dart:math';

class AllOrdersMonitorPage extends StatefulWidget {
  const AllOrdersMonitorPage({super.key});

  @override
  State<AllOrdersMonitorPage> createState() => _AllOrdersMonitorPageState();
}

class _AllOrdersMonitorPageState extends State<AllOrdersMonitorPage> {
  String _selectedStatus = 'all';
  DateTimeRange? _selectedDateRange;
  String _searchQuery = '';
  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();

  // 🔥 دالة حظر أو فك حظر الجهاز
  Future<void> _toggleBlockDevice(String? deviceId, bool block) async {
    if (deviceId == null || deviceId == "unknown") {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("هذا الأوردر لا يحتوي على بصمة جهاز")),
      );
      return;
    }

    final docRef = FirebaseFirestore.instance
        .collection('blacklist')
        .doc(deviceId);

    try {
      if (block) {
        await docRef.set({
          'deviceId': deviceId,
          'blockedAt': FieldValue.serverTimestamp(),
          'reason': 'كثرة الإلغاء أو نشاط مشبوه',
        });
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text("تم حظر الجهاز بنجاح 🚫")));
      } else {
        await docRef.delete();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("تم فك الحظر عن الجهاز ✅")),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("خطأ: $e")));
    }
  }

  // 🔥 نافذة التحكم في الأجهزة المشبوهة
  void _showBlacklistManager(List<QueryDocumentSnapshot> allDocs) {
    Map<String, int> cancelCounts = {};
    Map<String, int> completeCounts = {};

    // تحليل البيانات للجهازين (الملغي والمكتمل)
    for (var doc in allDocs) {
      final data = doc.data() as Map<String, dynamic>;
      String? id = data['deviceId'];
      if (id == null || id == "unknown") continue;

      if (data['status'] == 'canceled') {
        cancelCounts[id] = (cancelCounts[id] ?? 0) + 1;
      } else if (data['status'] == 'completed') {
        completeCounts[id] = (completeCounts[id] ?? 0) + 1;
      }
    }

    var sortedDevices =
        cancelCounts.entries
            .where(
              (entry) => entry.value >= 2,
            ) // فلتر: هات اللي كنسل مرتين أو أكتر
            .toList()
          ..sort((a, b) => b.value.compareTo(a.value));

    showModalBottomSheet(
      context: context,
      isScrollControlled: true, // عشان لو القائمة طويلة
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.7, // طول القائمة
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const Text(
              "تحليل سلوك الأجهزة 📊",
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const Text(
              "مقارنة الإلغاء بالنجاح",
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const Divider(),
            Expanded(
              child: sortedDevices.isEmpty
                  ? const Center(child: Text("لا توجد بيانات كافية حالياً"))
                  : ListView.builder(
                      itemCount: sortedDevices.length,
                      itemBuilder: (context, index) {
                        final entry = sortedDevices[index];
                        final deviceId = entry.key;
                        final cancels = entry.value;
                        final completes = completeCounts[deviceId] ?? 0;

                        return ListTile(
                          title: Text(
                            "الجهاز: ${deviceId.substring(0, min(deviceId.length, 10))}...",
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          subtitle: Row(
                            children: [
                              Icon(
                                Icons.check_circle,
                                color: Colors.green,
                                size: 14,
                              ),
                              Text(" مكتمل: $completes "),
                              const SizedBox(width: 10),
                              Icon(Icons.cancel, color: Colors.red, size: 14),
                              Text(" ملغي: $cancels "),
                            ],
                          ),
                          trailing: ElevatedButton(
                            onPressed: () => _toggleBlockDevice(deviceId, true),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: (cancels > completes)
                                  ? Colors.red
                                  : Colors.grey, // تنبيه بصري
                            ),
                            child: const Text(
                              "حظر",
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickDateRange() async {
    DateTimeRange? result = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2025),
      lastDate: DateTime.now(),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(primary: Colors.indigo),
        ),
        child: child!,
      ),
    );
    if (result != null) setState(() => _selectedDateRange = result);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.indigo,
        centerTitle: true,
        title: _isSearching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  hintText: 'ابحث بالاسم، الرقم، المندوب...',
                  hintStyle: TextStyle(color: Colors.white70),
                  border: InputBorder.none,
                ),
                onChanged: (value) =>
                    setState(() => _searchQuery = value.toLowerCase()),
              )
            : const Text(
                'مراقبة الأوردرات',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
        actions: [
          IconButton(
            icon: Icon(
              _isSearching ? Icons.close : Icons.search,
              color: Colors.white,
            ),
            onPressed: () {
              setState(() {
                _isSearching = !_isSearching;
                if (!_isSearching) {
                  _searchQuery = '';
                  _searchController.clear();
                }
              });
            },
          ),
          // 🔥 زرار فحص الأجهزة المشبوهة
          StreamBuilder<List<QueryDocumentSnapshot>>(
            stream: Rx.combineLatest2(
              FirebaseFirestore.instance.collection('orders').snapshots(),
              FirebaseFirestore.instance
                  .collection('client_orders')
                  .snapshots(),
              (QuerySnapshot s1, QuerySnapshot s2) => [...s1.docs, ...s2.docs],
            ),
            builder: (context, snap) {
              return IconButton(
                icon: const Icon(Icons.security, color: Colors.amber),
                onPressed: () => _showBlacklistManager(snap.data ?? []),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.date_range, color: Colors.white),
            onPressed: _pickDateRange,
          ),
          IconButton(
            icon: const Icon(Icons.receipt_long, color: Colors.white),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const AdminLogsPage()),
            ),
          ),
        ],
      ),
      body: StreamBuilder<List<QueryDocumentSnapshot>>(
        stream: Rx.combineLatest2(
          FirebaseFirestore.instance.collection('orders').snapshots(),
          FirebaseFirestore.instance.collection('client_orders').snapshots(),
          (QuerySnapshot s1, QuerySnapshot s2) => [...s1.docs, ...s2.docs],
        ),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          var allDocs = snapshot.data ?? [];

          int pendingCount = allDocs
              .where((d) => d.get('status') == 'pending')
              .length;
          int acceptedCount = allDocs
              .where((d) => d.get('status') == 'accepted')
              .length;
          int completedCount = allDocs
              .where((d) => d.get('status') == 'completed')
              .length;

          // فلاتر البحث والتاريخ والحالة (كما هي في كودك)
          if (_searchQuery.isNotEmpty) {
            allDocs = allDocs.where((doc) {
              final data = doc.data() as Map<String, dynamic>;
              return (data['customerName'] ?? '')
                      .toString()
                      .toLowerCase()
                      .contains(_searchQuery) ||
                  (data['customerPhone'] ?? '')
                      .toString()
                      .toLowerCase()
                      .contains(_searchQuery) ||
                  (data['agentName'] ?? '').toString().toLowerCase().contains(
                    _searchQuery,
                  ) ||
                  (data['orderDescription'] ?? '')
                      .toString()
                      .toLowerCase()
                      .contains(_searchQuery);
            }).toList();
          }

          if (_selectedDateRange != null) {
            allDocs = allDocs.where((doc) {
              DateTime date = _getTimestampFromData(
                doc.data() as Map<String, dynamic>,
              ).toDate();
              return date.isAfter(_selectedDateRange!.start) &&
                  date.isBefore(
                    _selectedDateRange!.end.add(const Duration(days: 1)),
                  );
            }).toList();
          }

          if (_selectedStatus != 'all') {
            allDocs = allDocs
                .where((doc) => doc.get('status') == _selectedStatus)
                .toList();
          }

          allDocs.sort((a, b) => _getTimestamp(b).compareTo(_getTimestamp(a)));

          return Column(
            children: [
              _buildStatsHeader(pendingCount, acceptedCount, completedCount),
              _buildFilterBar(),
              if (_selectedDateRange != null) _buildDateBanner(),
              Expanded(
                child: allDocs.isEmpty
                    ? _buildNoResults()
                    : ListView.builder(
                        padding: const EdgeInsets.all(8),
                        itemCount: allDocs.length,
                        itemBuilder: (context, index) {
                          final data =
                              allDocs[index].data() as Map<String, dynamic>;
                          final docId = allDocs[index].id;
                          return _buildOrderTile(context, data, docId);
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  // --- مكونات الواجهة المعدلة ---

  Widget _buildOrderTile(
    BuildContext context,
    Map<String, dynamic> data,
    String id,
  ) {
    bool isClient = data.containsKey('orderDescription');
    String status = data['status'] ?? 'unknown';
    String deviceId = data['deviceId'] ?? 'unknown';

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        onTap: () {
          Map<String, dynamic> fullData = Map.from(data);
          fullData['orderId'] = id;
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => OrderDetailsPage(orderData: fullData),
            ),
          );
        },
        leading: CircleAvatar(
          backgroundColor: _getStatusColor(
            status,
          ).withAlpha((0.1 * 255).round()),
          child: Icon(
            isClient ? Icons.person : Icons.store,
            color: _getStatusColor(status),
          ),
        ),
        title: Text(
          isClient
              ? "طلب: ${data['orderDescription']}"
              : "محل: ${data['storeName']}",
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("العميل: ${data['customerName'] ?? 'بدون اسم'}"),
            Text(
              "الجهاز: ${deviceId.substring(0, min(deviceId.length, 10))}...",
              style: const TextStyle(fontSize: 10, color: Colors.grey),
            ),
          ],
        ),
        trailing: IconButton(
          icon: const Icon(Icons.block, color: Colors.redAccent),
          onPressed: () => _showBlockDialog(deviceId),
          tooltip: "حظر الجهاز",
        ),
      ),
    );
  }

  void _showBlockDialog(String deviceId) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("تأكيد الحظر"),
        content: Text(
          "هل تريد منع هذا الجهاز ($deviceId) من طلب أي أوردرات مستقبلاً؟",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("إلغاء"),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              _toggleBlockDevice(deviceId, true);
              Navigator.pop(context);
            },
            child: const Text(
              "حظر الآن",
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  // ... (باقي الـ Widgets الـ StatsHeader و الـ FilterBar والـ Helpers كما هي في كودك الأصلي)

  Widget _buildStatsHeader(int p, int a, int c) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 2)],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _statItem("معلق", p, Colors.orange),
          _statItem("مقبول", a, Colors.blue),
          _statItem("مكتمل", c, Colors.green),
        ],
      ),
    );
  }

  Widget _statItem(String label, int count, Color col) {
    return Column(
      children: [
        Text(
          count.toString(),
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: col,
          ),
        ),
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: Colors.black54),
        ),
      ],
    );
  }

  Widget _buildFilterBar() {
    return SizedBox(
      height: 55,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        children: [
          _filterChip('الكل', 'all', Colors.indigo),
          _filterChip('معلق', 'pending', Colors.orange),
          _filterChip('مقبول', 'accepted', Colors.blue),
          _filterChip('مكتمل', 'completed', Colors.green),
          _filterChip('ملغي', 'canceled', Colors.red),
        ],
      ),
    );
  }

  Widget _filterChip(String label, String status, Color color) {
    bool isSelected = _selectedStatus == status;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: ChoiceChip(
        label: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.black,
            fontSize: 12,
          ),
        ),
        selected: isSelected,
        selectedColor: color,
        onSelected: (val) => setState(() => _selectedStatus = status),
      ),
    );
  }

  Widget _buildDateBanner() {
    return Container(
      padding: const EdgeInsets.all(8),
      color: Colors.indigo.shade50,
      width: double.infinity,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            "من: ${_formatSimpleDate(_selectedDateRange!.start)} إلى: ${_formatSimpleDate(_selectedDateRange!.end)}",
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.indigo,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18),
            onPressed: () => setState(() => _selectedDateRange = null),
          ),
        ],
      ),
    );
  }

  Widget _buildNoResults() => const Center(
    child: Text(
      "لا توجد نتائج تطابق بحثك",
      style: TextStyle(color: Colors.grey),
    ),
  );

  Timestamp _getTimestamp(QueryDocumentSnapshot doc) =>
      _getTimestampFromData(doc.data() as Map<String, dynamic>);
  Timestamp _getTimestampFromData(Map<String, dynamic> data) =>
      data['createdAt'] ?? data['timestamp'] ?? Timestamp.now();
  Color _getStatusColor(String s) {
    if (s == 'pending') return Colors.orange;
    if (s == 'accepted') return Colors.blue;
    if (s == 'completed') return Colors.green;
    if (s == 'canceled') return Colors.red;
    return Colors.grey;
  }

  String _formatSimpleDate(DateTime dt) => "${dt.day}/${dt.month}/${dt.year}";
}
