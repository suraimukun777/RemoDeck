import 'dart:async';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:remodeck/services/pro_service.dart';

/// Store events; the UI turns them into localized messages.
enum PurchaseEvent { activated, pending, failed, canceled, error, unavailable }

/// What the settings screen needs from the store.
abstract class PurchaseGateway {
  String get price;

  /// Every store event, including ones the store delivers on its own
  /// (unfinished transactions at launch).
  Stream<PurchaseEvent> get statusStream;

  /// Only events of a purchase / restore the user started in this session
  /// (the ones worth a SnackBar).
  Stream<PurchaseEvent> get userEvents;
  Future<void> buyPro();

  /// True if a previous purchase was restored.
  Future<bool> restorePurchases();
}

/// Shown until the store returns the real localized price.
const kFallbackPrice = '\$2.99';

class PurchaseService implements PurchaseGateway {
  static const _proProductId = 'remodeck_pro';

  final InAppPurchase _iap;
  final ProService _proService;
  StreamSubscription<List<PurchaseDetails>>? _subscription;

  final _statusController = StreamController<PurchaseEvent>.broadcast();
  final _userController = StreamController<PurchaseEvent>.broadcast();
  @override
  Stream<PurchaseEvent> get statusStream => _statusController.stream;
  @override
  Stream<PurchaseEvent> get userEvents => _userController.stream;

  /// A user-started buy is in flight (until a final event; Ask to Buy's
  /// `pending` keeps it open for the rest of the session).
  bool _buying = false;

  ProductDetails? _proProduct;
  bool get isAvailable => _proProduct != null;
  @override
  String get price => _proProduct?.price ?? kFallbackPrice;

  PurchaseService(this._proService, {InAppPurchase? iap})
    : _iap = iap ?? InAppPurchase.instance;

  Future<void> initialize() async {
    try {
      final available = await _iap.isAvailable();
      if (!available) return;

      _subscription = _iap.purchaseStream.listen(
        _onPurchaseUpdate,
        onError: (error) {
          final user = _buying || _restoreWaiter?.isCompleted == false;
          _buying = false;
          _emit(PurchaseEvent.error, user: user);
        },
      );

      // Load product details
      final response = await _iap.queryProductDetails({_proProductId});
      if (response.productDetails.isNotEmpty) {
        _proProduct = response.productDetails.first;
      }
      // No restore at launch: unfinished transactions arrive on
      // purchaseStream by themselves and Pro is persisted (is_pro). Restoring
      // is the user's "Restore Purchases" action.
    } catch (e) {
      // IAP not configured yet — app still works without it
    }
  }

  @override
  Future<void> buyPro() async {
    if (_proProduct == null) {
      _emit(PurchaseEvent.unavailable, user: true);
      return;
    }
    _buying = true;
    final purchaseParam = PurchaseParam(productDetails: _proProduct!);
    try {
      await _iap.buyNonConsumable(purchaseParam: purchaseParam);
    } catch (_) {
      _buying = false;
      rethrow;
    }
  }

  void _emit(PurchaseEvent e, {required bool user}) {
    if (_statusController.isClosed) return;
    _statusController.add(e);
    if (user) _userController.add(e);
  }

  @override
  Future<bool> restorePurchases() async {
    final waiter = _restoreWaiter = Completer<bool>();
    try {
      await _iap.restorePurchases();
      return await waiter.future.timeout(
        const Duration(seconds: 5),
        onTimeout: () => false,
      );
    } finally {
      if (identical(_restoreWaiter, waiter)) _restoreWaiter = null;
    }
  }

  Completer<bool>? _restoreWaiter;

  void _onPurchaseUpdate(List<PurchaseDetails> purchases) {
    for (final purchase in purchases) {
      if (purchase.productID != _proProductId) continue;
      final restoring = _restoreWaiter?.isCompleted == false;
      final user = _buying || restoring;
      switch (purchase.status) {
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          _proService.activatePro();
          _buying = false;
          _emit(PurchaseEvent.activated, user: user);
          if (purchase.status == PurchaseStatus.restored && restoring) {
            _restoreWaiter!.complete(true);
          }
        case PurchaseStatus.error:
          _buying = false;
          _emit(PurchaseEvent.failed, user: user);
        case PurchaseStatus.pending:
          _emit(PurchaseEvent.pending, user: user);
        case PurchaseStatus.canceled:
          _buying = false;
          _emit(PurchaseEvent.canceled, user: user);
      }
      // Finish every non-pending transaction (iOS keeps redelivering
      // unfinished ones, failed ones included).
      if (purchase.pendingCompletePurchase) {
        _iap.completePurchase(purchase);
      }
    }
  }

  void dispose() {
    _subscription?.cancel();
    _statusController.close();
    _userController.close();
  }
}
