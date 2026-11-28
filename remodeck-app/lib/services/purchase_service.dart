import 'dart:async';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:remodeck/services/pro_service.dart';

/// Store events; the UI turns them into localized messages.
enum PurchaseEvent { activated, pending, failed, canceled, error, unavailable }

/// What the settings screen needs from the store.
abstract class PurchaseGateway {
  String get price;
  Stream<PurchaseEvent> get statusStream;
  Future<void> buyPro();
  /// True if a previous purchase was restored.
  Future<bool> restorePurchases();
}

/// Shown until the store returns the real localized price.
const kFallbackPrice = '\$2.99';

class PurchaseService implements PurchaseGateway {
  static const _proProductId = 'remodeck_pro';

  final InAppPurchase _iap = InAppPurchase.instance;
  final ProService _proService;
  StreamSubscription<List<PurchaseDetails>>? _subscription;

  final _statusController = StreamController<PurchaseEvent>.broadcast();
  @override
  Stream<PurchaseEvent> get statusStream => _statusController.stream;

  ProductDetails? _proProduct;
  bool get isAvailable => _proProduct != null;
  @override
  String get price => _proProduct?.price ?? kFallbackPrice;

  PurchaseService(this._proService);

  Future<void> initialize() async {
    try {
      final available = await _iap.isAvailable();
      if (!available) return;

      _subscription = _iap.purchaseStream.listen(
        _onPurchaseUpdate,
        onError: (error) {
          _statusController.add(PurchaseEvent.error);
        },
      );

      // Load product details
      final response = await _iap.queryProductDetails({_proProductId});
      if (response.productDetails.isNotEmpty) {
        _proProduct = response.productDetails.first;
      }

      // Restore previous purchases
      await _iap.restorePurchases();
    } catch (e) {
      // IAP not configured yet — app still works without it
    }
  }

  @override
  Future<void> buyPro() async {
    if (_proProduct == null) {
      _statusController.add(PurchaseEvent.unavailable);
      return;
    }
    final purchaseParam = PurchaseParam(productDetails: _proProduct!);
    await _iap.buyNonConsumable(purchaseParam: purchaseParam);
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
      if (purchase.productID == _proProductId) {
        switch (purchase.status) {
          case PurchaseStatus.purchased:
          case PurchaseStatus.restored:
            _proService.activatePro();
            _statusController.add(PurchaseEvent.activated);
            if (purchase.status == PurchaseStatus.restored &&
                _restoreWaiter?.isCompleted == false) {
              _restoreWaiter!.complete(true);
            }
            if (purchase.pendingCompletePurchase) {
              _iap.completePurchase(purchase);
            }
            break;
          case PurchaseStatus.error:
            _statusController.add(PurchaseEvent.failed);
            break;
          case PurchaseStatus.pending:
            _statusController.add(PurchaseEvent.pending);
            break;
          case PurchaseStatus.canceled:
            _statusController.add(PurchaseEvent.canceled);
            break;
        }
      }
    }
  }

  void dispose() {
    _subscription?.cancel();
    _statusController.close();
  }
}
