import 'package:flutter/widgets.dart';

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
