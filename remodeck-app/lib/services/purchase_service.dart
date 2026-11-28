import 'dart:async';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:remodeck/services/pro_service.dart';

/// What the settings screen needs from the store.
abstract class PurchaseGateway {
  String get price;
  Stream<String> get statusStream;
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

  final _statusController = StreamController<String>.broadcast();
  @override
  Stream<String> get statusStream => _statusController.stream;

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
          _statusController.add('Purchase error');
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
      _statusController.add('Product not available');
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
            _statusController.add('Pro activated!');
            if (purchase.status == PurchaseStatus.restored &&
                _restoreWaiter?.isCompleted == false) {
              _restoreWaiter!.complete(true);
            }
            if (purchase.pendingCompletePurchase) {
              _iap.completePurchase(purchase);
            }
            break;
          case PurchaseStatus.error:
            _statusController.add('Purchase failed');
            break;
          case PurchaseStatus.pending:
            _statusController.add('Processing...');
            break;
          case PurchaseStatus.canceled:
            _statusController.add('Purchase canceled');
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
