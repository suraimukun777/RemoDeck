import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../theme.dart';

/// Free tier: an anchored adaptive banner under [child] (the whole app).
///
/// Takes no space until an ad has loaded (no empty box when offline), and
/// keeps a gap above the ad so it is never right against the action bar
/// (AdMob prohibits placements that invite accidental clicks).
class BannerSlot extends StatefulWidget {
  const BannerSlot({super.key, required this.adUnitId, required this.child});

  final String adUnitId;
  final Widget child;

  /// Space between the app's controls and the ad.
  static const gap = 10.0;

  @override
  State<BannerSlot> createState() => _BannerSlotState();
}

class _BannerSlotState extends State<BannerSlot> {
  BannerAd? _ad;
  bool _loaded = false;
  double? _width;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final w = MediaQuery.sizeOf(context).width;
    if (w != _width) {
      _width = w;
      _load(w);
    }
  }

  Future<void> _load(double width) async {
    if (widget.adUnitId.isEmpty) return;
    final size = await AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(
      width.truncate(),
    );
    if (!mounted || size == null) return;
    final old = _ad;
    final ad = BannerAd(
      adUnitId: widget.adUnitId,
      size: size,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) {
          if (mounted) setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, _) {
          ad.dispose();
          if (mounted && identical(_ad, ad)) {
            setState(() {
              _ad = null;
              _loaded = false;
            });
          }
        },
      ),
    );
    setState(() {
      _ad = ad;
      _loaded = false;
    });
    old?.dispose();
    ad.load();
  }

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (ad == null || !_loaded) return widget.child;
    final colors = RemoDeckColors.of(context);
    return ColoredBox(
      color: colors.background,
      child: Column(
        children: [
          // The banner sits in the bottom safe area, so the app above must
          // not pad for it again.
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeBottom: true,
              child: widget.child,
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.only(top: BannerSlot.gap),
              child: SizedBox(
                key: const Key('banner_ad'),
                width: ad.size.width.toDouble(),
                height: ad.size.height.toDouble(),
                child: AdWidget(ad: ad),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
