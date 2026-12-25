import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:hadal/features/descent/ui/meta_panels.dart'
    show closable, showPanel;
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

/// Everything on the picture. It holds only what the pilot did, never the
/// names of rivals, who did not agree to be shared.
typedef VictoryDetails = ({
  String title,
  String pilot,
  int? place,
  int pilots,
  String laps,
  String time,
  ShipSpec ship,
  List<String> titles,
});

Future<void> showVictoryCard(BuildContext context, VictoryDetails details) =>
    showPanel(context, _ShareCard(details), maxWidth: 512);

class _ShareCard extends StatefulWidget {
  const _ShareCard(this.details);
  final VictoryDetails details;
  @override
  State<_ShareCard> createState() => _ShareCardState();
}

class _ShareCardState extends State<_ShareCard> {
  final _picture = GlobalKey();
  bool _busy = false;
  String? _error;

  Future<void> _share() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final box =
          _picture.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final origin = box.localToGlobal(Offset.zero) & box.size;
      // 1200 pixels wide on every phone.
      final image = await box.toImage(pixelRatio: 1200 / box.size.width);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              bytes!.buffer.asUint8List(),
              mimeType: 'image/png',
              name: 'hadal-race.png',
            ),
          ],
          fileNameOverrides: ['hadal-race.png'],
          sharePositionOrigin: origin,
        ),
      );
    } catch (_) {
      _error = 'Sharing is not available right now.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => closable(
    RibbonPanel(
      title: 'Share your race',
      titleSize: 24,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          RepaintBoundary(key: _picture, child: VictoryCard(widget.details)),
          const SizedBox(height: 10),
          if (_error case final error?)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(error, style: HUi.body(13, color: HUi.coral)),
            ),
          SizedBox(
            width: 220,
            child: ChunkyButton(
              label: _busy ? 'PREPARING…' : 'SHARE',
              icon: Icons.share_rounded,
              height: 46,
              enabled: !_busy,
              onTap: _share,
            ),
          ),
        ],
      ),
    ),
  );
}

/// The picture itself, always drawn at the same size.
class VictoryCard extends StatelessWidget {
  const VictoryCard(this.details, {super.key});
  final VictoryDetails details;

  @override
  Widget build(BuildContext context) {
    final d = details;
    return MediaQuery.withNoTextScaling(
      child: SizedBox(
        width: 480,
        height: 252,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xff0c5674), Color(0xff06263b), Color(0xff020d18)],
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                right: 4,
                top: 34,
                bottom: 26,
                width: 236,
                child: Image.asset(
                  'assets/images/${d.ship.sprite}',
                  fit: BoxFit.contain,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const HLabel('HADAL  /  Online battle', color: HUi.teal),
                    const Spacer(),
                    SizedBox(
                      width: 270,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: HText(
                          d.title,
                          size: 40,
                          color: d.place == 1 ? HUi.gold : HUi.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(d.pilot, style: HUi.display(20)),
                    const SizedBox(height: 10),
                    Text(
                      d.place == null
                          ? d.time
                          : 'Place ${d.place} of ${d.pilots}   ·   ${d.time}',
                      style: HUi.body(15),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        for (final title in d.titles.take(3))
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: HPill(
                              color: HUi.gold,
                              child: Text(title, style: HUi.body(11)),
                            ),
                          ),
                      ],
                    ),
                    const Spacer(),
                    HLabel('Sunlit Vortex Shelf  ·  ${d.laps}', size: 10),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
