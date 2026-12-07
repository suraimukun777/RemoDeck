import 'dart:async';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:remodeck/input/scroll_momentum.dart';
import 'package:remodeck/services/haptics.dart';
import 'package:remodeck/models/message.dart';
import 'package:remodeck/l10n/messages.dart';
import 'package:remodeck/theme.dart';

class Trackpad extends StatefulWidget {
  final void Function(RemoDeckMessage message) onMessage;

  /// Read at send time, so a change applies to the very next move.
  final ValueListenable<double>? sensitivity;

  /// True flips two-finger scrolling; default is natural scrolling.
  final ValueListenable<bool>? invertScroll;

  /// True while at least one finger is on the touch area.
  final ValueNotifier<bool>? touching;

  const Trackpad({
    super.key,
    required this.onMessage,
    this.sensitivity,
    this.invertScroll,
    this.touching,
  });

  @override
  State<Trackpad> createState() => _TrackpadState();
}

enum _GestureMode { none, move, scroll, threeFingerSwipe }

class _TrackpadState extends State<Trackpad> {
  DateTime _lastMoveTime = DateTime.fromMillisecondsSinceEpoch(0);
  static const _moveInterval = Duration(milliseconds: 16);
  static const _noiseThreshold = 0.5;

  // Per-pointer position tracking (key = pointer ID).
  final Map<int, Offset> _pointerPositions = {};
  int _maxPointersInGesture = 0;
  _GestureMode _gestureMode = _GestureMode.none;

  // Two-finger scroll: movement waiting for the next send (nothing is
  // dropped between sends), and the fling after the fingers lift.
  Offset _pendingScroll = Offset.zero;
  DateTime _lastScrollSend = DateTime.fromMillisecondsSinceEpoch(0);
  final _momentum = ScrollMomentum();
  Timer? _fling;
  static const _flingTick = Duration(milliseconds: 16);

  // 3-finger swipe accumulator.
  double _threeFingerDx = 0;
  double _threeFingerDy = 0;
  bool _threeFingerFired = false;
  static const _swipeThreshold = 60.0;

  // Hold/drag state (timer-based, 300ms).
  bool _isDragging = false;
  Timer? _holdTimer;
  double _pointerMovedDistance = 0;
  static const _holdDuration = Duration(milliseconds: 300);
  static const _holdMoveThreshold = 8.0; // cancel hold if moved too much

  // A hold-drag that barely moves still looks like a tap to GestureDetector
  // (it has no time limit), so taps are ignored for a moment after a drag.
  bool _tapSuppressed = false;
  Timer? _tapSuppressTimer;
  static const _tapSuppressAfterDrag = Duration(milliseconds: 500);

  @override
  void dispose() {
    _fling?.cancel();
    _holdTimer?.cancel();
    _tapSuppressTimer?.cancel();
    if (_isDragging) {
      _isDragging = false;
      widget.onMessage(RemoDeckMessage.mouseUp('left'));
    }
    final t = widget.touching;
    if (t != null && t.value) {
      // Defer: the notifier's listeners may rebuild during teardown. The
      // owner may have disposed the notifier by then, so guard the write.
      scheduleMicrotask(() {
        try {
          t.value = false;
        } catch (_) {
          // Notifier already disposed.
        }
      });
    }
    super.dispose();
  }

  RemoDeckColors get _c => RemoDeckColors.of(context);

  // ── Helpers ──

  void _sendMove(double dx, double dy) {
    final now = DateTime.now();
    if (now.difference(_lastMoveTime) < _moveInterval) return;
    if (dx.abs() < _noiseThreshold && dy.abs() < _noiseThreshold) return;
    _lastMoveTime = now;
    final k = widget.sensitivity?.value ?? 1.0;
    widget.onMessage(RemoDeckMessage.mouseMove(dx * k, dy * k));
  }

  void _sendClick(String button) {
    widget.onMessage(RemoDeckMessage.mouseClick(button));
  }

  void _onTap() {
    if (_tapSuppressed || _isDragging) return;
    Haptics.light();
    _sendClick('left');
  }

  void _sendDoubleClick() {
    if (_tapSuppressed || _isDragging) return;
    widget.onMessage(RemoDeckMessage.mouseDoubleClick('left'));
  }

  /// Ends a hold-drag: releases the button and swallows the tap the gesture
  /// detector will report for it.
  void _endDrag() {
    _isDragging = false;
    widget.onMessage(RemoDeckMessage.mouseUp('left'));
    _tapSuppressed = true;
    _tapSuppressTimer?.cancel();
    _tapSuppressTimer = Timer(
      _tapSuppressAfterDrag,
      () => _tapSuppressed = false,
    );
  }

