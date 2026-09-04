// ignore_for_file: use_build_context_synchronously
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../profile_page.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'dart:async';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';
import '../../cart_page.dart';
import '../../store_items_page.dart';
import 'package:latlong2/latlong.dart' as latlong;
import '../../services/cart_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:math';
import 'package:geolocator/geolocator.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'recent_orders_page.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:zed/login_page.dart';
import 'package:photo_view/photo_view.dart';
import 'package:http/http.dart' as http;
import 'dart:io';
import 'package:animated_text_kit/animated_text_kit.dart';
import 'package:string_similarity/string_similarity.dart';

// دالة خلفية لفك تشفير البيانات لعدم تجميد الواجهة على الهواتف الضعيفة
List<dynamic> _parseCacheInBackground(List<String> rawJsonList) {
  final List storesListDecoded = jsonDecode(rawJsonList[0]);
  final List categoriesListDecoded = jsonDecode(rawJsonList[1]);
  final List offersListDecoded = jsonDecode(rawJsonList[2]);
  final List itemsListDecoded = jsonDecode(rawJsonList[3]);

  final cachedStores = storesListDecoded.map((e) => Store.fromJson(e)).toList();
  final cachedCategories = categoriesListDecoded
      .map((e) => Category.fromJson(e))
      .toList();
  final cachedOffers = offersListDecoded.map((e) => Offer.fromJson(e)).toList();
  final cachedItems = itemsListDecoded.map((e) => Item.fromJson(e)).toList();

  return [cachedStores, cachedCategories, cachedOffers, cachedItems];
}

class AppTheme {
  static const Color primaryNavy = Color(0xFF0F172A);
  static const Color accentOrange = Color(0xFFFF6600);
  static const Color lightBackground = Color(0xFFF8FAFC);
  static const Color cardSurface = Colors.white;
  static const Color textDark = Color(0xFF1E293B);
  static const Color textMuted = Color(0xFF64748B);
}

class ItemCard extends StatefulWidget {
  final Item item;

  const ItemCard({super.key, required this.item});

  @override
  State<ItemCard> createState() => _ItemCardState();
}

class _ItemCardState extends State<ItemCard>
    with AutomaticKeepAliveClientMixin {
  int selectedSizeIndex = -1;
  final Set<int> selectedAddons = {};

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);

    double currentPrice = widget.item.price;
    if (selectedSizeIndex >= 0) {
      currentPrice = widget.item.sizes[selectedSizeIndex].price;
    }

    return RepaintBoundary(
      child: Card(
        child: Column(
          children: [
            Text(widget.item.name),
            Text('${currentPrice.toStringAsFixed(2)} جنيه'),
            Wrap(
              spacing: 8,
              children: List.generate(widget.item.sizes.length, (i) {
                final size = widget.item.sizes[i];
                return ChoiceChip(
                  label: Text(size.name),
                  selected: selectedSizeIndex == i,
                  onSelected: (_) {
                    setState(() {
                      selectedSizeIndex = i;
                    });
                  },
                );
              }),
            ),
          ],
        ),
      ),
    );
  }
}

class BannerData {
  final dynamic item;
  final Store? store;

  BannerData({required this.item, this.store});
}

class Store {
  final String id;
  final String storeName;
  final String storeRegion;
  final String logoUrl;
  final double latitude;
  final double longitude;
  final double averageRating;
  final int ratingsCount;
  final bool isOpen;
  final double profitPercentage;
  final String phone;
  final String address;
  final String openTime;
  final String closeTime;

  Store({
    required this.id,
    required this.storeName,
    required this.storeRegion,
    required this.logoUrl,
    required this.latitude,
    required this.longitude,
    required this.averageRating,
    required this.ratingsCount,
    required this.isOpen,
    this.profitPercentage = 0.0,
    this.phone = '',
    required this.address,
    this.openTime = '',
    this.closeTime = '',
  });

  factory Store.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};

    return Store(
      id: doc.id,
      storeName: data['storeName']?.toString() ?? 'محل غير معروف',
      storeRegion: data['storeRegion']?.toString() ?? '',
      address: data['address'] ?? '',
      logoUrl: data['logoUrl']?.toString() ?? '',
      latitude: _toDouble(data['location']?['lat']),
      longitude: _toDouble(data['location']?['lng']),
      averageRating: _toDouble(data['averageRating']),
      ratingsCount: data['ratingsCount'] is int ? data['ratingsCount'] : 0,
      isOpen: data['isOpen'] == true,
      profitPercentage: _toDouble(data['profitPercentage']),
      phone: data['phone']?.toString() ?? '',
      openTime: data['openTime']?.toString() ?? '',
      closeTime: data['closeTime']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'storeName': storeName,
    'storeRegion': storeRegion,
    'logoUrl': logoUrl,
    'latitude': latitude,
    'longitude': longitude,
    'averageRating': averageRating,
    'ratingsCount': ratingsCount,
    'isOpen': isOpen,
    'profitPercentage': profitPercentage,
    'phone': phone,
    'address': address,
    'openTime': openTime,
    'closeTime': closeTime,
  };

  factory Store.fromJson(Map<String, dynamic> json) {
    return Store(
      id: json['id'] ?? '',
      storeName: json['storeName'] ?? '',
      storeRegion: json['storeRegion'] ?? '',
      logoUrl: json['logoUrl'] ?? '',
      latitude: _toDouble(json['latitude']),
      longitude: _toDouble(json['longitude']),
      averageRating: _toDouble(json['averageRating']),
      ratingsCount: json['ratingsCount'] ?? 0,
      isOpen: json['isOpen'] ?? false,
      profitPercentage: _toDouble(json['profitPercentage']),
      phone: json['phone'] ?? '',
      address: json['address'] ?? '',
      openTime: json['openTime'] ?? '',
      closeTime: json['closeTime'] ?? '',
    );
  }
}

double _toDouble(dynamic v) {
  if (v == null) return 0.0;
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? 0.0;
  return 0.0;
}

class SizeOption {
  final String name;
  final double price;
  SizeOption({required this.name, required this.price});
  factory SizeOption.fromMap(Map<String, dynamic> m) {
    return SizeOption(
      name: (m['name'] ?? '').toString(),
      price: _toDouble(m['price']),
    );
  }

  Map<String, dynamic> toJson() => {'name': name, 'price': price};
  factory SizeOption.fromJson(Map<String, dynamic> json) {
    return SizeOption(
      name: json['name'] ?? '',
      price: _toDouble(json['price']),
    );
  }
}

class AddonOption {
  final String name;
  final double price;
  AddonOption({required this.name, required this.price});
  factory AddonOption.fromMap(Map<String, dynamic> m) {
    return AddonOption(
      name: (m['name'] ?? '').toString(),
      price: _toDouble(m['price']),
    );
  }

  Map<String, dynamic> toJson() => {'name': name, 'price': price};
  factory AddonOption.fromJson(Map<String, dynamic> json) {
    return AddonOption(
      name: json['name'] ?? '',
      price: _toDouble(json['price']),
    );
  }
}

class Item {
  final String id;
  final String storeId;
  final String name;
  final String description;
  final double price;
  final double? discount;
  final String? quantity;
  final String? priceUnit;
  final List<String> image;
  final List<AddonOption> addons;
  final List<SizeOption> sizes;
  final String category;
  final bool available;

  Item({
    required this.id,
    required this.storeId,
    required this.name,
    required this.description,
    required this.price,
    this.discount,
    this.quantity,
    this.priceUnit,
    required this.image,
    required this.addons,
    required this.sizes,
    required this.category,
    required this.available,
  });

  factory Item.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>?;

    final images = data?['image'];
    List<String> imageList = [];
    if (images is String && images.isNotEmpty) {
      imageList = [images];
    } else if (images is List) {
      imageList = images.whereType<String>().toList();
    }

    List<SizeOption> sizesList = [];
    final rawSizes = data?['sizes'];
    if (rawSizes is List) {
      for (var e in rawSizes) {
        if (e is Map) {
          sizesList.add(SizeOption.fromMap(Map<String, dynamic>.from(e)));
        }
      }
    }

    List<AddonOption> addonsList = [];
    final rawAddons = data?['addons'];
    if (rawAddons is List) {
      for (var e in rawAddons) {
        if (e is Map) {
          addonsList.add(AddonOption.fromMap(Map<String, dynamic>.from(e)));
        }
      }
    }

    return Item(
      id: doc.id,
      storeId: data?['store_id'] as String? ?? '',
      name: data?['name'] as String? ?? 'منتج غير معروف',
      description: data?['description'] as String? ?? '',
      price: _toDouble(data?['price']),
      discount: (data?['discount'] != null)
          ? _toDouble(data?['discount'])
          : null,
      quantity: data?['quantity'] as String?,
      priceUnit: data?['priceUnit'] as String? ?? 'جنيه',
      image: imageList,
      addons: addonsList,
      sizes: sizesList,
      category: data?['category_id'] as String? ?? '',
      available: data?['available'] ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'store_id': storeId,
    'name': name,
    'description': description,
    'price': price,
    'discount': discount,
    'quantity': quantity,
    'priceUnit': priceUnit,
    'image': image,
    'addons': addons.map((a) => a.toJson()).toList(),
    'sizes': sizes.map((s) => s.toJson()).toList(),
    'category_id': category,
    'available': available,
  };

