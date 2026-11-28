import 'package:flutter/material.dart';
import 'package:remodeck/l10n/messages.dart';
import 'package:remodeck/theme.dart';

/// Free tier: every 15 minutes, watch a short ad or upgrade to Pro.
class UsageTimerDialog extends StatelessWidget {
  final VoidCallback onWatchAd;
  final VoidCallback onUpgradePro;

  const UsageTimerDialog({
    super.key,
    required this.onWatchAd,
    required this.onUpgradePro,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = RemoDeckColors.of(context);
    return AlertDialog(
      backgroundColor: c.surface,
      title: Text(
        l.usageGateTitle,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: c.text, fontSize: 18),
        textAlign: TextAlign.center,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.timer, size: 48, color: c.primary),
          const SizedBox(height: 16),
          Text(
            l.usageGateBody,
            key: const Key('usage_gate_body'),
            style: TextStyle(color: c.textMuted, fontSize: 14),
            textAlign: TextAlign.center,
          ),
        ],
      ),
      actions: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ElevatedButton.icon(
              onPressed: onWatchAd,
              icon: const Icon(Icons.ad_units),
              label: Text(l.usageGateWatchAd, maxLines: 1, softWrap: false),
              style: ElevatedButton.styleFrom(
                backgroundColor: c.primaryFill,
                foregroundColor: c.onPrimary,
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: onUpgradePro,
              icon: const Icon(Icons.star),
              label: Text(l.usageGateUpgrade, maxLines: 1, softWrap: false),
              style: OutlinedButton.styleFrom(
                foregroundColor: c.primary,
                side: BorderSide(color: c.primary),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
