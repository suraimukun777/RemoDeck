import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:remodeck/services/pro_service.dart';
import 'package:remodeck/services/purchase_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeIap implements InAppPurchase {
  final ctl = StreamController<List<PurchaseDetails>>.broadcast();
  int restores = 0, buys = 0, completes = 0;

  /// Purchases delivered on the stream when restorePurchases is called.
  List<PurchaseDetails> onRestore = const [];

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => ctl.stream;
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> ids) async =>
      ProductDetailsResponse(
        productDetails: [
          ProductDetails(
            id: 'remodeck_pro',
            title: 'Pro',
            description: '',
            price: '¥480',
            rawPrice: 480,
            currencyCode: 'JPY',
          ),
        ],
        notFoundIDs: const [],
      );
  @override
  Future<void> restorePurchases({String? applicationUserName}) async {
    restores++;
    if (onRestore.isNotEmpty) ctl.add(onRestore);
  }

  @override
  Future<bool> buyNonConsumable({required PurchaseParam purchaseParam}) async {
    buys++;
    return true;
  }

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async => completes++;

  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('$i');
}

PurchaseDetails purchase(PurchaseStatus status) => PurchaseDetails(
  productID: 'remodeck_pro',
  verificationData: PurchaseVerificationData(
    localVerificationData: '',
    serverVerificationData: '',
    source: 'app_store',
  ),
  transactionDate: null,
  status: status,
);

void main() {
  late FakeIap iap;
  late ProService pro;
  late PurchaseService svc;
  late List<PurchaseEvent> all, user;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    pro = ProService(await SharedPreferences.getInstance());
    iap = FakeIap();
    svc = PurchaseService(pro, iap: iap);
    all = [];
    user = [];
    svc.statusStream.listen(all.add);
    svc.userEvents.listen(user.add);
    await svc.initialize();
  });

  tearDown(() => svc.dispose());

  Future<void> flush() => Future<void>.delayed(Duration.zero);

  test('launch does not call restorePurchases', () async {
    expect(iap.restores, 0);
    expect(svc.price, '¥480');
  });

  test('unfinished transaction at launch activates Pro silently', () async {
    final p = purchase(PurchaseStatus.purchased)
      ..pendingCompletePurchase = true;
    iap.ctl.add([p]);
    await flush();
    expect(pro.isPro, isTrue);
    expect(all, [PurchaseEvent.activated]);
    expect(user, isEmpty, reason: 'no SnackBar for a store-initiated event');
    expect(iap.completes, 1);
  });

  test('store failure not started by the user is not shown', () async {
    iap.ctl.add([purchase(PurchaseStatus.error)]);
    await flush();
    expect(all, [PurchaseEvent.failed]);
    expect(user, isEmpty);
  });

  test('user purchase events are shown; flow ends at a final event', () async {
    await svc.buyPro();
    iap.ctl.add([purchase(PurchaseStatus.pending)]);
    await flush();
    iap.ctl.add([purchase(PurchaseStatus.purchased)]);
    await flush();
    expect(user, [PurchaseEvent.pending, PurchaseEvent.activated]);
    expect(pro.isPro, isTrue);

    // A later store-initiated event is not shown.
    iap.ctl.add([purchase(PurchaseStatus.canceled)]);
    await flush();
    expect(user, [PurchaseEvent.pending, PurchaseEvent.activated]);
    expect(all.last, PurchaseEvent.canceled);
  });

  test('user cancel is shown', () async {
    await svc.buyPro();
    iap.ctl.add([purchase(PurchaseStatus.canceled)]);
    await flush();
    expect(user, [PurchaseEvent.canceled]);
  });

  test('user restore is shown and reports success', () async {
    iap.onRestore = [purchase(PurchaseStatus.restored)];
    expect(await svc.restorePurchases(), isTrue);
    expect(user, [PurchaseEvent.activated]);
    expect(pro.isPro, isTrue);
    // After the restore finished, further restored events stay silent.
    iap.ctl.add([purchase(PurchaseStatus.restored)]);
    await flush();
    expect(user, [PurchaseEvent.activated]);
  });
}