  factory Item.fromJson(Map<String, dynamic> json) {
    final images = json['image'];
    List<String> imageList = [];
    if (images is List) {
      imageList = images.whereType<String>().toList();
    }

    List<SizeOption> sizesList = [];
    final rawSizes = json['sizes'];
    if (rawSizes is List) {
      for (var e in rawSizes) {
        if (e is Map) {
          sizesList.add(SizeOption.fromJson(Map<String, dynamic>.from(e)));
        }
      }
    }

    List<AddonOption> addonsList = [];
    final rawAddons = json['addons'];
    if (rawAddons is List) {
      for (var e in rawAddons) {
        if (e is Map) {
          addonsList.add(AddonOption.fromJson(Map<String, dynamic>.from(e)));
        }
      }
    }

    return Item(
      id: json['id'] ?? '',
      storeId: json['store_id'] ?? '',
      name: json['name'] ?? 'منتج غير معروف',
      description: json['description'] ?? '',
      price: _toDouble(json['price']),
      discount: json['discount'] != null ? _toDouble(json['discount']) : null,
      quantity: json['quantity'],
      priceUnit: json['priceUnit'] ?? 'جنيه',
      image: imageList,
      addons: addonsList,
      sizes: sizesList,
      category: json['category_id'] ?? '',
      available: json['available'] ?? false,
    );
  }
}

class Category {
  final String id;
  final String name;
  final String imageUrl;

  Category({required this.id, required this.name, required this.imageUrl});

  factory Category.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>?;
    return Category(
      id: doc.id,
      name: data?['name'] ?? 'قسم غير معروف',
      imageUrl: data?['image'] ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'imageUrl': imageUrl,
  };

  factory Category.fromJson(Map<String, dynamic> json) {
    return Category(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      imageUrl: json['imageUrl'] ?? '',
    );
  }
}

class Offer {
  final String id;
  final String storeId;
  final String title;
  final String description;
  final String? imageUrl;
  final bool active;
  final DateTime? startDate;
  final DateTime? endDate;

  Offer({
    required this.id,
    required this.storeId,
    required this.title,
    required this.description,
    this.imageUrl,
    required this.active,
    this.startDate,
    this.endDate,
  });

  factory Offer.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>?;
    final startDateTimestamp = data?['start_date'] as Timestamp?;
    final endDateTimestamp = data?['end_date'] as Timestamp?;

    return Offer(
      id: doc.id,
      storeId: data?['store_id'] ?? '',
      title: data?['title'] ?? 'عرض خاص',
      description: data?['description'] ?? '',
      imageUrl: data?['image_url'],
      active: data?['active'] ?? false,
      startDate: startDateTimestamp?.toDate(),
      endDate: endDateTimestamp?.toDate(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'store_id': storeId,
    'title': title,
    'description': description,
    'image_url': imageUrl,
    'active': active,
    'start_date': startDate?.toIso8601String(),
    'end_date': endDate?.toIso8601String(),
  };

  factory Offer.fromJson(Map<String, dynamic> json) {
    return Offer(
      id: json['id'] ?? '',
      storeId: json['store_id'] ?? '',
      title: json['title'] ?? 'عرض خاص',
      description: json['description'] ?? '',
      imageUrl: json['image_url'],
      active: json['active'] ?? false,
      startDate: json['start_date'] != null
          ? DateTime.tryParse(json['start_date'])
          : null,
      endDate: json['end_date'] != null
          ? DateTime.tryParse(json['end_date'])
          : null,
    );
  }
}

class MarketplacePage extends StatefulWidget {
  const MarketplacePage({super.key, this.userLocation});
  final latlong.LatLng? userLocation;

