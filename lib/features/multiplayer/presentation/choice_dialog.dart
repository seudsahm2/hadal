import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:material_ui/material_ui.dart';

/// One of a few things to do.
class Choice<T> {
  const Choice(
    this.value,
    this.label, {
    this.icon,
    this.tone = ChunkyTone.steel,
  });
  final T value;
  final String label;
  final IconData? icon;
  final ChunkyTone tone;
}

/// Asks for one of a few things, two beside each other. Fits the smallest
/// phone without scrolling. [corner] is a small button without words on it.
/// Null when the pilot chose nothing.
Future<T?> choose<T>(
  BuildContext context,
  String title,
  List<Choice<T>> choices, {
  String? note,
  Choice<T>? corner,
}) => showDialog<T>(
  context: context,
  builder: (context) {
    Widget button(Choice<T> c) => Expanded(
      child: ChunkyButton(
        label: c.label.toUpperCase(),
        icon: c.icon,
        tone: c.tone,
        height: 42,
        fontSize: 13,
        onTap: () => Navigator.pop(context, c.value),
      ),
    );
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: HSurface(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(title, style: HUi.body(18)),
                    ),
                  ),
                  if (corner != null) ...[
                    Semantics(
                      button: true,
                      label: corner.label,
                      child: HIconButton(
                        icon: corner.icon!,
                        size: 34,
                        onTap: () => Navigator.pop(context, corner.value),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Semantics(
                    button: true,
                    label: 'Close',
                    child: HIconButton(
                      icon: Icons.close_rounded,
                      size: 34,
                      onTap: () => Navigator.pop(context),
                    ),
                  ),
                ],
              ),
              for (var i = 0; i < choices.length; i += 2) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    button(choices[i]),
                    const SizedBox(width: 10),
                    i + 1 < choices.length
                        ? button(choices[i + 1])
                        : const Spacer(),
                  ],
                ),
              ],
              if (note != null) ...[
                const SizedBox(height: 10),
                Text(note, style: HUi.body(11, color: HUi.mist)),
              ],
            ],
          ),
        ),
      ),
    );
  },
);
