import 'package:material_ui/material_ui.dart';

import '../theme/schedule_theme.dart';

class ReminderFeedback extends StatelessWidget {
  const ReminderFeedback._(this.enabled, this.dismiss);

  final bool enabled;
  final VoidCallback dismiss;
  static OverlayEntry? _active;

  static void show(BuildContext context, {required bool enabled}) {
    _dismiss();
    final entry = OverlayEntry(
      builder: (_) => ReminderFeedback._(enabled, _dismiss),
    );
    _active = entry;
    Overlay.of(context).insert(entry);
  }

  static void _dismiss() {
    final entry = _active;
    _active = null;
    entry?.remove();
    entry?.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ink = enabled ? timetableLabInk : scheduleMuted;
    return IgnorePointer(
      child: SafeArea(
        minimum: const EdgeInsets.symmetric(horizontal: 12),
        child: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(seconds: 2),
              onEnd: dismiss,
              builder: (context, progress, child) {
                final enter = const Interval(
                  0,
                  .125,
                  curve: Curves.easeOut,
                ).transform(progress);
                final exit = const Interval(.875, 1).transform(progress);
                return Opacity(
                  opacity: enter * (1 - exit),
                  child: Transform.translate(
                    offset: Offset(0, -30 * (1 - enter)),
                    child: child,
                  ),
                );
              },
              child: Semantics(
                liveRegion: true,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  decoration: ShapeDecoration(
                    color: enabled ? scheduleLavender : const Color(0xFFF1EDF1),
                    shape: StadiumBorder(
                      side: BorderSide(
                        color: enabled
                            ? const Color(0xFFD4C0EA)
                            : const Color(0xFFDDD6DF),
                      ),
                    ),
                    shadows: const [
                      BoxShadow(
                        color: Color(0x26261D31),
                        blurRadius: 18,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        enabled
                            ? Icons.check_circle_outline
                            : Icons.notifications_off_outlined,
                        color: ink,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          enabled ? '提醒功能已开启' : '提醒功能已关闭',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: ink,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