  @override
  State<MarketplacePage> createState() => _MarketplacePageState();
}

class _MarketplacePageState extends State<MarketplacePage>
    with AutomaticKeepAliveClientMixin {
  String? customerId;
  String? userType;
  bool isLoggedIn = false;
  double _maxDeliveryDistance = 7.0;
  double? userLat;
  double? userLng;
  bool _isLocationError = false;

  final Map<String, double> _storeDistances = {};

  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  String? _selectedCategoryId;
  final PageController _pageController = PageController();
  Timer? _timer;

  late Future<List<dynamic>> _marketDataFuture;

  @override
  void initState() {
    super.initState();
    _fetchAppSettings();
    _loadUserData();
    _startBannerAutoScroll();
    _marketDataFuture = _fetchMarketDataWithCache();
  }

  void _retryFetchingData() {
    setState(() {
      _marketDataFuture = _fetchMarketDataFromNetwork();
    });
  }

  void _updateStoreDistances(List<Store> stores) {
    if (userLat == null || userLng == null) return;
    _storeDistances.clear();
    for (var store in stores) {
      _storeDistances[store.id] = _calculateDistance(
        userLat!,
        userLng!,
        store.latitude,
        store.longitude,
      );
    }
  }

  // --- أضف هذه الدالة في أي مكان مناسب داخل الكلاس ---
  Future<void> _fetchAppSettings() async {
    try {
      DocumentSnapshot configDoc = await FirebaseFirestore.instance
          .collection('settings')
          .doc('app_config')
          .get();

      if (configDoc.exists) {
        final data = configDoc.data() as Map<String, dynamic>?;
        if (data != null && data['max_delivery_distance'] != null) {
          setState(() {
            _maxDeliveryDistance = _toDouble(data['max_delivery_distance']);
          });
        }
      }
    } catch (e) {
      debugPrint("Error fetching app config: $e");
    }
  }

  Future<void> _loadUserData() async {
    final user = FirebaseAuth.instance.currentUser;
    final prefs = await SharedPreferences.getInstance();

    if (user != null) {
      customerId = user.uid;
    } else {
      customerId = prefs.getString('customer_id');
    }

    userType = prefs.getString('userType');
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _getUserLocation() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          setState(() {
            _isLocationError = true;
          });
        }
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (mounted) {
            setState(() {
              _isLocationError = true;
            });
          }
          return;
        }
      }
      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() {
            _isLocationError = true;
          });
        }
        return;
      }

      Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      if (mounted) {
        setState(() {
          userLat = position.latitude;
          userLng = position.longitude;
          _isLocationError = false;
        });
      }
    } catch (e) {
      debugPrint("Location error: $e");
      if (mounted) {
        setState(() {
          _isLocationError = true;
        });
      }
    }
  }

  Future<List<dynamic>> _fetchMarketDataWithCache() async {
    if (widget.userLocation != null) {
      userLat = widget.userLocation!.latitude;
      userLng = widget.userLocation!.longitude;
    } else if (userLat == null || userLng == null) {
      await _getUserLocation();
    }

    final prefs = await SharedPreferences.getInstance();
    final cachedStoresJson = prefs.getString('cached_stores');
    final cachedCategoriesJson = prefs.getString('cached_categories');
    final cachedOffersJson = prefs.getString('cached_offers');
    final cachedItemsJson = prefs.getString('cached_items');

    if (cachedStoresJson != null &&
        cachedCategoriesJson != null &&
        cachedOffersJson != null &&
        cachedItemsJson != null) {
      try {
        final parsedData = await compute(_parseCacheInBackground, [
          cachedStoresJson,
          cachedCategoriesJson,
          cachedOffersJson,
          cachedItemsJson,
        ]);

        final cachedStores = parsedData[0] as List<Store>;
        final cachedCategories = parsedData[1] as List<Category>;
        final cachedOffers = parsedData[2] as List<Offer>;
        final cachedItems = parsedData[3] as List<Item>;

        _updateStoreDistances(cachedStores);
        _backgroundSyncCache();

        return [cachedStores, cachedCategories, cachedOffers, cachedItems];
      } catch (e) {
        debugPrint("Error reading cache: $e");
      }
    }

    return await _fetchMarketDataFromNetwork();
  }

  Future<List<dynamic>> _fetchMarketDataFromNetwork() async {
    try {
      if (widget.userLocation != null) {
        userLat = widget.userLocation!.latitude;
        userLng = widget.userLocation!.longitude;
      } else if (userLat == null || userLng == null) {
        await _getUserLocation();
      }

      final results = await Future.wait([
        FirebaseFirestore.instance.collection('stores').get(),
        FirebaseFirestore.instance
            .collection('offers')
            .orderBy('createdAt', descending: true)
            .limit(30)
            .get(),
        FirebaseFirestore.instance.collection('categories').get(),
        FirebaseFirestore.instance
            .collection('store_items')
            .where('available', isEqualTo: true)
            .get(),
      ]);

      final prefs = await SharedPreferences.getInstance();
      final stores = (results[0] as QuerySnapshot).docs
          .map((doc) => Store.fromFirestore(doc))
          .toList();
      final offers = (results[1] as QuerySnapshot).docs
          .map((doc) => Offer.fromFirestore(doc))
          .toList();
      final categories = (results[2] as QuerySnapshot).docs
          .map((doc) => Category.fromFirestore(doc))
          .toList();
      final items = (results[3] as QuerySnapshot).docs
          .map((doc) => Item.fromFirestore(doc))
          .toList();

      _updateStoreDistances(stores);

      await prefs.setString(
        'cached_stores',
        jsonEncode(stores.map((s) => s.toJson()).toList()),
      );
      await prefs.setString(
        'cached_categories',
        jsonEncode(categories.map((c) => c.toJson()).toList()),
      );
      await prefs.setString(
        'cached_offers',
        jsonEncode(offers.map((o) => o.toJson()).toList()),
      );
      await prefs.setString(
        'cached_items',
        jsonEncode(items.map((i) => i.toJson()).toList()),
      );

      return [stores, categories, offers, items];
    } catch (e) {
      debugPrint("Error fetching market data from network: $e");
      rethrow;
    }
  }

  void _backgroundSyncCache() async {
    try {
      final results = await Future.wait([
        FirebaseFirestore.instance.collection('stores').get(),
        FirebaseFirestore.instance
            .collection('offers')
            .orderBy('createdAt', descending: true)
            .limit(30)
            .get(),
        FirebaseFirestore.instance.collection('categories').get(),
        FirebaseFirestore.instance
            .collection('store_items')
            .where('available', isEqualTo: true)
            .get(),
      ]);

      final prefs = await SharedPreferences.getInstance();
      final stores = (results[0] as QuerySnapshot).docs
          .map((doc) => Store.fromFirestore(doc))
          .toList();
      final offers = (results[1] as QuerySnapshot).docs
          .map((doc) => Offer.fromFirestore(doc))
          .toList();
      final categories = (results[2] as QuerySnapshot).docs
          .map((doc) => Category.fromFirestore(doc))
          .toList();
      final items = (results[3] as QuerySnapshot).docs
          .map((doc) => Item.fromFirestore(doc))
          .toList();

      _updateStoreDistances(stores);

      await prefs.setString(
        'cached_stores',
        jsonEncode(stores.map((s) => s.toJson()).toList()),
      );
      await prefs.setString(
        'cached_categories',
        jsonEncode(categories.map((c) => c.toJson()).toList()),
      );
      await prefs.setString(
        'cached_offers',
        jsonEncode(offers.map((o) => o.toJson()).toList()),
      );
      await prefs.setString(
        'cached_items',
        jsonEncode(items.map((i) => i.toJson()).toList()),
      );
    } catch (e) {
      debugPrint("Background sync failed: $e");
    }
  }

  Future<List<BannerData>> _fetchBannersData(
    List<Offer> offersList,
    Map<String, Store> storesMap,
  ) async {
    if (userLat == null || userLng == null) {
      await _getUserLocation();
    }
    if (userLat == null || userLng == null) return [];

    final customerLat = userLat!;
    final customerLng = userLng!;

    final offers = offersList
        .where(
          (offer) =>
              offer.active &&
              offer.startDate != null &&
              offer.endDate != null &&
              offer.endDate!.isAfter(DateTime.now()) &&
              offer.startDate!.isBefore(DateTime.now()),
        )
        .toList();

    List<BannerData> banners = [];

    for (var offer in offers) {
      final store = storesMap[offer.storeId];
      if (store != null) {
        final distance =
            _storeDistances[store.id] ??
            Geolocator.distanceBetween(
                  customerLat,
                  customerLng,
                  store.latitude,
                  store.longitude,
                ) /
                1000;

        // استبدل الـ 7.0 بمتغير _maxDeliveryDistance
        if (distance <= _maxDeliveryDistance) {
          banners.add(BannerData(item: offer, store: store));
        }
      }
    }

    final storeIdsWithOffers = offers.map((o) => o.storeId).toSet();
    final storesWithoutOffers = storesMap.values.where(
      (s) => !storeIdsWithOffers.contains(s.id),
    );

    for (var store in storesWithoutOffers) {
      final distance =
          _storeDistances[store.id] ??
          Geolocator.distanceBetween(
                customerLat,
                customerLng,
                store.latitude,
                store.longitude,
              ) /
              1000;

      if (distance <= _maxDeliveryDistance) {
        banners.add(BannerData(item: store));
      }
    }

    return banners.take(10).toList();
  }

  void _startBannerAutoScroll() {
    _timer = Timer.periodic(const Duration(seconds: 5), (timer) {
      if (_pageController.hasClients) {
        final int nextPage = (_pageController.page ?? 0).round() + 1;
        _pageController
            .animateToPage(
              nextPage,
              duration: const Duration(milliseconds: 400),
              curve: Curves.easeIn,
            )
            .catchError((e) {
              debugPrint("Error animating banner: $e");
            });
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _pageController.dispose();
    _timer?.cancel();
    super.dispose();
  }

  DateTime? lastBackPressed;

  @override
  Widget build(BuildContext context) {
    final cart = Provider.of<CartProvider>(context);
    super.build(context);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;

        if (_selectedCategoryId != null || _searchQuery.isNotEmpty) {
          setState(() {
            _selectedCategoryId = null;
            _searchQuery = '';
            _searchController.clear();
          });
          return;
        }

        final currentFocus = FocusScope.of(context);
        if (!currentFocus.hasPrimaryFocus && currentFocus.hasFocus) {
          currentFocus.unfocus();
          return;
        }

        final now = DateTime.now();
        if (lastBackPressed == null ||
            now.difference(lastBackPressed!) > const Duration(seconds: 2)) {
          lastBackPressed = now;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('اضغط مرة ثانية للخروج'),
              duration: Duration(seconds: 2),
            ),
          );
        } else {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: _buildAppBar(),
        body: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color.fromARGB(255, 245, 214, 167), Colors.white],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
            child: SafeArea(
              child: Column(
                children: [
                  _buildSearchField(),
                  Expanded(child: _buildContent()),
                ],
              ),
            ),
          ),
        ),
        floatingActionButton: cart.itemCount > 0
            ? Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16.0),
                  child: FloatingActionButton.extended(
                    onPressed: () async => await _goToCart(cart),
                    heroTag: 'cart_tag',
                    icon: const Icon(Icons.shopping_cart, color: Colors.white),
                    label: Text(
                      'السلة (${cart.itemCount}) - ${cart.totalAmount.toStringAsFixed(2)} جنيه',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    backgroundColor: AppTheme.accentOrange,
                  ),
                ),
              )
            : null,
      ),
    );
  }

  AppBar _buildAppBar() {
    return AppBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      title: const Padding(
        padding: EdgeInsets.only(left: 10),
        child: Text(
          'طلباتك في الانجاز 🚀 ',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 18,
            color: AppTheme.primaryNavy,
          ),
        ),
      ),
      actions: [
        IconButton(
          icon: const Icon(
            Icons.account_circle,
            color: AppTheme.primaryNavy,
            size: 28,
          ),
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const ProfilePage()),
            );
          },
        ),
      ],
    );
  }

  Widget _buildSearchField() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      child: Stack(
        alignment: Alignment.centerRight,
        children: [
          TextField(
            controller: _searchController,
            decoration: InputDecoration(
              prefixIcon: const Icon(
                Icons.search,
                color: AppTheme.accentOrange,
              ),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, color: AppTheme.textMuted),
                      onPressed: () {
                        _searchController.clear();
                        setState(() {
                          _searchQuery = '';
                          _selectedCategoryId = null;
                        });
                      },
                    )
                  : null,
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(
                vertical: 12,
                horizontal: 16,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(30),
                borderSide: const BorderSide(color: Colors.black54, width: 1.2),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(30),
                borderSide: const BorderSide(color: Colors.black, width: 1.8),
              ),
            ),
            onChanged: (val) {
              setState(() {
                _searchQuery = val.trim();
                _selectedCategoryId = null;
              });
            },
          ),
          // تأثير الكتابة والمسح الاحترافي (Typewriter Effect)
          if (_searchController.text.isEmpty)
            Positioned(
              right: 48.0, // مكان الـ Hint بعد أيقونة البحث
              left: 48.0,
              child: IgnorePointer(
                child: AnimatedTextKit(
                  animatedTexts: [
                    TyperAnimatedText(
                      'ابحث عن محل أو صنف... 🔍',
                      textStyle: const TextStyle(
                        color: AppTheme.textMuted,
                        fontSize: 14,
                      ),
                      speed: const Duration(milliseconds: 100),
                    ),
                    TyperAnimatedText(
                      'ابحث عن بيتزا... 🍕',
                      textStyle: const TextStyle(
                        color: AppTheme.textMuted,
                        fontSize: 14,
                      ),
                      speed: const Duration(milliseconds: 100),
                    ),
                    TyperAnimatedText(
                      'اطلب كريب... 🥞',
                      textStyle: const TextStyle(
                        color: AppTheme.textMuted,
                        fontSize: 14,
                      ),
                      speed: const Duration(milliseconds: 100),
                    ),
                    TyperAnimatedText(
                      'حلّي بفطيرة... 🥧',
                      textStyle: const TextStyle(
                        color: AppTheme.textMuted,
                        fontSize: 14,
                      ),
                      speed: const Duration(milliseconds: 100),
                    ),
                    TyperAnimatedText(
                      'جرب شاورما... 🌯',
                      textStyle: const TextStyle(
                        color: AppTheme.textMuted,
                        fontSize: 14,
                      ),
                      speed: const Duration(milliseconds: 100),
                    ),
                  ],
                  repeatForever: true,
                  pause: const Duration(
                    milliseconds: 1500,
                  ), // وقت الانتظار بعد ما الجملة تتكتب كاملة قبل ما تتمسح
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildGpsDisabledMessage() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.location_off_rounded,
              size: 80,
              color: AppTheme.accentOrange,
            ),
            const SizedBox(height: 20),
            const Text(
              'يرجى تفعيل خدمة تحديد الموقع (GPS) لنتمكن من عرض أقرب المتاجر إليك وتقديم أفضل خدمة ممكنة.',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppTheme.textDark,
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () async {
                await Geolocator.openLocationSettings();
                _getUserLocation();
              },
              icon: const Icon(Icons.my_location, color: Colors.white),
              label: const Text(
                'تفعيل الموقع / إعادة المحاولة',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.accentOrange,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoStoresMessage(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.location_off,
              color: AppTheme.accentOrange,
              size: 70,
            ),
            const SizedBox(height: 20),
            const Text(
              'نطاق التغطية حالياً محدود، يا فندم! 🌍',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppTheme.textDark,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            const Text(
              'خدمة (بنجز) متوفرة حالياً ولكن لا توجد محلات قريبة منك. كن أول المستفيدين من (بنجز) في منطقتك وأضف محلك الجديد.',
              style: TextStyle(fontSize: 15, color: AppTheme.textMuted),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            const Text(
              'قريباً إن شاء الله سنغطي جميع المحافظات، شكراً لتفهمكم 🚀',
              style: TextStyle(
                fontSize: 16,
                color: AppTheme.primaryNavy,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBannersSection(
    List<Offer> offersList,
    Map<String, Store> storesMap,
  ) {
    return FutureBuilder<List<BannerData>>(
      future: _fetchBannersData(offersList, storesMap),
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return const SizedBox.shrink();
        }

        final banners = snapshot.data!;

        return Column(
          children: [
            SizedBox(
              height: 150,
              child: Column(
                children: [
                  Expanded(
                    child: PageView.builder(
                      controller: _pageController,
                      itemCount: banners.length * 1000,
                      itemBuilder: (context, index) {
                        final bannerData = banners[index % banners.length];
                        if (bannerData.item is Offer) {
                          return _buildOfferCard(bannerData);
                        } else if (bannerData.item is Store) {
                          return _buildStoreBanner(bannerData.item);
                        }
                        return const SizedBox.shrink();
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  SmoothPageIndicator(
                    controller: _pageController,
                    count: banners.length,
                    effect: const WormEffect(
                      dotHeight: 8,
                      dotWidth: 8,
                      activeDotColor: AppTheme.accentOrange,
                      dotColor: Colors.grey,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
        );
      },
    );
  }

  void _showDeliveryServicesDialog(BuildContext context) {
    String? selectedService;

    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Dialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              child: FutureBuilder<QuerySnapshot>(
                future: FirebaseFirestore.instance
                    .collection('delivery_services')
                    .get(),
                builder: (context, snapshot) {
                  List<Map<String, dynamic>> services = [
                    {
                      'title': 'توصيل من مكان لمكان',
                      'icon': Icons.local_shipping,
                      'description': 'نقل الأغراض والطرود بين مختلف المناطق',
                    },
                    {
                      'title': 'طلبات السوق والمقاضي',
                      'icon': Icons.shopping_basket,
                      'description': 'شراء وتوصيل كافة احتياجات البيت والطلبات',
                    },
                    {
                      'title': 'علاج وأدوية من الصيدليات',
                      'icon': Icons.medication,
                      'description':
                          'توصيل العلاج والمستلزمات الطبية من الصيدلية',
                    },
                    {
                      'title': 'مستلزمات السباكة والأدوات الصحية',
                      'icon': Icons.plumbing,
                      'description':
                          'شراء وتوصيل مواسير، خلاطات وكل مستلزمات السباكة',
                    },
                    {
                      'title': 'الحدايد والعدد والبويات',
                      'icon': Icons.format_paint,
                      'description':
                          'توصيل دهانات، بويات، مسامير وكافة أدوات الورش والعدد',
                    },
                    {
                      'title': 'خدمات أخرى / طلب خاص',
                      'icon': Icons.miscellaneous_services,
                      'description':
                          'لأي طلب أو خدمة غير مذكورة في القائمة أعلاه',
                    },
                  ];

                  if (snapshot.hasData && snapshot.data!.docs.isNotEmpty) {
                    services = snapshot.data!.docs.map((doc) {
                      final data = doc.data() as Map<String, dynamic>;
                      return {
                        'title': data['title']?.toString() ?? '',
                        'description': data['description']?.toString() ?? '',
                        'icon': _getServiceIcon(data['icon']),
                      };
                    }).toList();
                  }

                  return Container(
                    padding: const EdgeInsets.all(20),
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(context).size.height * 0.75,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppTheme.accentOrange.withValues(
                                  alpha: 0.12,
                                ),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.delivery_dining,
                                color: AppTheme.accentOrange,
                                size: 28,
                              ),
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'خدمات التوصيل المتاحة ⚡',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.primaryNavy,
                                    ),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'اختر الخدمة المطلوبة واضغط التالي',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppTheme.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 24, thickness: 1),
                        if (snapshot.connectionState == ConnectionState.waiting)
                          const Padding(
                            padding: EdgeInsets.all(30.0),
                            child: CircularProgressIndicator(
                              color: AppTheme.accentOrange,
                            ),
                          )
                        else
                          Flexible(
                            child: ListView.separated(
                              shrinkWrap: true,
                              itemCount: services.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final service = services[index];
                                final isSelected =
                                    selectedService == service['title'];

                                return InkWell(
                                  onTap: () {
                                    setDialogState(() {
                                      selectedService =
                                          service['title'] as String;
                                    });
                                  },
                                  borderRadius: BorderRadius.circular(14),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? AppTheme.accentOrange.withValues(
                                              alpha: 0.08,
                                            )
                                          : AppTheme.lightBackground,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: isSelected
                                            ? AppTheme.accentOrange
                                            : Colors.grey.shade300,
                                        width: isSelected ? 2 : 1,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          service['icon'] as IconData? ??
                                              Icons.local_shipping,
                                          color: isSelected
                                              ? AppTheme.accentOrange
                                              : AppTheme.primaryNavy,
                                          size: 26,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                service['title'] as String,
                                                style: TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.bold,
                                                  color: isSelected
                                                      ? AppTheme.accentOrange
                                                      : AppTheme.textDark,
                                                ),
                                              ),
                                              if ((service['description']
                                                      as String)
                                                  .isNotEmpty) ...[
                                                const SizedBox(height: 2),
                                                Text(
                                                  service['description']
                                                      as String,
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    color: AppTheme.textMuted,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        RadioGroup<String?>(
                                          groupValue: selectedService,
                                          onChanged: (val) {
                                            setDialogState(() {
                                              selectedService = val;
                                            });
                                          },
                                          child: Column(
                                            children: services.map((service) {
                                              return Radio<String>(
                                                value:
                                                    service['title'] as String,
                                                activeColor:
                                                    AppTheme.accentOrange,
                                              );
                                            }).toList(),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  side: const BorderSide(
                                    color: AppTheme.textMuted,
                                  ),
                                ),
                                onPressed: () => Navigator.pop(dialogContext),
                                child: const Text(
                                  'إلغاء',
                                  style: TextStyle(
                                    color: AppTheme.textDark,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.accentOrange,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  elevation: 2,
                                ),
                                onPressed: () {
                                  Navigator.pop(dialogContext);
                                  _sendDeliveryRequestToWhatsApp(
                                    selectedService,
                                  );
                                },
                                child: const Text(
                                  'التالي 🚀',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            );
          },
        );
      },
    );
  }

  IconData _getServiceIcon(dynamic iconKey) {
    if (iconKey is String) {
      switch (iconKey.toLowerCase()) {
        case 'shopping_cart':
        case 'shopping_basket':
        case 'market':
          return Icons.shopping_basket;
        case 'local_shipping':
        case 'delivery':
          return Icons.local_shipping;
        case 'local_hospital':
        case 'clinic':
          return Icons.local_hospital;
        case 'medical_services':
        case 'nurse':
          return Icons.medical_services;
        case 'medication':
        case 'pharmacy':
          return Icons.medication;
        default:
          return Icons.delivery_dining;
      }
    }
    return Icons.delivery_dining;
  }

  Future<void> _sendDeliveryRequestToWhatsApp(String? selectedService) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: CircularProgressIndicator(color: AppTheme.accentOrange),
      ),
    );

    try {
      String whatsappNumber = "201556798005";
      try {
        DocumentSnapshot configDoc = await FirebaseFirestore.instance
            .collection('settings')
            .doc('app_config')
            .get();

        if (configDoc.exists) {
          final data = configDoc.data() as Map<String, dynamic>?;
          if (data != null && data['delivery_whatsapp'] != null) {
            whatsappNumber = data['delivery_whatsapp'].toString();
          }
        }
      } catch (e) {
        debugPrint("Error fetching whatsapp number from firebase: $e");
      }

      String customerName = "عميل بنجز";
      final user = FirebaseAuth.instance.currentUser;
      final prefs = await SharedPreferences.getInstance();

      if (user != null &&
          user.displayName != null &&
          user.displayName!.isNotEmpty) {
        customerName = user.displayName!;
      } else {
        customerName = prefs.getString('customer_name') ?? "صاحب الطلب";
      }

      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (!mounted) return;
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('خدمات الموقع (GPS) مغلقة، يرجى تفعيلها.'),
          ),
        );
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (!mounted) return;
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم رفض إذن الوصول للموقع.')),
          );
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        if (!mounted) return;
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'إذن الموقع مرفوض بشكل دائم، يرجى فتحه من الإعدادات.',
            ),
          ),
        );
        return;
      }

      Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      String googleMapsUrl =
          "https://www.google.com/maps/search/?api=1&query=${position.latitude},${position.longitude}";

      if (!mounted) return;
      Navigator.pop(context);

      String serviceText =
          (selectedService != null && selectedService.isNotEmpty)
          ? "محتاج لخدمة توصيل بخصوص : $selectedService"
          : "محتاج لخدمة توصيل";

      String message =
          "$googleMapsUrl\n\nمرحباً، أنا $customerName $serviceText";

      final encodedMessage = Uri.encodeComponent(message);
      final whatsappUrl = "https://wa.me/$whatsappNumber?text=$encodedMessage";

      Uri uri = Uri.parse(whatsappUrl);

      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر فتح تطبيق الواتساب')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context);
      debugPrint("Error sending location: $e");
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('حدث خطأ أثناء إرسال الطلب، حاول مرة أخرى.'),
        ),
      );
    }
  }

  Future<bool> _isDeliveryOpenNow(String openStr, String closeStr) async {
    if (openStr.isEmpty || closeStr.isEmpty) return true;

    try {
      DateTime now;
      try {
        final response = await http
            .head(Uri.parse('https://www.google.com'))
            .timeout(const Duration(seconds: 3));
        final dateHeader = response.headers['date'];
        if (dateHeader != null) {
          now = HttpDate.parse(dateHeader).toLocal();
        } else {
          now = DateTime.now();
        }
      } catch (_) {
        now = DateTime.now();
      }

      final currentMinutes = now.hour * 60 + now.minute;

      int parseMinutes(String timeStr) {
        final cleanStr = timeStr.trim().toUpperCase();
        final isPM = cleanStr.contains('PM');
        final isAM = cleanStr.contains('AM');

        // استخراج الأرقام فقط
        final formatted = cleanStr.replaceAll(RegExp(r'[^\d:]'), '').trim();
        final parts = formatted.split(':');

        int hour = int.parse(parts[0]);
        final minute = int.parse(parts[1]);

        if (isPM && hour < 12) hour += 12;
        if (isAM && hour == 12) hour = 0;

        return hour * 60 + minute;
      }

      final openMinutes = parseMinutes(openStr);
      final closeMinutes = parseMinutes(closeStr);

      if (closeMinutes < openMinutes) {
        return currentMinutes >= openMinutes || currentMinutes < closeMinutes;
      } else {
        return currentMinutes >= openMinutes && currentMinutes < closeMinutes;
      }
    } catch (e) {
      debugPrint("Error parsing delivery time: $e");
      return true; // في حالة وجود خطأ غير متوقع يتم السماح بالطلب لعدم تعطيل العميل
    }
  }

  Future<void> _handleDeliveryButtonClick(BuildContext context) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: CircularProgressIndicator(color: AppTheme.accentOrange),
      ),
    );

    try {
      DocumentSnapshot configDoc = await FirebaseFirestore.instance
          .collection('settings')
          .doc('app_config')
          .get();

      String openTime = "";
      String closeTime = "";
      bool isDeliveryOpen = true;

      if (configDoc.exists) {
        final data = configDoc.data() as Map<String, dynamic>?;
        if (data != null) {
          openTime = data['delivery_open_time']?.toString() ?? "";
          closeTime = data['delivery_close_time']?.toString() ?? "";

          if (openTime.isNotEmpty && closeTime.isNotEmpty) {
            isDeliveryOpen = await _isDeliveryOpenNow(openTime, closeTime);
          }
        }
      }

      if (!mounted) return;
      Navigator.of(
        context,
      ).pop(); // إغلاق الـ Loading هنا بعد انتهاء العملية بالكامل

      if (!isDeliveryOpen) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.delivery_dining, color: Colors.white),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'نأسف، خدمة التوصيل متوقفة حالياً 🛑\nمواعيد العمل من $openTime حتى $closeTime',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
            backgroundColor: const Color(0xFFD32F2F),
            behavior: SnackBarBehavior.floating,
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            duration: const Duration(seconds: 4),
          ),
        );
        return;
      }

      _showDeliveryServicesDialog(context);
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop(); // إغلاق الـ Loading في حالة وقوع خطأ
      _showDeliveryServicesDialog(context);
    }
  }

  Widget _buildActionButtons(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.accentOrange,
                elevation: 4,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const LoginPage()),
                );
              },
              icon: const Icon(Icons.storefront, color: Colors.white, size: 18),
              label: const Text(
                'أضف محلك',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryNavy,
                elevation: 4,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () {
                _handleDeliveryButtonClick(context);
              },
              icon: const Icon(
                Icons.delivery_dining,
                color: Colors.white,
                size: 18,
              ),
              label: const Text(
                'توصيل',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryNavy,
                elevation: 4,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () async {
                final prefs = await SharedPreferences.getInstance();
                final customerId = prefs.getString('customer_id');
                if (customerId != null) {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) =>
                          RecentOrdersPage(customerId: customerId),
                    ),
                  );
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text("لم يتم العثور على هوية العميل"),
                    ),
                  );
                }
              },
              icon: const Icon(
                Icons.receipt_long,
                color: Colors.white,
                size: 18,
              ),
              label: const Text(
                'الفاتورة',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.accentOrange,
                elevation: 4,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () async {
                // 1. انتظار جلب كافة البيانات من الماركت
                final data = await _marketDataFuture;
                final List<Category> categories = data[1] as List<Category>;

                // 2. البحث عن القسم الخاص بالعروض (offers)
                final offersCategory = categories.firstWhere(
                  (cat) =>
                      cat.id.toLowerCase() == 'offers' ||
                      cat.name.toLowerCase().contains('عروض') ||
                      cat.name.toLowerCase().contains('العروض'),
                  orElse: () => Category(id: '', name: '', imageUrl: ''),
                );

                // 3. التصفية والعرض
                if (offersCategory.id.isNotEmpty) {
                  setState(() {
                    _selectedCategoryId = offersCategory.id; // تحديد قسم العروض
                    _searchQuery = ''; // تفريغ حقل البحث إن وجد
                    _searchController.clear();
                  });
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'عذراً، لم يتم العثور على قسم العروض حالياً.',
                      ),
                      duration: Duration(seconds: 2),
                    ),
                  );
                }
              },
              icon: const Icon(
                Icons.local_offer,
                color: Colors.white,
                size: 18,
              ),
              label: const Text(
                'العروض',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStoreBanner(Store store) {
    const List<Shadow> strongTextShadows = [
      Shadow(offset: Offset(0, 1), blurRadius: 3.0, color: Colors.black),
      Shadow(offset: Offset(0, 2), blurRadius: 6.0, color: Colors.black),
      Shadow(offset: Offset(0, 0), blurRadius: 10.0, color: Colors.black),
    ];

    return GestureDetector(
      onTap: () {
        if (!store.isOpen) {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.store_mall_directory, color: Colors.white),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      store.openTime.isNotEmpty
                          ? 'نأسف، المحل مغلق حالياً - يفتح الساعة ${store.openTime} 🛑'
                          : 'نأسف، المحل مغلق حالياً 🛑',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
              backgroundColor: const Color(0xFFD32F2F),
              behavior: SnackBarBehavior.floating,
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              duration: const Duration(seconds: 3),
            ),
          );
          return;
        }

        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => StoreItemsPage(
              storeId: store.id,
              storeName: store.storeName,
              storeAddress: store.address,
              storeRegion: store.storeRegion,
              profitPercentage: store.profitPercentage,
              storePhone: store.phone,
            ),
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: AppTheme.primaryNavy,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha((0.2 * 255).round()),
              blurRadius: 10,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: store.logoUrl.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: store.logoUrl,
                        fit: BoxFit.fill,
                        cacheKey: store.logoUrl,
                        memCacheHeight: 400,
                        memCacheWidth: 400,
                        maxWidthDiskCache: 600,
                        maxHeightDiskCache: 600,
                        useOldImageOnUrlChange: true,
                        placeholder: (context, url) => Container(
                          color: Colors.grey[200],
                          child: const Center(
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                        errorWidget: (context, url, error) => const Center(
                          child: Icon(Icons.broken_image, color: Colors.red),
                        ),
                      )
                    : Container(color: Colors.grey[200]),
              ),
            ),
            Positioned(
              top: 12,
              right: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: store.isOpen ? Colors.green : Colors.red,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black26,
                      blurRadius: 4,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  store.isOpen
                      ? "مفتوح 😊"
                      : store.openTime.isNotEmpty
                      ? "مغلق (يفتح ${store.openTime}) 😔"
                      : "مغلق حالياً 😔",
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      store.storeName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        shadows: strongTextShadows,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'جربنا الآن 🍔🔥',
                      style: TextStyle(
                        color: AppTheme.accentOrange,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        shadows: strongTextShadows,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      store.storeRegion,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        shadows: strongTextShadows,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(Icons.star, color: Colors.amber, size: 16),
                        const SizedBox(width: 4),
                        Text(
                          store.averageRating.toStringAsFixed(1),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            shadows: strongTextShadows,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          "(${store.ratingsCount} تقييم)",
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            shadows: strongTextShadows,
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

  Widget _buildOfferCard(BannerData bannerData) {
    final offer = bannerData.item as Offer;
    final store = bannerData.store;

    return GestureDetector(
      onTap: () async {
        if (store == null) return;
        if (!store.isOpen) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                store.openTime.isNotEmpty
                    ? 'نأسف، المحل مغلق حالياً - يفتح الساعة ${store.openTime}'
                    : 'نأسف، المحل مغلق حالياً',
              ),
            ),
          );
          return;
        }
        if (!mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => StoreItemsPage(
              storeId: store.id,
              storeName: store.storeName,
              storeAddress: store.address,
              storeRegion: store.storeRegion,
              profitPercentage: store.profitPercentage,
              storePhone: store.phone,
            ),
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: AppTheme.primaryNavy,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha((0.2 * 255).round()),
              blurRadius: 10,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (offer.imageUrl != null && offer.imageUrl!.isNotEmpty)
                CachedNetworkImage(
                  imageUrl: offer.imageUrl!,
                  cacheKey: offer.imageUrl!,
                  fit: BoxFit.fill,
                  memCacheHeight: 400,
                  memCacheWidth: 600,
                  maxWidthDiskCache: 800,
                  maxHeightDiskCache: 600,
                  placeholder: (context, url) =>
                      Container(color: Colors.grey[900]),
                  errorWidget: (context, url, error) =>
                      Container(color: Colors.grey[900]),
                )
              else
                Container(color: AppTheme.primaryNavy),
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.8),
                      Colors.black.withValues(alpha: 0.2),
                    ],
                  ),
                ),
              ),
              if (store != null && store.logoUrl.isNotEmpty)
                Positioned(
                  top: 12,
                  right: 12,
                  child: Container(
                    width: 45,
                    height: 45,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white,
                      border: Border.all(color: Colors.grey[300]!, width: 2),
                    ),
                    child: ClipOval(
                      child: CachedNetworkImage(
                        imageUrl: store.logoUrl,
                        cacheKey: store.logoUrl,
                        fit: BoxFit.fill,
                        memCacheHeight: 100,
                        memCacheWidth: 100,
                        placeholder: (context, url) => const SizedBox.shrink(),
                        errorWidget: (context, url, error) =>
                            const Icon(Icons.error_outline, size: 16),
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      offer.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      offer.description,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (store != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        store.storeName,
                        style: const TextStyle(
                          color: AppTheme.accentOrange,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showFullScreenImage(BuildContext context, String imageUrl) {
    if (imageUrl.isEmpty) return;

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            iconTheme: const IconThemeData(color: Colors.white),
            title: const Text(
              'عرض الصورة',
              style: TextStyle(color: Colors.white),
            ),
          ),
          body: Center(
            child: PhotoView(
              imageProvider: CachedNetworkImageProvider(
                imageUrl,
                cacheKey: imageUrl,
              ),
              minScale: PhotoViewComputedScale.contained * 0.8,
              maxScale: PhotoViewComputedScale.covered * 2.5,
              initialScale: PhotoViewComputedScale.contained,
              backgroundDecoration: const BoxDecoration(color: Colors.black),
              loadingBuilder: (context, event) {
                if (event == null) {
                  return const Center(
                    child: CircularProgressIndicator(
                      color: AppTheme.accentOrange,
                    ),
                  );
                }
                return Center(
                  child: SizedBox(
                    width: 20.0,
                    height: 20.0,
                    child: CircularProgressIndicator(
                      value:
                          event.cumulativeBytesLoaded /
                          (event.expectedTotalBytes ??
                              event.cumulativeBytesLoaded),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCategoriesSection(List<Category> categories) {
    if (categories.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: 100,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: categories.length,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        itemBuilder: (context, index) {
          final category = categories[index];
          final isSelected = category.id == _selectedCategoryId;
          return GestureDetector(
            onTap: () {
              setState(() {
                _selectedCategoryId = isSelected ? null : category.id;
                _searchController.clear();
                _searchQuery = '';
              });
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8.0),
              child: Column(
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isSelected
                          ? AppTheme.accentOrange
                          : Colors.grey[200],
                      border: isSelected
                          ? Border.all(color: AppTheme.primaryNavy, width: 2)
                          : null,
                    ),
                    child: ClipOval(
                      child: category.imageUrl.isNotEmpty
                          ? CachedNetworkImage(
                              imageUrl: category.imageUrl,
                              cacheKey: category.imageUrl,
                              fit: BoxFit.fill,
                              memCacheHeight: 120,
                              memCacheWidth: 120,
                              placeholder: (_, __) => const Center(
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              ),
                              errorWidget: (_, __, ___) => Icon(
                                Icons.category,
                                color: isSelected
                                    ? Colors.white
                                    : AppTheme.primaryNavy,
                              ),
                            )
                          : Icon(
                              Icons.category,
                              color: isSelected
                                  ? Colors.white
                                  : AppTheme.primaryNavy,
                            ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    category.name,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isSelected
                          ? AppTheme.accentOrange
                          : AppTheme.textDark,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _goToCart(CartProvider cart) async {
    final firstStoreId = cart.currentStoreId;
    if (!mounted) return;

    if (firstStoreId == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('السلة فارغة.')));
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: CircularProgressIndicator(color: AppTheme.accentOrange),
      ),
    );

    try {
      final doc = await FirebaseFirestore.instance
          .collection('stores')
          .doc(firstStoreId)
          .get();

      if (!mounted) return;
      Navigator.of(context).pop();

      if (doc.exists) {
        final store = Store.fromFirestore(doc);
        if (!mounted) return;
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => CartPage(
              storeLatitude: store.latitude,
              storeLongitude: store.longitude,
              storeName: store.storeName,
              storeAddress: store.address,
              storeRegion: store.storeRegion,
              profitPercentage: store.profitPercentage,
              storePhone: store.phone,
            ),
          ),
        );
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('المحل غير موجود.')));
      }
    } catch (_) {
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('حصل خطأ، حاول مرة أخرى.')));
    }
  }

  Widget _buildContent() {
    if (_isLocationError) {
      return _buildGpsDisabledMessage();
    }

    if (userLat == null || userLng == null) {
      return const Center(
        child: CircularProgressIndicator(color: AppTheme.accentOrange),
      );
    }

    return FutureBuilder<List<dynamic>>(
      future: _marketDataFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: AppTheme.accentOrange),
          );
        }

        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.wifi_off_rounded,
                    size: 64,
                    color: AppTheme.accentOrange,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'عذراً، تعذر الاتصال بالإنترنت أو جلب البيانات',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textDark,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'تأكد من اتصالك بالشبكة ثم حاول مرة أخرى',
                    style: TextStyle(fontSize: 14, color: AppTheme.textMuted),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    onPressed: _retryFetchingData,
                    icon: const Icon(Icons.refresh, color: Colors.white),
                    label: const Text(
                      'إعادة المحاولة',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.accentOrange,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return const Center(
            child: Text('عذراً، لم نتمكن من جلب البيانات حالياً.'),
          );
        }

        final allStores = snapshot.data![0] as List<Store>;
        final allCategories = snapshot.data![1] as List<Category>;
        final allOffers = snapshot.data![2] as List<Offer>;
        final allItems = snapshot.data![3] as List<Item>;

        final storesMap = {for (var store in allStores) store.id: store};

        final nearbyStoresForGrid = allStores.where((store) {
          final distance = _storeDistances[store.id] ?? 0.0;
          return distance <= _maxDeliveryDistance;
        }).toList();

        final Set<String> nearbyOpenStoreIds = allStores
            .where((store) {
              final distance = _storeDistances[store.id] ?? 0.0;
              return distance <= _maxDeliveryDistance && store.isOpen;
            })
            .map((s) => s.id)
            .toSet();

        return RefreshIndicator(
          color: AppTheme.accentOrange,
          onRefresh: () async {
            setState(() {
              _marketDataFuture = _fetchMarketDataFromNetwork();
            });
          },
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    _buildBannersSection(allOffers, storesMap),
                    _buildActionButtons(context),
                    _buildCategoriesSection(allCategories),
                  ],
                ),
              ),
              _buildFilteredContentResultsSlivers(
                allStores,
                storesMap,
                nearbyStoresForGrid,
                nearbyOpenStoreIds,
                allItems,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFilteredContentResultsSlivers(
    List<Store> allStores,
    Map<String, Store> storesMap,
    List<Store> nearbyStoresForGrid,
    Set<String> nearbyOpenStoreIds,
    List<Item> allItems,
  ) {
    if (_searchQuery.isNotEmpty) {
      String query = _searchQuery.trim().toLowerCase();

      final matchingStores = allStores.where((store) {
        final distance = _storeDistances[store.id] ?? 0.0;
        final storeName = store.storeName.toLowerCase();

        bool isNameSimilar =
            storeName.contains(query) ||
            storeName.similarityTo(query) > 0.4 ||
            _isTypoMatched(storeName, query);

        return isNameSimilar && distance <= _maxDeliveryDistance;
      }).toList();

      final matchingItems = allItems
          .where(
            (item) =>
                nearbyOpenStoreIds.contains(item.storeId) &&
                item.name.toLowerCase().contains(_searchQuery.toLowerCase()),
          )
          .toList();

      if (matchingStores.isEmpty && matchingItems.isEmpty) {
        return const SliverFillRemaining(
          child: Center(child: Text('لا يوجد نتائج مطابقة قريبة منك.')),
        );
      }
      return _buildResultsSliversList(matchingStores, matchingItems, allStores);
    } else if (_selectedCategoryId != null) {
      final filteredItems = allItems
          .where(
            (item) =>
                item.category == _selectedCategoryId &&
                nearbyOpenStoreIds.contains(item.storeId),
          )
          .toList();

      filteredItems.sort((a, b) {
        final distanceA = _storeDistances[a.storeId] ?? 0.0;
        final distanceB = _storeDistances[b.storeId] ?? 0.0;
        return distanceA.compareTo(distanceB);
      });

      if (filteredItems.isEmpty) {
        return const SliverFillRemaining(
          child: Center(child: Text('لا توجد أصناف في هذا القسم قريبة منك.')),
        );
      }

      return SliverPadding(
        padding: const EdgeInsets.all(12),
        sliver: SliverList(
          delegate: SliverChildBuilderDelegate((_, index) {
            final item = filteredItems[index];
            final store =
                storesMap[item.storeId] ??
                Store(
                  id: '',
                  storeName: 'محل غير معروف',
                  storeRegion: '',
                  address: '',
                  profitPercentage: 0.0,
                  logoUrl: '',
                  latitude: 0.0,
                  longitude: 0.0,
                  averageRating: 0.0,
                  ratingsCount: 0,
                  isOpen: false,
                  phone: '',
                );
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _buildItemCard(context, item, store),
            );
          }, childCount: filteredItems.length),
        ),
      );
    } else {
      nearbyStoresForGrid.sort((a, b) {
        final distanceA = _storeDistances[a.id] ?? 0.0;
        final distanceB = _storeDistances[b.id] ?? 0.0;
        return distanceA.compareTo(distanceB);
      });

      if (nearbyStoresForGrid.isEmpty) {
        return SliverFillRemaining(child: _buildNoStoresMessage(context));
      }

      return SliverPadding(
        padding: const EdgeInsets.all(12),
        sliver: SliverGrid(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            childAspectRatio: 0.75,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          delegate: SliverChildBuilderDelegate((_, index) {
            return _buildStoreCard(
              nearbyStoresForGrid[index],
              userLat!,
              userLng!,
            );
          }, childCount: nearbyStoresForGrid.length),
        ),
      );
    }
  }

  Widget _buildResultsSliversList(
    List<Store> matchingStores,
    List<Item> matchingItems,
    List<Store> allStores,
  ) {
    final storesMap = {for (var store in allStores) store.id: store};

    final visibleItems = matchingItems.where((item) {
      final store = storesMap[item.storeId];
      if (store == null) return false;

      final distance = _storeDistances[store.id] ?? 0.0;
      return distance <= _maxDeliveryDistance && item.available && store.isOpen;
    }).toList();

    visibleItems.sort((a, b) {
      final distanceA = _storeDistances[a.storeId] ?? 0.0;
      final distanceB = _storeDistances[b.storeId] ?? 0.0;
      return distanceA.compareTo(distanceB);
    });

    final visibleStores = matchingStores.where((store) {
      final distance = _storeDistances[store.id] ?? 0.0;
      return distance <= _maxDeliveryDistance;
    }).toList();

    visibleStores.sort((a, b) {
      final distanceA = _storeDistances[a.id] ?? 0.0;
      final distanceB = _storeDistances[b.id] ?? 0.0;
      return distanceA.compareTo(distanceB);
    });

    return SliverPadding(
      padding: const EdgeInsets.all(12),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            int storeCount = visibleStores.length;
            bool hasStoreHeader = storeCount > 0;
            int storeHeaderIndex = hasStoreHeader ? 0 : -1;
            int storeEndIndex = storeHeaderIndex + storeCount;

            bool hasItemHeader = visibleItems.isNotEmpty;
            int itemHeaderIndex = storeEndIndex + (hasItemHeader ? 1 : 0);
            int itemCount = visibleItems.length;
            int itemEndIndex = itemHeaderIndex + itemCount;

            if (index == storeHeaderIndex) {
              return const Padding(
                padding: EdgeInsets.only(bottom: 8.0, top: 8.0),
                child: Text(
                  'المحلات المطابقة:',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryNavy,
                  ),
                ),
              );
            }

            if (index > storeHeaderIndex && index <= storeEndIndex) {
              final store = visibleStores[index - 1];
              if (userLat == null || userLng == null) {
                return const Center(child: CircularProgressIndicator());
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _buildStoreCard(store, userLat!, userLng!),
              );
            }

            if (index == itemHeaderIndex) {
              return Padding(
                padding: EdgeInsets.only(
                  bottom: 8.0,
                  top: visibleStores.isNotEmpty ? 20.0 : 8.0,
                ),
                child: const Text(
                  'الأصناف المطابقة:',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryNavy,
                  ),
                ),
              );
            }

            if (index > itemHeaderIndex && index <= itemEndIndex) {
              final item = visibleItems[index - itemHeaderIndex - 1];
              final store =
                  storesMap[item.storeId] ??
                  Store(
                    id: '',
                    storeName: 'محل غير معروف',
                    storeRegion: '',
                    address: '',
                    profitPercentage: 0.0,
                    logoUrl: '',
                    latitude: 0.0,
                    longitude: 0.0,
                    averageRating: 0.0,
                    ratingsCount: 0,
                    isOpen: false,
                    phone: '',
                  );
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _buildItemCard(context, item, store),
              );
            }

            return const SizedBox.shrink();
          },
          childCount: _calculateTotalVisibleCount(visibleStores, visibleItems),
        ),
      ),
    );
  }

  int _calculateTotalVisibleCount(List<Store> stores, List<Item> items) {
    int count = 0;
    if (stores.isNotEmpty) {
      count += 1;
      count += stores.length;
    }
    if (items.isNotEmpty) {
      count += 1;
      count += items.length;
    }
    return count;
  }

  Widget _buildStoreCard(Store store, double userLat, double userLng) {
    final storeDistance =
        _storeDistances[store.id] ??
        _calculateDistance(userLat, userLng, store.latitude, store.longitude);

    return RepaintBoundary(
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 10,
              spreadRadius: 1,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Card(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          elevation: 0,
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              if (!store.isOpen) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      store.openTime.isNotEmpty
                          ? 'نأسف، المحل مغلق حالياً - يفتح الساعة ${store.openTime}'
                          : 'نأسف، المحل مغلق حالياً',
                    ),
                    duration: const Duration(seconds: 2),
                  ),
                );
                return;
              }

              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => StoreItemsPage(
                    storeId: store.id,
                    storeName: store.storeName,
                    storeAddress: store.address,
                    storeRegion: store.storeRegion,
                    profitPercentage: store.profitPercentage,
                    storePhone: store.phone,
                  ),
                ),
              );
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  children: [
                    ClipRRect(
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(16),
                        topRight: Radius.circular(16),
                      ),
                      child: store.logoUrl.isNotEmpty
                          ? CachedNetworkImage(
                              imageUrl: store.logoUrl,
                              cacheKey: store.logoUrl,
                              width: double.infinity,
                              height: 110,
                              fit: BoxFit.fill,
                              memCacheHeight: 220,
                              memCacheWidth: 300,
                              maxWidthDiskCache: 400,
                              maxHeightDiskCache: 300,
                              placeholder: (_, __) => Container(
                                height: 110,
                                color: Colors.grey[200],
                                child: const Center(
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              ),
                              errorWidget: (_, __, ___) => Container(
                                height: 110,
                                color: Colors.grey[200],
                                child: const Icon(
                                  Icons.store,
                                  size: 40,
                                  color: Colors.grey,
                                ),
                              ),
                            )
                          : Container(
                              width: double.infinity,
                              height: 110,
                              color: Colors.grey[200],
                              child: const Icon(
                                Icons.store,
                                size: 40,
                                color: Colors.grey,
                              ),
                            ),
                    ),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: store.isOpen ? Colors.green : Colors.red,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          store.isOpen
                              ? "مفتوح 😊"
                              : store.openTime.isNotEmpty
                              ? "مغلق (يفتح ${store.openTime}) 😔"
                              : "مغلق حالياً 😔",
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.all(10.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        store.storeName,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: AppTheme.textDark,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on,
                            size: 12,
                            color: AppTheme.accentOrange,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              "${store.storeRegion} - ${storeDistance.toStringAsFixed(1)} كم",
                              style: const TextStyle(
                                fontSize: 10,
                                color: AppTheme.textMuted,
                                fontWeight: FontWeight.w500,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (store.ratingsCount > 0)
                        Row(
                          children: [
                            _buildRatingStars(store.averageRating),
                            const SizedBox(width: 4),
                            Text(
                              store.averageRating.toStringAsFixed(1),
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.textDark,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                "(${store.ratingsCount})",
                                style: TextStyle(
                                  fontSize: 10,
                                  color: Colors.grey[600],
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  double _calculateDistance(
    double startLat,
    double startLng,
    double endLat,
    double endLng,
  ) {
    const double radiusEarth = 6371;
    final double dLat = _degToRad(endLat - startLat);
    final double dLng = _degToRad(endLng - startLng);
    final double a =
        (sin(dLat / 2) * sin(dLat / 2)) +
        cos(_degToRad(startLat)) *
            cos(_degToRad(endLat)) *
            (sin(dLng / 2) * sin(dLng / 2));
    final double c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return radiusEarth * c;
  }

  double _degToRad(double deg) => deg * (pi / 180);

  Widget _buildRatingStars(double rating) {
    int fullStars = rating.floor();
    bool hasHalfStar = (rating - fullStars) >= 0.5;
    int emptyStars = 5 - fullStars - (hasHalfStar ? 1 : 0);
    List<Widget> stars = [];
    for (int i = 0; i < fullStars; i++) {
      stars.add(const Icon(Icons.star, color: Colors.amber, size: 14));
    }
    if (hasHalfStar) {
      stars.add(const Icon(Icons.star_half, color: Colors.amber, size: 14));
    }
    for (int i = 0; i < emptyStars; i++) {
      stars.add(const Icon(Icons.star_border, color: Colors.amber, size: 14));
    }
    return Row(mainAxisSize: MainAxisSize.min, children: stars);
  }

  Widget _buildItemCard(BuildContext context, Item item, Store store) {
    final cart = context.read<CartProvider>();
    final img = item.image.isNotEmpty ? item.image.first : '';
    int selectedSizeIndex = item.sizes.isNotEmpty ? 0 : -1;
    final Set<int> selectedAddons = {};

    return RepaintBoundary(
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        elevation: 4,
        shadowColor: Colors.black12,
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: StatefulBuilder(
            builder: (context, setStateCard) {
              double applyProfit(double basePrice, double profitPercentage) {
                return basePrice * (1 + profitPercentage);
              }

              double selectedBasePrice() => selectedSizeIndex >= 0
                  ? applyProfit(
                      item.sizes[selectedSizeIndex].price,
                      store.profitPercentage,
                    )
                  : applyProfit(item.price, store.profitPercentage);

              double addonsSum() => selectedAddons.fold(
                0.0,
                (s, i) =>
                    s +
                    applyProfit(item.addons[i].price, store.profitPercentage),
              );

              double totalPrice() => selectedBasePrice() + addonsSum();

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    onTap: () {
                      if (img.isNotEmpty) {
                        _showFullScreenImage(context, img);
                      }
                    },
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: img.isNotEmpty
                          ? CachedNetworkImage(
                              imageUrl: img,
                              cacheKey: img,
                              height: 140,
                              width: double.infinity,
                              fit: BoxFit.fill,
                              memCacheHeight: 280,
                              memCacheWidth: 400,
                              maxWidthDiskCache: 600,
                              maxHeightDiskCache: 400,
                              placeholder: (_, __) => Container(
                                height: 140,
                                color: Colors.grey[200],
                                child: const Center(
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              ),
                              errorWidget: (_, __, ___) => Container(
                                height: 140,
                                color: Colors.grey[200],
                                child: const Icon(
                                  Icons.fastfood,
                                  size: 50,
                                  color: Colors.grey,
                                ),
                              ),
                            )
                          : Container(
                              height: 140,
                              color: Colors.grey[200],
                              child: const Icon(
                                Icons.fastfood,
                                size: 50,
                                color: Colors.grey,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    item.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: AppTheme.textDark,
                    ),
                  ),
                  const SizedBox(height: 2), // مسافة صغيرة
                  // 2. إضافة الوصف هنا (إذا كان غير فارغ)
                  if (item.description.isNotEmpty) ...[
                    Text(
                      item.description,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[600], // لون رمادي لتمييزه عن الاسم
                      ),
                      maxLines:
                          2, // تحديد عدد الأسطر بـ 2 مثلاً حتى لا يكبر الكارت جداً
                      overflow: TextOverflow
                          .ellipsis, // وضع (...) إذا كان الوصف طويلاً
                    ),
                    const SizedBox(height: 2),
                  ],
                  Text(
                    'من محل: ${store.storeName}',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppTheme.textMuted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (item.sizes.isNotEmpty) ...[
                    const Text(
                      'الأحجام:',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                        color: AppTheme.primaryNavy,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      children: List.generate(item.sizes.length, (i) {
                        final s = item.sizes[i];
                        return ChoiceChip(
                          label: Text(
                            '${s.name}  ${applyProfit(s.price, store.profitPercentage).toStringAsFixed(2)} ${item.priceUnit ?? ''}',
                            style: TextStyle(
                              fontSize: 11,
                              color: selectedSizeIndex == i
                                  ? Colors.white
                                  : AppTheme.textDark,
                            ),
                          ),
                          selected: selectedSizeIndex == i,
                          selectedColor: AppTheme.accentOrange,
                          backgroundColor: Colors.grey[100],
                          onSelected: (_) =>
                              setStateCard(() => selectedSizeIndex = i),
                        );
                      }),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (item.addons.isNotEmpty) ...[
                    const Text(
                      'الإضافات:',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: AppTheme.primaryNavy,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      children: List.generate(item.addons.length, (i) {
                        final a = item.addons[i];
                        return FilterChip(
                          label: Text(
                            '${a.name} +${applyProfit(a.price, store.profitPercentage).toStringAsFixed(2)}',
                            style: TextStyle(
                              fontSize: 11,
                              color: selectedAddons.contains(i)
                                  ? Colors.white
                                  : AppTheme.textDark,
                            ),
                          ),
                          selected: selectedAddons.contains(i),
                          selectedColor: AppTheme.primaryNavy,
                          backgroundColor: Colors.grey[100],
                          onSelected: (sel) => setStateCard(() {
                            if (sel) {
                              selectedAddons.add(i);
                            } else {
                              selectedAddons.remove(i);
                            }
                          }),
                        );
                      }),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'السعر: ${totalPrice().toStringAsFixed(2)} ${item.priceUnit ?? ''}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.green,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        if (cart.currentStoreId != null &&
                            cart.currentStoreId != item.storeId) {
                          showDialog(
                            context: context,
                            builder: (BuildContext context) {
                              return AlertDialog(
                                title: const Text('السلة ليست فارغة'),
                                content: const Text(
                                  'لا يمكن إضافة منتجات من محلين مختلفين. هل تريد مسح السلة الحالية وإضافة هذا المنتج؟',
                                ),
                                actions: <Widget>[
                                  TextButton(
                                    child: const Text('إلغاء'),
                                    onPressed: () =>
                                        Navigator.of(context).pop(),
                                  ),
                                  TextButton(
                                    child: const Text(
                                      'نعم، مسح السلة',
                                      style: TextStyle(
                                        color: AppTheme.accentOrange,
                                      ),
                                    ),
                                    onPressed: () {
                                      cart.clearCart();
                                      Navigator.of(context).pop();

                                      final selectedAddonsData = selectedAddons
                                          .map(
                                            (i) => {
                                              'name': item.addons[i].name,
                                              'price': applyProfit(
                                                item.addons[i].price,
                                                store.profitPercentage,
                                              ),
                                            },
                                          )
                                          .toList();

                                      final cartItem = CartItem(
                                        id: item.id,
                                        name: item.name,
                                        price: totalPrice(),
                                        imageUrl: img,
                                        storeId: item.storeId,
                                        size: selectedSizeIndex >= 0
                                            ? item.sizes[selectedSizeIndex].name
                                            : null,
                                        addons: selectedAddonsData,
                                        quantity: 1,
                                      );
                                      cart.addItem(cartItem);
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            '✅ تمت إضافة المنتج إلى السلة بنجاح!',
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              );
                            },
                          );
                        } else {
                          final selectedAddonsData = selectedAddons
                              .map(
                                (i) => {
                                  'name': item.addons[i].name,
                                  'price': applyProfit(
                                    item.addons[i].price,
                                    store.profitPercentage,
                                  ),
                                },
                              )
                              .toList();

                          final cartItem = CartItem(
                            id: item.id,
                            name: item.name,
                            price: totalPrice(),
                            imageUrl: img,
                            storeId: item.storeId,
                            size: selectedSizeIndex >= 0
                                ? item.sizes[selectedSizeIndex].name
                                : null,
                            addons: selectedAddonsData,
                            quantity: 1,
                          );
                          cart.addItem(cartItem);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                '✅ تمت إضافة المنتج إلى السلة بنجاح!',
                              ),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.add_shopping_cart, size: 18),
                      label: const Text('أضف للسلة'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.accentOrange,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  bool get wantKeepAlive => true;
  bool _isTypoMatched(String target, String query) {
    List<String> targetWords = target.split(' ');
    List<String> queryWords = query.split(' ');

    for (var qWord in queryWords) {
      if (qWord.length < 2) continue;
      bool foundMatch = targetWords.any((tWord) {
        return tWord.contains(qWord) || tWord.similarityTo(qWord) > 0.5;
      });
      if (!foundMatch) return false;
    }
    return true;
  }
}
