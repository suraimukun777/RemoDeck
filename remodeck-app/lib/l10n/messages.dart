/// Localized strings that depend on app values (failures, shortcut ids).
library;

import '../services/purchase_service.dart' show PurchaseEvent;
import '../services/remote_session.dart';
import 'app_localizations.dart';

export 'app_localizations.dart';

/// The user-facing reason for [f].
String failureMessage(AppLocalizations l, SessionFailure f) => switch (f) {
  SessionFailure.unreachable => l.failureUnreachable,
  SessionFailure.denied => l.failureDenied,
  SessionFailure.timeout => l.failureTimeout,
  SessionFailure.rateLimited => l.failureRateLimited,
  SessionFailure.notPaired => l.failureNotPaired,
  SessionFailure.versionMismatch => l.failureVersionMismatch,
  SessionFailure.macIdentityChanged => l.failureMacIdentityChanged,
  SessionFailure.takenOver => l.failureTakenOver,
  SessionFailure.macPermissionMissing => l.failureMacPermissionMissing,
  SessionFailure.localNetworkDenied => l.failureLocalNetworkDenied,
  SessionFailure.busyPairing => l.failureBusyPairing,
  SessionFailure.pairingLimited => l.failurePairingLimited,
  SessionFailure.protocolError => l.failureProtocolError,
  SessionFailure.storageFailed => l.failureStorageFailed,
  SessionFailure.localError => l.failureLocalError,
};

/// Short single-line label for a shortcut id (see `shortcuts.dart`).
String shortcutLabel(AppLocalizations l, String id) => switch (id) {
  'copy' => l.shortcutCopy,
  'paste' => l.shortcutPaste,
  'cut' => l.shortcutCut,
  'undo' => l.shortcutUndo,
  'redo' => l.shortcutRedo,
  'select_all' => l.shortcutSelectAll,
  'save' => l.shortcutSave,
  'find' => l.shortcutFind,
  'new_tab' => l.shortcutNewTab,
  'close_tab' => l.shortcutCloseTab,
  'app_switch' => l.shortcutAppSwitch,
  'desktop_left' => l.shortcutDesktopLeft,
  'desktop_right' => l.shortcutDesktopRight,
  'mission_control' => l.shortcutMissionControl,
  _ => throw ArgumentError.value(id, 'id', 'unknown shortcut'),
};

/// The SnackBar text for a store event.
String purchaseEventMessage(AppLocalizations l, PurchaseEvent e) => switch (e) {
  PurchaseEvent.activated => l.purchaseActivated,
  PurchaseEvent.pending => l.purchasePending,
  PurchaseEvent.failed || PurchaseEvent.error => l.purchaseFailed,
  PurchaseEvent.canceled => l.purchaseCanceled,
  PurchaseEvent.unavailable => l.productUnavailable,
};
