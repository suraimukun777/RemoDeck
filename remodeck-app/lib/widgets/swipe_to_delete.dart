import 'package:flutter/material.dart';

/// iOS-style row: swipe left to reveal a red delete button behind it.
/// Tapping the row while it is open closes it instead of activating it.
class SwipeToDelete extends StatefulWidget {
  const SwipeToDelete({
    super.key,
    required this.child,
    required this.label,
    required this.onDelete,
    this.buttonKey,
  });

  final Widget child;
  final String label;
  final VoidCallback onDelete;
  final Key? buttonKey;

  static const buttonWidth = 88.0;

  @override
  State<SwipeToDelete> createState() => _SwipeToDeleteState();
}

class _SwipeToDeleteState extends State<SwipeToDelete>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _drag(DragUpdateDetails d) {
    _ctl.value -= d.primaryDelta! / SwipeToDelete.buttonWidth;
  }

  void _end(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    final open = v < -300 || (v <= 300 && _ctl.value > 0.5);
    open ? _ctl.forward() : _ctl.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final error = Theme.of(context).colorScheme.error;
    return GestureDetector(
      onHorizontalDragUpdate: _drag,
      onHorizontalDragEnd: _end,
      child: ClipRect(
        child: Stack(
          children: [
            Positioned.fill(
              child: Align(
                alignment: Alignment.centerRight,
                child: AnimatedBuilder(
                  animation: _ctl,
                  builder:
                      (_, __) =>
                          _ctl.value == 0
                              ? const SizedBox.shrink()
                              : SizedBox(
                                width: SwipeToDelete.buttonWidth * _ctl.value,
                                height: double.infinity,
                                child: Material(
                                  color: error,
                                  child: InkWell(
                                    key: widget.buttonKey,
                                    onTap: () {
                                      _ctl.value = 0;
                                      widget.onDelete();
                                    },
                                    child: Center(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          ),
                                          child: Text(
                                            widget.label,
                                            maxLines: 1,
                                            softWrap: false,
                                            style: TextStyle(
                                              color:
                                                  Theme.of(
                                                    context,
                                                  ).colorScheme.onError,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                ),
              ),
            ),
            AnimatedBuilder(
              animation: _ctl,
              builder:
                  (_, child) => Transform.translate(
                    offset: Offset(-SwipeToDelete.buttonWidth * _ctl.value, 0),
                    child: child,
                  ),
              child: Material(
                color: Theme.of(context).scaffoldBackgroundColor,
                child: _OpenTapCloser(controller: _ctl, child: widget.child),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// While open, a tap on the row closes it and does not reach the row.
class _OpenTapCloser extends StatelessWidget {
  const _OpenTapCloser({required this.controller, required this.child});
  final AnimationController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder:
        (_, c) =>
            controller.value > 0
                ? GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: controller.reverse,
                  child: AbsorbPointer(child: c),
                )
                : c!,
    child: child,
  );
}
