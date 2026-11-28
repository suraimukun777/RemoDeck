import 'package:flutter/material.dart';
import '../l10n/messages.dart';
import '../theme.dart';

/// "482913" -> "482 913".
String groupSas(String sas) =>
    sas.length == 6 ? '${sas.substring(0, 3)} ${sas.substring(3)}' : sas;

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
    final l = AppLocalizations.of(context);
    final colors = RemoDeckColors.of(context);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          // Full width so every line is centred on the screen, not on the
          // widest child.
          child: SizedBox(
            width: double.infinity,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (macName != null)
                  Text(
                    macName!,
                    key: const Key('pairing_mac_name'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 16, color: colors.textMuted),
                  ),
                const SizedBox(height: 12),
                Text(
                  l.allowOnMac,
                  maxLines: 1,
                  softWrap: false,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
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
                  child: Text(l.cancel, maxLines: 1, softWrap: false),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
