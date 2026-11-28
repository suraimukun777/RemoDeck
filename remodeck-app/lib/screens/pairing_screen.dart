import 'package:flutter/material.dart';
import 'strings_tmp.dart';

/// Shown while the user approves the pairing on the Mac.
class PairingScreen extends StatelessWidget {
  const PairingScreen({
    super.key,
    required this.macName,
    required this.sas,
    required this.onCancel,
  });

  final String? macName;

  /// Six digits, or null until the handshake produced them.
  final String? sas;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (macName != null)
                Text(
                  macName!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    color: Color(0xFF64748B),
                  ),
                ),
              const SizedBox(height: 12),
              const Text(
                kAllowOnMac,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 32),
              if (sas != null)
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    groupSas(sas!),
                    maxLines: 1,
                    softWrap: false,
                    style: const TextStyle(
                      fontSize: 56,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 6,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                )
              else
                const CircularProgressIndicator(),
              const SizedBox(height: 40),
              TextButton(
                onPressed: onCancel,
                child: const Text(kCancel, maxLines: 1, softWrap: false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
