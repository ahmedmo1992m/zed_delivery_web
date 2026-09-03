// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';

import 'cart_page.dart';
import '../services/cart_provider.dart';

// 🎨 الألوان الموحدة لهوية بنجز بناءً على الشعار الرسمي الجديد
class BngezTheme {
  static const Color primaryNavy = Color(0xFF0F172A); // كحلي غامق
  static const Color accentOrange = Color(0xFFFF6600); // برتقالي حيوي
  static const Color backgroundLight = Color(0xFFF8FAFC); // خلفية فاتحة ونظيفة
}

class StoreItemsPage extends StatefulWidget {
  final String storeId;
  final String storeName;
  final String storeAddress;
  final String storeRegion;
  final double profitPercentage;
  final String storePhone;

  const StoreItemsPage({
    super.key,
    required this.storeId,
    required this.storeName,
    required this.storeAddress,
    required this.storeRegion,
    required this.profitPercentage,
    required this.storePhone,
  });

  @override
  State<StoreItemsPage> createState() => _StoreItemsPageState();
}

class _StoreItemsPageState extends State<StoreItemsPage> {
  final Map<String, String?> _selectedSizes = {};
  final Map<String, List<Map<String, dynamic>>> _selectedAddons = {};
  final Map<String, double> _itemTotalPrices = {};

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.toLowerCase().trim();
      });
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // 🔍 دالة البحث الذكي للتعامل مع الأخطاء الإملائية البسيطة
  bool _isTypoMatched(String text, String query) {
    if (query.isEmpty) return true;
    if (text.contains(query)) return true;

    final queryWords = query.split(' ').where((w) => w.isNotEmpty);
    for (var qWord in queryWords) {
      if (text.contains(qWord)) return true;
    }

    int allowedErrors = query.length > 5 ? 2 : 1;

    for (var word in text.split(' ')) {
      if ((word.length - query.length).abs() <= allowedErrors) {
        int mismatches = 0;
        int minLen = word.length < query.length ? word.length : query.length;
        for (int i = 0; i < minLen; i++) {
          if (word[i] != query[i]) mismatches++;
        }
        mismatches += (word.length - query.length).abs();
        if (mismatches <= allowedErrors) return true;
      }
    }

    return false;
  }

  double _calculateItemPrice(
    String itemId,
    double basePrice,
    List<Map<String, dynamic>> sizes,
    List<Map<String, dynamic>> addons,
  ) {
    double adjustedBasePrice = basePrice * (1 + widget.profitPercentage);

    if (_selectedSizes[itemId] != null && sizes.isNotEmpty) {
      final selectedSizeData = sizes.firstWhere(
        (s) => s['name'] == _selectedSizes[itemId],
        orElse: () => {'price': basePrice},
      );
      double sizePrice = 0.0;
      if (selectedSizeData['price'] is num) {
        sizePrice = (selectedSizeData['price'] as num).toDouble();
      } else {
        sizePrice =
            double.tryParse(selectedSizeData['price']?.toString() ?? '') ?? 0.0;
      }
      adjustedBasePrice = sizePrice * (1 + widget.profitPercentage);
    }

    final addonsList = _selectedAddons[itemId] ?? [];
    final addonsPrice = addonsList.fold(0.0, (total, addon) {
      final priceValue = (addon['price'] is num)
          ? (addon['price'] as num).toDouble()
          : double.tryParse(addon['price']?.toString() ?? '') ?? 0.0;
      return total + priceValue * (1 + widget.profitPercentage);
    });

    return adjustedBasePrice + addonsPrice;
  }

  void _showZoomableImage(String imageUrl, String itemName) {
    if (imageUrl.isEmpty) return;

    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        pageBuilder: (BuildContext context, _, __) {
          return Scaffold(
            backgroundColor: Colors.black.withAlpha(217),
            appBar: AppBar(
              title: Text(
                itemName,
                style: const TextStyle(color: Colors.white),
              ),
              backgroundColor: const Color(0xFFFF6600),
              iconTheme: const IconThemeData(color: Colors.white),
            ),
            body: Center(
              child: InteractiveViewer(
                panEnabled: true,
                minScale: 0.8,
                maxScale: 4.0,
                clipBehavior: Clip.none,
                child: CachedNetworkImage(
                  imageUrl: imageUrl,
                  fit: BoxFit.contain,
                  placeholder: (_, __) => const Center(
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: BngezTheme.accentOrange,
                    ),
                  ),
                  errorWidget: (_, __, ___) =>
                      const Icon(Icons.broken_image, color: Colors.white),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _showItemDetailsDialog(
    String itemId,
    Map<String, dynamic> data,
    List<Map<String, dynamic>> sizes,
    List<Map<String, dynamic>> addons,
    String img,
    double basePrice,
  ) {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'ItemDetails',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, anim1, anim2) {
        return const SizedBox.shrink();
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return ScaleTransition(
          scale: CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
          child: FadeTransition(
            opacity: animation,
            child: ItemDetailsDialog(
              itemId: itemId,
              data: data,
              sizes: sizes,
              addons: addons,
              img: img,
              basePrice: basePrice,
              profitPercentage: widget.profitPercentage,
              parentSelectedSizes: _selectedSizes,
              parentSelectedAddons: _selectedAddons,
              parentItemTotalPrices: _itemTotalPrices,
              calculatePriceCallback: _calculateItemPrice,
              showZoomableImage: _showZoomableImage,
              storeId: widget.storeId,
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [BngezTheme.primaryNavy, Color(0xFF1E293B)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                widget.storeName,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            // ⭐ كبسولة تقييم المتجر اللحظية
            StreamBuilder<DocumentSnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('stores')
                  .doc(widget.storeId)
                  .snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData || !snapshot.data!.exists) {
                  return const SizedBox.shrink();
                }

                final storeData =
                    snapshot.data!.data() as Map<String, dynamic>? ?? {};

                final double avgRating =
                    (storeData['averageRating'] as num?)?.toDouble() ?? 0.0;
                final int ratingsCount =
                    (storeData['ratingsCount'] as num?)?.toInt() ?? 0;

                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(38),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: Colors.amber.withAlpha(100),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.star_rounded,
                        color: Colors.amber,
                        size: 18,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        avgRating > 0 ? avgRating.toStringAsFixed(1) : 'جديد',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      if (ratingsCount > 0) ...[
                        const SizedBox(width: 4),
                        Text(
                          '($ratingsCount)',
                          style: TextStyle(
                            color: Colors.white.withAlpha(180),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ],
        ),
        iconTheme: const IconThemeData(color: Colors.white),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [BngezTheme.backgroundLight, Colors.white],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'ابحث عن صنف...',
                  prefixIcon: const Icon(
                    Icons.search,
                    color: BngezTheme.primaryNavy,
                  ),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _searchController.clear();
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: 10,
                    horizontal: 16,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: Colors.black.withValues(alpha: 0.2),
                      width: 1,
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: Colors.black.withValues(alpha: 0.2),
                      width: 1,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: BngezTheme.accentOrange,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('store_items')
                    .where('store_id', isEqualTo: widget.storeId)
                    .snapshots(),
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Center(
                      child: CircularProgressIndicator(
                        color: BngezTheme.accentOrange,
                      ),
                    );
                  }

                  if (!snap.hasData || snap.data!.docs.isEmpty) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(20.0),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.fastfood, size: 80, color: Colors.grey),
                            SizedBox(height: 20),
                            Text(
                              'لا توجد أصناف متاحة في هذا المتجر حاليًا.',
                              style: TextStyle(
                                fontSize: 18,
                                color: Colors.grey,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  final docs = snap.data!.docs
                      .map(
                        (doc) => {
                          ...(doc.data() as Map<String, dynamic>),
                          'id': doc.id,
                        },
                      )
                      .toList();

                  // 🔍 تصفية العناصر باستخدام البحث الذكي المقاوم للأخطاء الإملائية
                  // 🔍 تصفية العناصر باستخدام البحث الذكي (الاسم، الوصف، والأحجام)
                  final filteredDocs = docs.where((data) {
                    final itemName =
                        data['name']?.toString().toLowerCase() ?? '';
                    final itemDesc =
                        data['description']?.toString().toLowerCase() ?? '';

                    // استخراج أسماء الأحجام وتحويلها لنص واحد أو فحصها
                    bool sizeMatched = false;
                    if (data['sizes'] is List) {
                      for (var sizeMap in (data['sizes'] as List)) {
                        final sizeName =
                            sizeMap['name']?.toString().toLowerCase() ?? '';
                        if (_searchQuery.isNotEmpty &&
                            _isTypoMatched(sizeName, _searchQuery)) {
                          sizeMatched = true;
                          break;
                        }
                      }
                    }

                    return _searchQuery.isEmpty ||
                        _isTypoMatched(itemName, _searchQuery) ||
                        _isTypoMatched(itemDesc, _searchQuery) ||
                        sizeMatched;
                  }).toList();

                  if (filteredDocs.isEmpty && _searchQuery.isNotEmpty) {
                    return const Center(
                      child: Text(
                        'لا توجد نتائج بحث مطابقة.',
                        style: TextStyle(color: Colors.grey),
                      ),
                    );
                  }

                  return GridView.builder(
                    controller: _scrollController,
                    key: const PageStorageKey('store_items_grid'),
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 180,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                          childAspectRatio: 0.72,
                        ),
                    itemCount: filteredDocs.length,
                    itemBuilder: (context, index) {
                      final data = filteredDocs[index];
                      final itemId = data['id']?.toString() ?? '';

                      if (!(data['available'] ?? true)) {
                        return const SizedBox.shrink();
                      }

                      _selectedSizes.putIfAbsent(itemId, () => null);
                      _selectedAddons.putIfAbsent(itemId, () => []);

                      final sizes = (data['sizes'] is List)
                          ? List<Map<String, dynamic>>.from(data['sizes'])
                          : <Map<String, dynamic>>[];
                      final addons = (data['addons'] is List)
                          ? List<Map<String, dynamic>>.from(data['addons'])
                          : <Map<String, dynamic>>[];
                      final img = data['image']?.toString() ?? '';
                      final basePrice = (data['price'] is num)
                          ? (data['price'] as num).toDouble()
                          : double.tryParse(data['price']?.toString() ?? '') ??
                                0.0;

                      final initialPrice = _calculateItemPrice(
                        itemId,
                        basePrice,
                        sizes,
                        addons,
                      );
                      _itemTotalPrices[itemId] = initialPrice;

                      return StoreItemCard(
                        key: ValueKey(itemId),
                        itemId: itemId,
                        data: data,
                        img: img,
                        basePrice: basePrice,
                        sizes: sizes,
                        addons: addons,
                        currentTotalPrice: initialPrice,
                        onTapCard: () => _showItemDetailsDialog(
                          itemId,
                          data,
                          sizes,
                          addons,
                          img,
                          basePrice,
                        ),
                        showZoomableImage: _showZoomableImage,
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: Builder(
        builder: (context) {
          final cart = Provider.of<CartProvider>(context);
          return cart.itemCount > 0
              ? FloatingActionButton.extended(
                  onPressed: () async {
                    final firstStoreId = cart.currentStoreId;
                    if (firstStoreId == null) return;

                    final doc = await FirebaseFirestore.instance
                        .collection('stores')
                        .doc(firstStoreId)
                        .get();

                    if (!mounted) return;
                    final data = doc.data();
                    double storeLat = 0.0;
                    double storeLng = 0.0;

                    if (data?['location'] != null) {
                      final location =
                          data!['location'] as Map<String, dynamic>;
                      storeLat = (location['lat'] ?? 0.0).toDouble();
                      storeLng = (location['lng'] ?? 0.0).toDouble();
                    }

                    if (!mounted) return;
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => CartPage(
                          storeLatitude: storeLat,
                          storeLongitude: storeLng,
                          storeName: widget.storeName,
                          storeAddress: widget.storeAddress,
                          storeRegion: widget.storeRegion,
                          profitPercentage: widget.profitPercentage,
                          storePhone: widget.storePhone,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.shopping_cart, color: Colors.white),
                  label: Text(
                    'السلة (${cart.itemCount}) - ${cart.totalAmount.toStringAsFixed(2)} جنيه',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  backgroundColor: BngezTheme.accentOrange,
                )
              : const SizedBox.shrink();
        },
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    );
  }
}

class StoreItemCard extends StatelessWidget {
  final String itemId;
  final Map<String, dynamic> data;
  final String img;
  final double basePrice;
  final List<Map<String, dynamic>> sizes;
  final List<Map<String, dynamic>> addons;
  final double currentTotalPrice;
  final VoidCallback onTapCard;
  final void Function(String, String) showZoomableImage;

  const StoreItemCard({
    super.key,
    required this.itemId,
    required this.data,
    required this.img,
    required this.basePrice,
    required this.sizes,
    required this.addons,
    required this.currentTotalPrice,
    required this.onTapCard,
    required this.showZoomableImage,
  });

  @override
  Widget build(BuildContext context) {
    final itemName = data['name']?.toString() ?? 'منتج بدون اسم';
    final bool hasNoOptions = sizes.isEmpty && addons.isEmpty;

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTapCard,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 6,
              offset: const Offset(0, 3),
            ),
          ],
          border: Border.all(color: Colors.grey.shade200, width: 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 5,
              child: Stack(
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(16),
                    ),
                    child: img.isNotEmpty
                        ? CachedNetworkImage(
                            imageUrl: img,
                            fit: BoxFit.cover,
                            width: double.infinity,
                            height: double.infinity,
                            placeholder: (_, __) => Container(
                              color: Colors.grey.shade100,
                              child: const Center(
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: BngezTheme.accentOrange,
                                  ),
                                ),
                              ),
                            ),
                            errorWidget: (_, __, ___) => Container(
                              color: Colors.grey.shade200,
                              child: const Icon(
                                Icons.fastfood,
                                color: Colors.grey,
                              ),
                            ),
                          )
                        : Container(
                            color: Colors.grey.shade200,
                            child: const Icon(
                              Icons.fastfood,
                              color: Colors.grey,
                            ),
                          ),
                  ),
                  Positioned(
                    top: 6,
                    left: 6,
                    child: InkWell(
                      onTap: () => showZoomableImage(img, itemName),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.5),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.zoom_in,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 4,
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      itemName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: BngezTheme.primaryNavy,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      data['description']?.toString() ?? '',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade600,
                        height: 1.2,
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            '${currentTotalPrice.toStringAsFixed(2)} ج',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: BngezTheme.accentOrange,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        hasNoOptions
                            ? InkWell(
                                onTap: () async {
                                  final cart = Provider.of<CartProvider>(
                                    context,
                                    listen: false,
                                  );

                                  if (cart.itemCount > 0 &&
                                      cart.currentStoreId != data['store_id']) {
                                    final confirm = await showDialog<bool>(
                                      context: context,
                                      builder: (ctx) => AlertDialog(
                                        title: const Text("تغيير المتجر"),
                                        content: const Text(
                                          "السلة تحتوي على منتجات من متجر آخر.\nهل تريد مسح السلة وإضافة هذا المنتج؟",
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.of(ctx).pop(false),
                                            child: const Text("إلغاء"),
                                          ),
                                          ElevatedButton(
                                            onPressed: () =>
                                                Navigator.of(ctx).pop(true),
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: Colors.red,
                                            ),
                                            child: const Text(
                                              "نعم، امسح السلة",
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                    if (confirm != true) return;
                                    cart.clearCart();
                                  }

                                  final cartItem = CartItem(
                                    id: itemId,
                                    name: itemName,
                                    price: currentTotalPrice,
                                    imageUrl: img,
                                    storeId: data['store_id']?.toString() ?? '',
                                    size: null,
                                    addons: [],
                                  );

                                  cart.addItem(cartItem);

                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        '✅ تمت إضافة المنتج إلى السلة',
                                      ),
                                      backgroundColor: Colors.green,
                                      duration: Duration(seconds: 1),
                                    ),
                                  );
                                },
                                child: Container(
                                  padding: const EdgeInsets.all(7),
                                  decoration: BoxDecoration(
                                    color: Colors.green.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Icon(
                                    Icons.add,
                                    size: 20,
                                    color: Colors.green,
                                  ),
                                ),
                              )
                            : Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: BngezTheme.accentOrange.withValues(
                                    alpha: 0.12,
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(
                                  Icons.keyboard_return,
                                  size: 16,
                                  color: BngezTheme.primaryNavy,
                                ),
                              ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ItemDetailsDialog extends StatefulWidget {
  final String itemId;
  final Map<String, dynamic> data;
  final List<Map<String, dynamic>> sizes;
  final List<Map<String, dynamic>> addons;
  final String img;
  final double basePrice;
  final double profitPercentage;
  final Map<String, String?> parentSelectedSizes;
  final Map<String, List<Map<String, dynamic>>> parentSelectedAddons;
  final Map<String, double> parentItemTotalPrices;
  final double Function(
    String,
    double,
    List<Map<String, dynamic>>,
    List<Map<String, dynamic>>,
  )
  calculatePriceCallback;
  final void Function(String, String) showZoomableImage;
  final String storeId;

  const ItemDetailsDialog({
    super.key,
    required this.itemId,
    required this.data,
    required this.sizes,
    required this.addons,
    required this.img,
    required this.basePrice,
    required this.profitPercentage,
    required this.parentSelectedSizes,
    required this.parentSelectedAddons,
    required this.parentItemTotalPrices,
    required this.calculatePriceCallback,
    required this.showZoomableImage,
    required this.storeId,
  });

  @override
  State<ItemDetailsDialog> createState() => _ItemDetailsDialogState();
}

class _ItemDetailsDialogState extends State<ItemDetailsDialog> {
  late String? _localSelectedSize;
  late List<Map<String, dynamic>> _localSelectedAddons;
  late double _currentTotalPrice;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _localSelectedSize = widget.parentSelectedSizes[widget.itemId];
    _localSelectedAddons = List<Map<String, dynamic>>.from(
      widget.parentSelectedAddons[widget.itemId] ?? [],
    );
    _currentTotalPrice = widget.calculatePriceCallback(
      widget.itemId,
      widget.basePrice,
      widget.sizes,
      widget.addons,
    );
  }

  void _updatePriceAndParent() {
    widget.parentSelectedSizes[widget.itemId] = _localSelectedSize;
    widget.parentSelectedAddons[widget.itemId] =
        List<Map<String, dynamic>>.from(_localSelectedAddons);

    final newPrice = widget.calculatePriceCallback(
      widget.itemId,
      widget.basePrice,
      widget.sizes,
      widget.addons,
    );

    setState(() {
      _currentTotalPrice = newPrice;
      if (_localSelectedSize != null) {
        _errorMessage = null;
      }
    });
    widget.parentItemTotalPrices[widget.itemId] = newPrice;
  }

  void _onSelectSize(String sizeName) {
    setState(() {
      _localSelectedSize = sizeName;
      _updatePriceAndParent();
    });
  }

  void _onToggleAddon(String addonName, double addonPrice) {
    setState(() {
      final exists = _localSelectedAddons.any((a) => a['name'] == addonName);
      if (exists) {
        _localSelectedAddons.removeWhere((a) => a['name'] == addonName);
      } else {
        _localSelectedAddons.add({'name': addonName, 'price': addonPrice});
      }
      _updatePriceAndParent();
    });
  }

  @override
  Widget build(BuildContext context) {
    final cart = Provider.of<CartProvider>(context, listen: false);
    final itemName = widget.data['name']?.toString() ?? 'منتج بدون اسم';
    final description = widget.data['description']?.toString() ?? '';

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Container(
          width: MediaQuery.of(context).size.width * 0.9,
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85,
          ),
          child: Column(
            children: [
              Stack(
                children: [
                  InkWell(
                    onTap: () => widget.showZoomableImage(widget.img, itemName),
                    child: Container(
                      height: 180,
                      width: double.infinity,
                      color: Colors.grey.shade100,
                      child: widget.img.isNotEmpty
                          ? CachedNetworkImage(
                              imageUrl: widget.img,
                              fit: BoxFit.cover,
                            )
                          : const Icon(
                              Icons.fastfood,
                              size: 60,
                              color: Colors.grey,
                            ),
                    ),
                  ),
                  Positioned(
                    top: 10,
                    right: 10,
                    child: CircleAvatar(
                      backgroundColor: Colors.black54,
                      child: IconButton(
                        icon: const Icon(Icons.close, color: Colors.white),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ),
                  ),
                ],
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        itemName,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: BngezTheme.primaryNavy,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'السعر الإجمالي: ${_currentTotalPrice.toStringAsFixed(2)} جنيه',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: BngezTheme.accentOrange,
                        ),
                      ),
                      if (description.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          description,
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey.shade700,
                            height: 1.4,
                          ),
                        ),
                      ],
                      if (widget.sizes.isNotEmpty) ...[
                        const SizedBox(height: 20),
                        const Row(
                          children: [
                            Text(
                              'اختر ما يناسبك من القائمة:',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                color: BngezTheme.primaryNavy,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: widget.sizes.map((s) {
                            final sizeName = s['name']?.toString() ?? '';
                            final sizePrice = (s['price'] is num)
                                ? (s['price'] as num).toDouble()
                                : double.tryParse(
                                        s['price']?.toString() ?? '',
                                      ) ??
                                      0.0;
                            final finalPrice =
                                (sizePrice * (1 + widget.profitPercentage))
                                    .toStringAsFixed(2);
                            final isSelected = _localSelectedSize == sizeName;

                            return ChoiceChip(
                              label: Text('$sizeName ($finalPrice ج)'),
                              selected: isSelected,
                              selectedColor: BngezTheme.accentOrange,
                              backgroundColor: const Color(0xFFEEEEEE),
                              labelStyle: TextStyle(
                                color: isSelected
                                    ? Colors.white
                                    : BngezTheme.primaryNavy,
                                fontWeight: FontWeight.bold,
                              ),
                              onSelected: (_) => _onSelectSize(sizeName),
                            );
                          }).toList(),
                        ),
                      ],
                      if (widget.addons.isNotEmpty) ...[
                        const SizedBox(height: 20),
                        const Text(
                          'الإضافات الاختيارية:',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            color: BngezTheme.primaryNavy,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...widget.addons.map((a) {
                          final addonName = a['name']?.toString() ?? '';
                          final addonPrice = (a['price'] is num)
                              ? (a['price'] as num).toDouble()
                              : double.tryParse(a['price']?.toString() ?? '') ??
                                    0.0;
                          final isSelected = _localSelectedAddons.any(
                            (addon) => addon['name'] == addonName,
                          );

                          return CheckboxListTile(
                            activeColor: BngezTheme.accentOrange,
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            title: Text(
                              '$addonName (${(addonPrice * (1 + widget.profitPercentage)).toStringAsFixed(2)} جنيه)',
                              style: const TextStyle(
                                fontSize: 14,
                                color: BngezTheme.primaryNavy,
                              ),
                            ),
                            value: isSelected,
                            onChanged: (_) =>
                                _onToggleAddon(addonName, addonPrice),
                          );
                        }),
                      ],
                    ],
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 4,
                      offset: const Offset(0, -2),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_errorMessage != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.red.shade200),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.error_outline,
                              color: Colors.red,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: const TextStyle(
                                  color: Colors.red,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        icon: const Icon(
                          Icons.add_shopping_cart,
                          color: Colors.white,
                        ),
                        label: Text(
                          'أضف للسلة - ${_currentTotalPrice.toStringAsFixed(2)} ج',
                          style: const TextStyle(
                            fontSize: 16,
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: BngezTheme.accentOrange,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: () async {
                          if (widget.sizes.isNotEmpty &&
                              (_localSelectedSize == null ||
                                  _localSelectedSize!.isEmpty)) {
                            setState(() {
                              _errorMessage =
                                  'من فضلك اختر ما يناسبك من القائمة أولاً لإتمام الإضافة!';
                            });
                            return;
                          }

                          final selectedAddonsCopy = _localSelectedAddons
                              .map((addon) => Map<String, dynamic>.from(addon))
                              .toList();
                          final selectedSizeCopy = _localSelectedSize;

                          final cartItem = CartItem(
                            id: widget.itemId,
                            name: itemName,
                            price: _currentTotalPrice,
                            imageUrl: widget.img,
                            storeId: widget.storeId,
                            size: selectedSizeCopy,
                            addons: selectedAddonsCopy,
                          );

                          if (cart.itemCount > 0 &&
                              cart.currentStoreId != widget.storeId) {
                            final confirm = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text("تغيير المتجر"),
                                content: const Text(
                                  "السلة تحتوي على منتجات من متجر آخر.\nهل تريد مسح السلة وإضافة هذا المنتج؟",
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(ctx).pop(false),
                                    child: const Text("إلغاء"),
                                  ),
                                  ElevatedButton(
                                    onPressed: () =>
                                        Navigator.of(ctx).pop(true),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.red,
                                    ),
                                    child: const Text("نعم، امسح السلة"),
                                  ),
                                ],
                              ),
                            );
                            if (confirm != true) return;
                            cart.clearCart();
                          }

                          cart.addItem(cartItem);
                          Navigator.of(context).pop();

                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('✅ تمت إضافة المنتج إلى السلة'),
                              backgroundColor: Colors.green,
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
