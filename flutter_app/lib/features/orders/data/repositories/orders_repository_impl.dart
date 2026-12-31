import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../domain/entities/customer_order.dart';
import '../../domain/repositories/orders_repository.dart';

class OrdersRepositoryImpl implements OrdersRepository {
  final FirebaseFirestore? _firestore;
  final SharedPreferences _prefs;
  final Dio? _dio;
  final FirebaseAuth? _auth;

  static const String _keyOrdersLegacy = 'ob_customer_orders_v3';
  static const String _keyOrdersGuest = 'ob_customer_orders_guest';
  static String _keyOrdersUser(String uid) => 'ob_customer_orders_user_$uid';

  bool _legacyMigrationChecked = false;

  OrdersRepositoryImpl({
    FirebaseFirestore? firestore,
    required SharedPreferences prefs,
    Dio? dio,
    FirebaseAuth? auth,
  })  : _firestore = firestore,
        _prefs = prefs,
        _dio = dio,
        _auth = auth;

  User? get _currentUser {
    try {
      return _auth?.currentUser ?? FirebaseAuth.instance.currentUser;
    } catch (_) {
      return null;
    }
  }

  String? _resolveCurrentUid() {
    final user = _currentUser;
    if (user != null && !user.isAnonymous) {
      return user.uid;
    }
    return null;
  }

  String _storageKeyForUid(String? uid) {
    if (uid == null || uid.isEmpty || uid == 'guest_customer') {
      return _keyOrdersGuest;
    }
    return _keyOrdersUser(uid);
  }

  void _migrateLegacyOrdersIfNeeded() {
    if (_legacyMigrationChecked) return;
    _legacyMigrationChecked = true;
    final raw = _prefs.getString(_keyOrdersLegacy);
    if (raw == null || raw.isEmpty) return;

    try {
      final decoded = jsonDecode(raw) as List;
      final legacyOrders = decoded
          .map((e) => CustomerOrder.fromJson(e as Map<String, dynamic>))
          .where((o) =>
              !o.id.startsWith('ORD-892104') &&
              !o.id.startsWith('ORD-761298'))
          .toList();

      if (legacyOrders.isNotEmpty) {
        final guestOrders = <CustomerOrder>[];
        final userOrdersMap = <String, List<CustomerOrder>>{};

        for (final o in legacyOrders) {
          final cid = o.customerId;
          if (cid == null || cid.isEmpty || cid == 'guest_customer') {
            guestOrders.add(o);
          } else {
            userOrdersMap.putIfAbsent(cid, () => []).add(o);
          }
        }

        if (_prefs.getString(_keyOrdersGuest) == null && guestOrders.isNotEmpty) {
          final encoded = jsonEncode(guestOrders.map((o) => o.toJson()).toList());
          _prefs.setString(_keyOrdersGuest, encoded);
        }

        for (final entry in userOrdersMap.entries) {
          final uKey = _keyOrdersUser(entry.key);
          if (_prefs.getString(uKey) == null && entry.value.isNotEmpty) {
            final encoded = jsonEncode(entry.value.map((o) => o.toJson()).toList());
            _prefs.setString(uKey, encoded);
          }
        }
      }
    } catch (e) {
      debugPrint('[OrdersRepository] Migration error: $e');
    } finally {
      _prefs.remove(_keyOrdersLegacy);
    }
  }