  /// Finger-centroid movement while scrolling: accumulated and sent at most
  /// every [_moveInterval], so fast (120 Hz) touches lose no distance.
  void _scrollBy(Offset delta, Duration at) {
    _momentum.add(at, delta);
    _pendingScroll += delta;
    final now = DateTime.now();
    if (now.difference(_lastScrollSend) < _moveInterval) return;
    _lastScrollSend = now;
    _flushScroll();
  }

  void _flushScroll() {
    final d = _pendingScroll;
    _pendingScroll = Offset.zero;
    _emitScroll(d);
  }

  void _emitScroll(Offset d) {
    if (d.dx.abs() < _noiseThreshold && d.dy.abs() < _noiseThreshold) return;
    // Natural scrolling (macOS default): the content follows the fingers,
    // so fingers moving down send a positive dy (reveals what is above).
    final k =
        ScrollMomentum.gain * ((widget.invertScroll?.value ?? false) ? -1 : 1);
    widget.onMessage(
      RemoDeckMessage.scroll(
        (d.dx * k).clamp(-200.0, 200.0),
        (d.dy * k).clamp(-200.0, 200.0),
      ),
    );
  }

  /// Keeps scrolling after a quick lift, slowing down like a Mac trackpad.
  void _startFling(Offset velocity) {
    _fling?.cancel();
    var v = velocity;
    var carry = Offset.zero; // sub-pixel remainder between ticks
    _fling = Timer.periodic(_flingTick, (t) {
      final s = ScrollMomentum.step(v, _flingTick);
      if (s == null || !mounted) {
        t.cancel();
        _fling = null;
        return;
      }
      v = s.$2;
      carry += s.$1;
      if (carry.dx.abs() >= 1 || carry.dy.abs() >= 1) {
        _emitScroll(carry);
        carry = Offset.zero;
      }
    });
  }

  void _stopFling() {
    _fling?.cancel();
    _fling = null;
  }

  void _handleThreeFingerSwipe(double dx, double dy) {
    _threeFingerDx += dx;
    _threeFingerDy += dy;
    if (_threeFingerFired) return;

    if (_threeFingerDx.abs() > _threeFingerDy.abs() &&
        _threeFingerDx.abs() > _swipeThreshold) {
      _threeFingerFired = true;
      Haptics.medium();
      widget.onMessage(
        RemoDeckMessage.keyCombo(
          _threeFingerDx > 0 ? ['ctrl', 'right'] : ['ctrl', 'left'],
        ),
      );
    } else if (_threeFingerDy.abs() > _threeFingerDx.abs() &&
        _threeFingerDy.abs() > _swipeThreshold) {
      _threeFingerFired = true;
      Haptics.medium();
      widget.onMessage(
        RemoDeckMessage.keyCombo(
          _threeFingerDy < 0 ? ['ctrl', 'up'] : ['ctrl', 'down'],
        ),
      );
    }
  }

  void _resetGesture() {
    _gestureMode = _GestureMode.none;
    _maxPointersInGesture = 0;
    _threeFingerDx = 0;
    _threeFingerDy = 0;
    _threeFingerFired = false;
  }

  _GestureMode _resolveMode() {
    if (_gestureMode != _GestureMode.none) return _gestureMode;
    // iOS intercepts 3-finger swipes for undo/redo, so treat 3+ as scroll
    if (_maxPointersInGesture >= 2) {
      _gestureMode = _GestureMode.scroll;
    } else {
      _gestureMode = _GestureMode.move;
    }
    return _gestureMode;
  }

  // ── Pointer event handlers (tracks ALL pointers independently) ──

  void _onPointerDown(PointerDownEvent e) {
    // A new touch catches the page, like on a Mac trackpad.
    _stopFling();
    if (_pointerPositions.isEmpty) _momentum.reset();
    _pointerPositions[e.pointer] = e.localPosition;
    widget.touching?.value = true;
    if (_pointerPositions.length > _maxPointersInGesture) {
      _maxPointersInGesture = _pointerPositions.length;
    }
    // Start hold timer for single-finger only
    if (_pointerPositions.length == 1 && !_isDragging) {
      _pointerMovedDistance = 0;
      _holdTimer?.cancel();
      _holdTimer = Timer(_holdDuration, () {
        if (_pointerPositions.length == 1 &&
            _pointerMovedDistance < _holdMoveThreshold) {
          _isDragging = true;
          Haptics.medium();
          widget.onMessage(RemoDeckMessage.mouseDown('left'));
        }
      });
    } else {
      // Multi-finger: cancel hold
      _holdTimer?.cancel();
    }
  }

