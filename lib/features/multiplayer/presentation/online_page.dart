import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:material_ui/material_ui.dart';

/// One screen without scrolling on every phone: a page 780 wide, scaled to fit.
class OnlinePage extends StatelessWidget {
  const OnlinePage({super.key, this.minHeight = 350, required this.children});
  final double minHeight;
  final List<Widget> children;

  static const width = 780.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => FittedBox(
      child: SizedBox(
        width: width,
        height: (width * box.maxHeight / box.maxWidth).clamp(
          minHeight,
          minHeight + 120,
        ),
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.15,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(26, 14, 26, 14),
            child: Column(children: children),
          ),
        ),
      ),
    ),
  );
}

/// While the page asks the database.
class OnlineWait extends StatelessWidget {
  const OnlineWait({super.key});

  @override
  Widget build(BuildContext context) => const Center(
    child: SizedBox.square(
      dimension: 26,
      child: CircularProgressIndicator(strokeWidth: 2.5, color: HUi.teal),
    ),
  );
}

/// In place of what is not there, with another try where that may help.
class OnlineNote extends StatelessWidget {
  const OnlineNote(this.text, {super.key, this.onRetry});
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(text, textAlign: TextAlign.center, style: HUi.body(15)),
        if (onRetry case final retry?) ...[
          const SizedBox(height: 14),
          SizedBox(
            width: 220,
            child: ChunkyButton(
              label: 'TRY AGAIN',
              tone: ChunkyTone.teal,
              height: 50,
              fontSize: 16,
              onTap: retry,
            ),
          ),
        ],
      ],
    ),
  );
}
