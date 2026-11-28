import 'package:flutter/material.dart';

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
    return AlertDialog(
      backgroundColor: const Color(0xFF1A1D27),
      title: const Text(
        'Continue Using RemoDeck',
        style: TextStyle(color: Color(0xFFE2E8F0), fontSize: 18),
        textAlign: TextAlign.center,
      ),
      content: const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.timer, size: 48, color: Color(0xFF3B82F6)),
          SizedBox(height: 16),
          Text(
            'Watch a short ad to keep using RemoDeck for another 15 minutes, or upgrade to Pro to remove ads forever.',
            style: TextStyle(color: Color(0xFF64748B), fontSize: 14),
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
              label: const Text('Watch Short Ad (+15 min)'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF3B82F6),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: onUpgradePro,
              icon: const Icon(Icons.star),
              label: const Text('Upgrade to Pro (No Ads)'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF3B82F6),
                side: const BorderSide(color: Color(0xFF3B82F6)),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
