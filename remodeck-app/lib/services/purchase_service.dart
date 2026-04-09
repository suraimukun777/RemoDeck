import 'dart:async';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:remodeck/services/pro_service.dart';

class PurchaseService {
  static const _proProductId = 'remodeck_pro';

  final InAppPurchase _iap = InAppPurchase.instance;
  final ProService _proService;
  StreamSubscription<List<PurchaseDetails>>? _subscription;

  final _statusController = StreamController<String>.broadcast();
  Stream<String> get statusStream => _statusController.stream;

  ProductDetails? _proProduct;
  bool get isAvailable => _proProduct != null;
  String get price => _proProduct?.price ?? '\$4.99';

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

  Future<void> buyPro() async {
    if (_proProduct == null) {
      _statusController.add('Product not available');
      return;
    }
    final purchaseParam = PurchaseParam(productDetails: _proProduct!);
    await _iap.buyNonConsumable(purchaseParam: purchaseParam);
  }

  Future<void> restorePurchases() async {
    await _iap.restorePurchases();
  }

  void _onPurchaseUpdate(List<PurchaseDetails> purchases) {
    for (final purchase in purchases) {
      if (purchase.productID == _proProductId) {
        switch (purchase.status) {
          case PurchaseStatus.purchased:
          case PurchaseStatus.restored:
            _proService.activatePro();
            _statusController.add('Pro activated!');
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
