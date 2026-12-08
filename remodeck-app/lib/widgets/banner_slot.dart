import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../theme.dart';

/// Free tier: an anchored adaptive banner under [child] (the whole app).
///
/// Takes no space until an ad has loaded (no empty box when offline), and
/// keeps a gap above the ad so it is never right against the action bar
/// (AdMob prohibits placements that invite accidental clicks).
class BannerSlot extends StatefulWidget {
  const BannerSlot({
    super.key,
    required this.adUnitId,
    required this.child,
    this.enabled,
  });

  final String adUnitId;

  /// Ads may be requested (ad consent, UMP). Null: always.
  final ValueListenable<bool>? enabled;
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

  bool get _enabled => widget.enabled?.value ?? true;

  @override
  void initState() {
    super.initState();
    widget.enabled?.addListener(_onEnabledChanged);
  }

  @override
  void didUpdateWidget(BannerSlot old) {
    super.didUpdateWidget(old);
    if (old.enabled != widget.enabled) {
      old.enabled?.removeListener(_onEnabledChanged);
      widget.enabled?.addListener(_onEnabledChanged);
      _onEnabledChanged();
    }
  }

  void _onEnabledChanged() {
    if (_enabled) {
      final w = _width;
      if (w != null && _ad == null) _load(w);
    } else if (_ad != null) {
      final ad = _ad;
      setState(() {
        _ad = null;
        _loaded = false;
      });
      ad?.dispose();
    }
  }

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
    if (widget.adUnitId.isEmpty || !_enabled) return;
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
    widget.enabled?.removeListener(_onEnabledChanged);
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