  void _onPointerMove(PointerMoveEvent e) {
    final prev = _pointerPositions[e.pointer];
    if (prev == null) return;
    final dx = e.localPosition.dx - prev.dx;
    final dy = e.localPosition.dy - prev.dy;
    _pointerPositions[e.pointer] = e.localPosition;
    _pointerMovedDistance += dx.abs() + dy.abs();

    if (dx.abs() < _noiseThreshold && dy.abs() < _noiseThreshold) return;

    final mode = _resolveMode();
    switch (mode) {
      case _GestureMode.move:
        _sendMove(dx, dy);
        break;
      case _GestureMode.scroll:
        // Each finger reports its own move: average them into the centroid.
        _scrollBy(
          Offset(dx, dy) / _pointerPositions.length.toDouble(),
          e.timeStamp,
        );
        break;
      case _GestureMode.threeFingerSwipe:
        _handleThreeFingerSwipe(dx, dy);
        break;
      case _GestureMode.none:
        break;
    }
  }

  void _onPointerUp(PointerUpEvent e) {
    _holdTimer?.cancel();
    if (_isDragging) _endDrag();
    _pointerPositions.remove(e.pointer);
    if (_pointerPositions.isEmpty) {
      if (_gestureMode == _GestureMode.scroll) {
        _flushScroll();
        final v = _momentum.flingVelocity(e.timeStamp);
        if (v != null) _startFling(v);
      }
      _resetGesture();
      widget.touching?.value = false;
    }
  }

  void _onPointerCancel(PointerCancelEvent e) {
    _holdTimer?.cancel();
    _pendingScroll = Offset.zero;
    if (_isDragging) _endDrag();
    _pointerPositions.remove(e.pointer);
    if (_pointerPositions.isEmpty) {
      _resetGesture();
      widget.touching?.value = false;
    }
  }

  // ── Build ──

  @override
  Widget build(BuildContext context) {
    return OrientationBuilder(
      builder: (context, orientation) {
        if (orientation == Orientation.landscape) {
          return Row(
            children: [
              Expanded(child: _buildTouchArea()),
              const SizedBox(width: 8),
              _buildClickButtonsVertical(),
            ],
          );
        }
        return Column(
          children: [
            Expanded(child: _buildTouchArea()),
            const SizedBox(height: 8),
            _buildClickButtons(),
          ],
        );
      },
    );
  }

  Widget _buildTouchArea() {
    return Listener(
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: _onPointerUp,
      onPointerCancel: _onPointerCancel,
      child: GestureDetector(
        // Tap → left click
        onTap: _onTap,
        onDoubleTap: _sendDoubleClick,
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [_c.trackpadTop, _c.trackpadBottom],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _c.primary.withValues(
                alpha:
                    Theme.of(context).brightness == Brightness.dark
                        ? 0.08
                        : 0.18,
              ),
            ),
          ),
          child: Center(
            child: Text(
              AppLocalizations.of(context).trackpad,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(color: _c.textMuted, fontSize: 13),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildClickButtons() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          _clickButton('L', 'left', const Key('btn_left_click')),
          const SizedBox(width: 8),
          _clickButton('R', 'right', const Key('btn_right_click')),
        ],
      ),
    );
  }

  Widget _buildClickButtonsVertical() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _clickButtonVertical('L', 'left', const Key('btn_left_click')),
          const SizedBox(height: 8),
          _clickButtonVertical('R', 'right', const Key('btn_right_click')),
        ],
      ),
    );
  }

  Widget _clickButton(String label, String button, Key key) {
    return Expanded(
      child: SizedBox(
        height: 48,
        child: ElevatedButton(
          key: key,
          onPressed: () {
            Haptics.medium();
            _sendClick(button);
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: _c.surface,
            foregroundColor: _c.text,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(color: _c.border),
            ),
            elevation: 0,
          ),
          child: Text(label, maxLines: 1, softWrap: false),
        ),
      ),
    );
  }

  Widget _clickButtonVertical(String label, String button, Key key) {
    return SizedBox(
      width: 48,
      height: 48,
      child: ElevatedButton(
        key: key,
        onPressed: () {
          Haptics.medium();
          _sendClick(button);
        },
        style: ElevatedButton.styleFrom(
          backgroundColor: _c.surface,
          foregroundColor: _c.text,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: _c.border),
          ),
          padding: EdgeInsets.zero,
          elevation: 0,
        ),
        child: Text(label, maxLines: 1, softWrap: false),
      ),
    );
  }
}