  List<CustomerOrder> _loadLocalOrders([String? uid]) {
    _migrateLegacyOrdersIfNeeded();
    final targetUid = uid ?? _resolveCurrentUid();
    final key = _storageKeyForUid(targetUid);
    final raw = _prefs.getString(key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw) as List;
      final orders = decoded
          .map((e) => CustomerOrder.fromJson(e as Map<String, dynamic>))
          .where((o) =>
              !o.id.startsWith('ORD-892104') &&
              !o.id.startsWith('ORD-761298'))
          .toList();

      if (targetUid == null) {
        return orders
            .where((o) =>
                o.customerId == null ||
                o.customerId!.isEmpty ||
                o.customerId == 'guest_customer')
            .toList();
      } else {
        return orders.where((o) => o.customerId == targetUid).toList();
      }
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveLocalOrders(List<CustomerOrder> orders, [String? uid]) async {
    final targetUid = uid ?? _resolveCurrentUid();
    final key = _storageKeyForUid(targetUid);

    final List<CustomerOrder> scopedOrders;
    if (targetUid == null) {
      scopedOrders = orders
          .where((o) =>
              o.customerId == null ||
              o.customerId!.isEmpty ||
              o.customerId == 'guest_customer')
          .toList();
    } else {
      scopedOrders = orders.where((o) => o.customerId == targetUid).toList();
    }

    final encoded = jsonEncode(scopedOrders.map((o) => o.toJson()).toList());
    await _prefs.setString(key, encoded);
  }

  @override
  Future<List<CustomerOrder>> getOrders() async {
    final currentUid = _resolveCurrentUid();
    final List<CustomerOrder> localOrders = _loadLocalOrders(currentUid);

    final currentUser = _currentUser;
    if (currentUser != null && !currentUser.isAnonymous) {
      // 1. Prefer authoritative backend API (GET /api/marketplace/orders)
      if (_dio != null) {
        try {
          final idToken = await currentUser.getIdToken();
          if (idToken != null && idToken.isNotEmpty) {
            final resp = await _dio.get(
              '/api/marketplace/orders',
              options: Options(
                headers: {'Authorization': 'Bearer $idToken'},
                receiveTimeout: const Duration(seconds: 10),
              ),
            );
            if (resp.statusCode == 200 && resp.data is Map) {
              final rawData = resp.data as Map;
              final val = rawData['value'] is Map
                  ? rawData['value'] as Map
                  : (rawData['data'] is Map ? rawData['data'] as Map : rawData);
              final list = val['orders'];
              if (list is List) {
                final remoteOrders = <CustomerOrder>[];
                for (final item in list) {
                  if (item is Map) {
                    final itemMap = Map<String, dynamic>.from(item);
                    final oid = (itemMap['orderId'] ?? itemMap['id'] ?? '').toString();
                    if (oid.isEmpty) continue;
                    final mapped = _mapTrackingResponseToOrder(itemMap, oid);
                    if (mapped != null) {
                      remoteOrders.add(mapped.copyWith(customerId: currentUser.uid));
                    }
                  }
                }
                final Map<String, CustomerOrder> merged = {};
                for (final order in remoteOrders) {
                  merged[order.id] = order;
                }
                for (final order in localOrders) {
                  if (order.customerId == currentUser.uid && !merged.containsKey(order.id)) {
                    merged[order.id] = order;
                  }
                }
                final result = merged.values.toList();
                result.sort((a, b) => b.createdAt.compareTo(a.createdAt));
                await _saveLocalOrders(result, currentUid);
                return result;
              }
            }
          }
        } catch (e) {
          debugPrint('[OrdersRepository] API getOrders note: $e');
        }
      }

      // 2. Fallback to Firestore scoped by `userId` (matches firestore.rules)
      if (_firestore != null) {
        try {
          final snapshot = await _firestore
              .collection('orders')
              .where('userId', isEqualTo: currentUser.uid)
              .orderBy('createdAt', descending: true)
              .limit(20)
              .get();

          if (snapshot.docs.isNotEmpty) {
            final remoteOrders = snapshot.docs.map((doc) {
              final data = doc.data();
              data['id'] = doc.id;
              data['customerId'] ??= data['userId'] ?? currentUser.uid;
              return CustomerOrder.fromJson(data);
            }).toList();

            final Map<String, CustomerOrder> merged = {};
            for (final order in remoteOrders) {
              merged[order.id] = order;
            }
            for (final order in localOrders) {
              if (order.customerId == currentUser.uid && !merged.containsKey(order.id)) {
                merged[order.id] = order;
              }
            }
            final result = merged.values.toList();
            result.sort((a, b) => b.createdAt.compareTo(a.createdAt));
            await _saveLocalOrders(result, currentUid);
            return result;
          }
        } catch (e) {
          debugPrint('[OrdersRepository] Firestore scoped getOrders note: $e');
        }
      }
    }

    localOrders.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return localOrders;
  }

  @override
  Future<CustomerOrder> placeOrder(CustomerOrder rawOrder) async {
    final currentUid = _resolveCurrentUid();
    final currentUser = _currentUser;
    final isRegistered = currentUid != null && currentUser != null && !currentUser.isAnonymous;

    final order = rawOrder.copyWith(
      customerId: isRegistered ? currentUser.uid : null,
      customerName: isRegistered
          ? (currentUser.displayName ?? rawOrder.customerName)
          : rawOrder.customerName,
      customerPhone: isRegistered
          ? (currentUser.phoneNumber ?? rawOrder.customerPhone)
          : rawOrder.customerPhone,
    );

    final list = _loadLocalOrders(currentUid);
    list.removeWhere((o) => o.id == order.id);
    list.insert(0, order);
    await _saveLocalOrders(list, currentUid);

    return order;
  }

  @override
  Future<OrderPlaceResult> placeOrderWithResult(CustomerOrder rawOrder) async {
    final order = await placeOrder(rawOrder);
    final currentUid = _resolveCurrentUid();
    final persisted = _loadLocalOrders(currentUid).any((o) => o.id == order.id);
    return OrderPlaceResult(order, persisted: persisted);
  }

  @override
  Stream<CustomerOrder?> watchOrder(String orderId) {
    if (_firestore != null) {
      final currentUid = _resolveCurrentUid();
      final localOrders = _loadLocalOrders(currentUid);
      final cleanRef = orderId.replaceAll('#', '').trim();
      final localMatch = localOrders
          .where((o) => o.id == orderId || o.orderNumber == cleanRef)
          .firstOrNull;
      final docId = localMatch?.id ?? orderId;

      return _firestore
          .collection('orders')
          .doc(docId)
          .snapshots()
          .asyncMap((snapshot) async {
        if (snapshot.exists && snapshot.data() != null) {
          final data = snapshot.data()!;
          data['id'] = snapshot.id;
          final order = CustomerOrder.fromJson(data);
          final targetPartitionUid = order.customerId ?? currentUid;
          final list = _loadLocalOrders(targetPartitionUid);
          final idx = list.indexWhere((o) => o.id == order.id);
          if (idx != -1) {
            list[idx] = order;
          } else {
            list.insert(0, order);
          }
          await _saveLocalOrders(list, targetPartitionUid);
          return order;
        }
        return await getOrderById(orderId);
      }).handleError((e) {
        debugPrint('[OrdersRepository] watchOrder stream note: $e');
        return null;
      });
    }
    return Stream.fromFuture(getOrderById(orderId));
  }

  @override
  Future<void> updateOrderRating(String orderId, int rating) async {
    final currentUid = _resolveCurrentUid();
    var list = _loadLocalOrders(currentUid);
    var targetUid = currentUid;
    var idx = list.indexWhere((o) => o.id == orderId);
    if (idx == -1 && currentUid != null) {
      final guestList = _loadLocalOrders(null);
      final gIdx = guestList.indexWhere((o) => o.id == orderId);
      if (gIdx != -1) {
        list = guestList;
        targetUid = null;
        idx = gIdx;
      }
    }
    if (idx != -1) {
      list[idx] = list[idx].copyWith(rating: rating);
      await _saveLocalOrders(list, targetUid);
    }

    if (_firestore != null) {
      try {
        await _firestore.collection('orders').doc(orderId).update({
          'rating': rating,
        });
      } catch (e) {
        debugPrint('[OrdersRepository] Firestore updateRating warning: $e');
      }
    }

    if (_dio != null) {
      try {
        await _dio.post(
          '/api/marketplace/orders/$orderId/feedback',
          data: {'rating': rating},
          options: _buildFeedbackRequestOptions(
            idx != -1 ? list[idx] : null,
          ),
        );
      } catch (_) {}
    }
  }

  Options _buildFeedbackRequestOptions(CustomerOrder? existing) {
    final headers = <String, dynamic>{};
    final currentUser = _currentUser;
    final isGuest = currentUser == null || currentUser.isAnonymous;
    if (isGuest &&
        existing?.guestTrackingToken != null &&
        existing!.guestTrackingToken!.trim().isNotEmpty) {
      headers['Authorization'] = 'Guest ${existing.guestTrackingToken!.trim()}';
    }
    return Options(
      receiveTimeout: const Duration(seconds: 6),
      headers: headers.isEmpty ? null : headers,
    );
  }

  CustomerOrder? _findCachedOrder(String orderId) {
    final currentUid = _resolveCurrentUid();
    final local = _loadLocalOrders(currentUid);
    final match = local.where((o) => o.id == orderId).firstOrNull;
    if (match != null || currentUid == null) return match;
    return _loadLocalOrders(null).where((o) => o.id == orderId).firstOrNull;
  }

  Future<void> _updateCachedFeedbackState(
    String orderId, {
    int? rating,
    bool? feedbackSubmitted,
    bool? feedbackDismissed,
  }) async {
    final currentUid = _resolveCurrentUid();
    var list = _loadLocalOrders(currentUid);
    var targetUid = currentUid;
    var idx = list.indexWhere((o) => o.id == orderId);
    if (idx == -1 && currentUid != null) {
      final guestList = _loadLocalOrders(null);
      final gIdx = guestList.indexWhere((o) => o.id == orderId);
      if (gIdx != -1) {
        list = guestList;
        targetUid = null;
        idx = gIdx;
      }
    }
    if (idx != -1) {
      list[idx] = list[idx].copyWith(
        rating: rating,
        feedbackSubmitted: feedbackSubmitted,
        feedbackDismissed: feedbackDismissed,
      );
      await _saveLocalOrders(list, targetUid);
    }
  }

  @override
  Future<void> submitDishFeedback(
    String orderId, {
    int? overallRating,
    String? feedback,
    List<DishFeedbackSubmission> dishRatings = const [],
  }) async {
    final existing = _findCachedOrder(orderId);
    if (_dio != null) {
      await _dio.post(
        '/api/marketplace/orders/$orderId/feedback',
        data: {
          if (overallRating != null) 'rating': overallRating,
          if (feedback != null && feedback.trim().isNotEmpty)
            'feedback': feedback.trim(),
          if (dishRatings.isNotEmpty)
            'dishRatings': dishRatings.map((d) => d.toJson()).toList(),
        },
        options: _buildFeedbackRequestOptions(existing),
      );
    }
    await _updateCachedFeedbackState(
      orderId,
      rating: overallRating,
      feedbackSubmitted: true,
    );
  }

  @override
  Future<void> dismissFeedbackPrompt(String orderId) async {
    final existing = _findCachedOrder(orderId);
    await _updateCachedFeedbackState(orderId, feedbackDismissed: true);
    if (_dio != null) {
      try {
        await _dio.post(
          '/api/marketplace/orders/$orderId/feedback/dismiss',
          options: _buildFeedbackRequestOptions(existing),
        );
      } catch (_) {}
    }
  }

  @override
  Future<CustomerOrder?> getOrderById(String orderId) async {
    final currentUid = _resolveCurrentUid();
    final localOrders = _loadLocalOrders(currentUid);
    var existing = localOrders.where((o) => o.id == orderId).firstOrNull;
    if (existing == null && currentUid != null) {
      final guestOrders = _loadLocalOrders(null);
      existing = guestOrders.where((o) => o.id == orderId).firstOrNull;
    }

    // 1. Try fetching live tracking from backend first
    if (_dio != null) {
      try {
        final currentUser = _currentUser;
        final isGuest = currentUser == null || currentUser.isAnonymous;
        final String endpoint = isGuest
            ? '/api/marketplace/orders/$orderId/guest-tracking'
            : '/api/marketplace/orders/$orderId/tracking';

        final Map<String, String>? authOptions;
        String? phone = existing?.customerPhone;
        if (isGuest) {
          final token = existing?.guestTrackingToken;
          authOptions = (token != null && token.isNotEmpty)
              ? {'Authorization': 'Guest $token'}
              : null;
        } else {
          authOptions = (currentUser != null)
              ? {'Authorization': 'Bearer ${await currentUser.getIdToken()}'}
              : null;
        }

        final res = await _dio.get(
          endpoint,
          queryParameters: (isGuest && phone != null && phone.isNotEmpty)
              ? {'phone': phone}
              : null,
          options: authOptions != null
              ? Options(headers: authOptions, receiveTimeout: const Duration(seconds: 4))
              : Options(receiveTimeout: const Duration(seconds: 4)),
        );
        if (res.statusCode == 200 && res.data is Map) {
          final rawMap = res.data as Map<String, dynamic>;
          final mappedOrder = _mapTrackingResponseToOrder(rawMap, orderId, existing);
          if (mappedOrder != null) {
            final targetPartitionUid = mappedOrder.customerId ?? currentUid;
            final scopedList = _loadLocalOrders(targetPartitionUid);
            final idx = scopedList.indexWhere((o) => o.id == orderId);
            if (idx != -1) {
              scopedList[idx] = mappedOrder;
            } else {
              scopedList.insert(0, mappedOrder);
            }
            await _saveLocalOrders(scopedList, targetPartitionUid);
            return mappedOrder;
          }
        }
      } catch (e) {
        debugPrint('[OrdersRepository] getTracking API note: $e');
      }
    }

    // 2. Try Firestore
    if (_firestore != null) {
      try {
        final doc = await _firestore.collection('orders').doc(orderId).get();
        if (doc.exists && doc.data() != null) {
          final data = doc.data()!;
          data['id'] = doc.id;
          final order = CustomerOrder.fromJson(data);
          final targetPartitionUid = order.customerId ?? currentUid;
          final scopedList = _loadLocalOrders(targetPartitionUid);
          final idx = scopedList.indexWhere((o) => o.id == orderId);
          if (idx != -1) {
            scopedList[idx] = order;
          } else {
            scopedList.insert(0, order);
          }
          await _saveLocalOrders(scopedList, targetPartitionUid);
          return order;
        }

        // Also query by orderNumber if orderId is a reference like "862096"
        final cleanRef = orderId.replaceAll('#', '').trim();
        final numQuery = int.tryParse(cleanRef);
        if (numQuery != null) {
          final querySnap = await _firestore
              .collection('orders')
              .where('orderNumber', isEqualTo: numQuery)
              .limit(1)
              .get();
          if (querySnap.docs.isNotEmpty) {
            final qDoc = querySnap.docs.first;
            final data = qDoc.data();
            data['id'] = qDoc.id;
            final order = CustomerOrder.fromJson(data);
            final targetPartitionUid = order.customerId ?? currentUid;
            final scopedList = _loadLocalOrders(targetPartitionUid);
            final idx = scopedList.indexWhere((o) => o.id == order.id);
            if (idx != -1) {
              scopedList[idx] = order;
            } else {
              scopedList.insert(0, order);
            }
            await _saveLocalOrders(scopedList, targetPartitionUid);
            return order;
          }
        }
      } catch (_) {}
    }

    // 3. Fallback to local persistent cache
    final list = await getOrders();
    try {
      return list.firstWhere((o) => o.id == orderId);
    } catch (_) {
      return existing ?? (list.isNotEmpty ? list.first : null);
    }
  }

  @visibleForTesting
  CustomerOrder? mapTrackingResponseForTest(
      Map<String, dynamic> rawMap, String orderId, [CustomerOrder? existing]) {
    return _mapTrackingResponseToOrder(rawMap, orderId, existing);
  }

  CustomerOrder? _mapTrackingResponseToOrder(
      Map<String, dynamic> rawMap, String orderId, [CustomerOrder? existing]) {
    try {
      final Map<String, dynamic> data = (rawMap['value'] is Map)
          ? Map<String, dynamic>.from(rawMap['value'] as Map)
          : (rawMap['data'] is Map)
              ? Map<String, dynamic>.from(rawMap['data'] as Map)
              : rawMap;

      final serverStatus = data['status'] as String? ??
          data['orderStatus'] as String? ??
          data['lifecycleStatus'] as String?;

      final (parsedStatus, parsedStep) = CustomerOrder.resolveLifecycleStatus(
        status: data['status'] as String? ?? (serverStatus == null ? existing?.status : null),
        orderStatus: data['orderStatus'] as String?,
        lifecycleStatus: data['lifecycleStatus'] as String?,
      );

      final restaurant = data['restaurant'] as Map<String, dynamic>?;
      final kName = restaurant?['displayName'] as String? ??
          data['displayName'] as String? ??
          data['kitchenName'] as String? ??
          existing?.kitchenName ??
          'Kitchen';
      final kId = restaurant?['restaurantId'] as String? ??
          data['restaurantId'] as String? ??
          data['tenantId'] as String? ??
          existing?.kitchenId ??
          '';
      final kAddr = restaurant?['address'] as String? ??
          (data['kitchenAddress'] as String?) ??
          existing?.kitchenAddress ??
          (kId.contains('pune')
              ? 'Near Kumar Galaxy, Bhusari Colony, Kothrud, Pune - 411038'
              : '');
      final kPhone = restaurant?['phone'] as String? ??
          restaurant?['contactPhone'] as String? ??
          data['kitchenPhone'] as String? ??
          existing?.kitchenPhone;

      final serverTotal = (data['grandTotal'] as num?)?.toInt() ??
          (data['totalAmount'] as num?)?.toInt() ??
          (data['total'] as num?)?.toInt() ??
          ((data['pricing'] is Map ? (data['pricing'] as Map)['total'] as num? : null)?.toInt());

      final parsedCreatedAt = data['createdAt'] != null
          ? DateTime.tryParse(data['createdAt'].toString())
          : null;

      final orderNumberStr = data['orderNumber']?.toString() ?? existing?.orderNumber;

      final Map<String, dynamic>? deliveryMap = data['delivery'] is Map
          ? Map<String, dynamic>.from(data['delivery'] as Map)
          : (data['deliveryMetadata'] is Map
              ? Map<String, dynamic>.from(data['deliveryMetadata'] as Map)
              : (data.containsKey('delivery') ? null : data));
      final parsedDelivery = deliveryMap != null
          ? DeliveryTrackingInfo.fromTrackingMap(deliveryMap)
          : null;

      final feedbackMap = data['feedback'] is Map
          ? Map<String, dynamic>.from(data['feedback'] as Map)
          : null;
      final feedbackEligible = (feedbackMap?['eligible'] as bool?) ??
          existing?.feedbackEligible ??
          false;
      final feedbackSubmitted = (feedbackMap?['submitted'] as bool?) ??
          existing?.feedbackSubmitted ??
          false;
      final feedbackDismissed = (feedbackMap?['dismissed'] as bool?) ??
          existing?.feedbackDismissed ??
          false;

      final pm = (data['paymentMethod'] ?? '').toString().trim().toLowerCase();
      final bool isCod = pm == 'cod' || data['isCOD'] == true;

      return CustomerOrder(
        id: orderId,
        orderNumber: orderNumberStr,
        kitchenId: kId,
        kitchenName: kName,
        kitchenAddress: kAddr,
        kitchenPhone: kPhone,
        items: existing?.items ?? const [],
        total: serverTotal ?? existing?.total ?? 0,
        status: parsedStatus,
        statusStep: parsedStep,
        eta: parsedStatus == 'delivered'
            ? 'Delivered'
            : parsedStatus == 'cancelled'
                ? 'Cancelled'
                : (data['eta'] as String? ?? existing?.eta ?? 'Arriving in 20 mins'),
        paymentMode: isCod
            ? 'Cash on Delivery (COD)'
            : (data['paymentStatus'] != null
                ? 'Direct UPI (${data['paymentStatus']})'
                : existing?.paymentMode ?? 'Cash on Delivery (COD)'),
        deliveryAddress: data['deliveryAddress'] as String? ?? existing?.deliveryAddress ?? 'Delivery Address',
        createdAt: parsedCreatedAt ?? existing?.createdAt ?? DateTime.now(),
        rating: existing?.rating,
        customerId: existing?.customerId,
        customerName: existing?.customerName,
        customerPhone: existing?.customerPhone,
        guestTrackingToken: existing?.guestTrackingToken,
        paymentClaimStatus: existing?.paymentClaimStatus,
        delivery: parsedDelivery,
        feedbackEligible: feedbackEligible,
        feedbackSubmitted: feedbackSubmitted,
        feedbackDismissed: feedbackDismissed,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<PaymentClaimResult> claimPayment(
    String orderId, {
    required String phone,
    String? upiReference,
  }) async {
    if (_dio == null) {
      return PaymentClaimResult(
        orderId,
        PaymentClaimStatus.failed,
        message: 'Network unavailable; payment claim not sent.',
      );
    }

    final currentUid = _resolveCurrentUid();
    var existing = _loadLocalOrders(currentUid).where((o) => o.id == orderId).toList();
    var targetUid = currentUid;
    if (existing.isEmpty && currentUid != null) {
      existing = _loadLocalOrders(null).where((o) => o.id == orderId).toList();
      if (existing.isNotEmpty) targetUid = null;
    }
    final CustomerOrder? current = existing.isNotEmpty ? existing.first : null;

    try {
      final response = await _dio.post(
        '/api/marketplace/orders/$orderId/payment-claim',
        data: {
          'phone': phone,
          'upiReference':
              (upiReference == null || upiReference.trim().isEmpty)
                  ? 'UPI_APP_PAYMENT'
                  : upiReference.trim(),
        },
        options: Options(receiveTimeout: const Duration(seconds: 4)),
      );

      final ok = response.data is Map &&
          (response.data as Map<String, dynamic>)['ok'] == true;
      final message = response.data is Map
          ? (response.data as Map<String, dynamic>)['error'] is Map
              ? ((response.data as Map<String, dynamic>)['error'] as Map)
                      ['message'] as String?
              : (response.data as Map<String, dynamic>)['message'] as String?
          : null;

      final status = ok ? PaymentClaimStatus.verified : PaymentClaimStatus.failed;
      final resolved = current?.copyWith(
            paymentClaimStatus: status,
            status: ok && (current.status == 'pending_payment' || current.status == 'pending')
                ? 'placed'
                : current.status,
            statusStep: ok && (current.statusStep == 0) ? 1 : current.statusStep,
          ) ??
          CustomerOrder(
            id: orderId,
            kitchenId: '',
            kitchenName: '',
            total: 0,
            status: ok ? 'placed' : 'pending_payment',
            statusStep: ok ? 1 : 0,
            eta: '',
            paymentMode: 'UPI (Awaiting Verification)',
            createdAt: DateTime.now(),
            items: const [],
            paymentClaimStatus: status,
          );

      final list = _loadLocalOrders(targetUid);
      list.removeWhere((o) => o.id == orderId);
      list.insert(0, resolved);
      await _saveLocalOrders(list, targetUid);

      return PaymentClaimResult(orderId, status, message: message);
    } catch (e) {
      final resolved = current?.copyWith(
            paymentClaimStatus: PaymentClaimStatus.pending,
          ) ??
          CustomerOrder(
            id: orderId,
            kitchenId: '',
            kitchenName: '',
            total: 0,
            status: 'pending_payment',
            statusStep: 0,
            eta: '',
            paymentMode: 'UPI (Awaiting Verification)',
            createdAt: DateTime.now(),
            items: const [],
            paymentClaimStatus: PaymentClaimStatus.pending,
          );

      final list = _loadLocalOrders(targetUid);
      list.removeWhere((o) => o.id == orderId);
      list.insert(0, resolved);
      await _saveLocalOrders(list, targetUid);

      return PaymentClaimResult(
        orderId,
        PaymentClaimStatus.pending,
        message: 'Payment claim not sent: $e',
      );
    }
  }
}
