import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/features/descent/career/career_data.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/progress/save_sync.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:hadal/features/descent/ui/meta_panels.dart';
import 'package:material_ui/material_ui.dart';

/// Where this pilot's progress is kept, in one quiet line.
class SaveLine extends ConsumerWidget {
  const SaveLine({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(saveSyncProvider).status;
    final (icon, text) = switch (status) {
      SaveStatus.local => (
        Icons.smartphone_rounded,
        'Progress is kept on this phone',
      ),
      SaveStatus.saving => (Icons.cloud_upload_outlined, 'Saving online…'),
      SaveStatus.saved => (Icons.cloud_done_outlined, 'Progress saved online'),
      SaveStatus.waiting => (
        Icons.cloud_off_outlined,
        'Safe on this phone. It saves online when the connection returns.',
      ),
      SaveStatus.choose => (
        Icons.call_split_rounded,
        'Two different saves found',
      ),
      SaveStatus.update => (
        Icons.system_update_alt_rounded,
        'Update HADAL to use your online save',
      ),
      SaveStatus.developer => (
        Icons.developer_mode_rounded,
        'Developer save. It stays on this phone.',
      ),
    };
    final color = status == SaveStatus.choose ? HUi.gold : HUi.mist;
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: HUi.body(13, color: color))),
        if (status == SaveStatus.choose)
          SizedBox(
            width: 150,
            child: ChunkyButton(
              label: 'CHOOSE',
              height: 40,
              fontSize: 14,
              onTap: () => showPanel(context, const SaveChoicePanel()),
            ),
          ),
      ],
    );
  }
}

/// This phone and the account hold different progress. The pilot picks one,
/// then confirms. Closing it decides nothing.
class SaveChoicePanel extends ConsumerStatefulWidget {
  const SaveChoicePanel({super.key});

  @override
  ConsumerState<SaveChoicePanel> createState() => _SaveChoicePanelState();
}

class _SaveChoicePanelState extends ConsumerState<SaveChoicePanel> {
  bool? _phone;

  @override
  Widget build(BuildContext context) {
    final save = ref.watch(saveSyncProvider);
    final phone = ref.watch(descentProgressProvider);
    // Settled elsewhere while this was open.
    ref.listen(saveSyncProvider, (_, next) {
      if (next.status != SaveStatus.choose &&
          (ModalRoute.of(context)?.isCurrent ?? false)) {
        Navigator.of(context).pop();
      }
    });
    final cloud = save.cloud;
    if (cloud == null) return const SizedBox.shrink();
    final online = DescentProgress.fromMap(
      cloud.data,
    ).copyWith(onlineLumen: phone.onlineLumen);

    Widget card(String title, IconData icon, DescentProgress p, bool isPhone) {
      final selected = _phone == isPhone;
      Widget row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Expanded(child: Text(k, style: HUi.body(13, color: HUi.mist))),
            Text(v, style: HUi.display(15)),
          ],
        ),
      );
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          child: HSurface(
            accent: selected ? HUi.gold : HUi.rim,
            selected: selected,
            dim: !selected,
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
            onTap: () => setState(() => _phone = isPhone),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 20, color: selected ? HUi.gold : HUi.rim),
                    const SizedBox(width: 10),
                    Text(title, style: HUi.display(17)),
                  ],
                ),
                const SizedBox(height: 10),
                row('Career stars', '${p.totalStars}/${Career.maxStars}'),
                row('Ships', '${p.ownedShips.length}'),
                row('Races', '${p.races}'),
                row('Lumens', '${p.lumen < 0 ? 0 : p.lumen}'),
                row('Pearls', '${p.pearls}'),
              ],
            ),
          ),
        ),
      );
    }

    return Stack(
      children: [
        RibbonPanel(
          title: 'CHOOSE YOUR SAVE',
          titleSize: 24,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'This phone and your account hold different progress. '
                'The one you pick is used from now on.',
                style: HUi.body(14, color: HUi.mist),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  card('THIS PHONE', Icons.smartphone_rounded, phone, true),
                  const SizedBox(width: 12),
                  card('YOUR ACCOUNT', Icons.cloud_outlined, online, false),
                ],
              ),
              const SizedBox(height: 14),
              ChunkyButton(
                label: switch (_phone) {
                  null => 'PICK A SAVE',
                  true => 'CONTINUE WITH THIS PHONE',
                  false => 'CONTINUE WITH YOUR ACCOUNT',
                },
                height: 54,
                fontSize: 17,
                enabled: _phone != null,
                onTap: () {
                  final sync = ref.read(saveSyncProvider.notifier);
                  _phone! ? sync.usePhone() : sync.useCloud();
                },
              ),
            ],
          ),
        ),
        Positioned(
          right: 12,
          top: 10,
          child: HIconButton(
            icon: Icons.close_rounded,
            size: 36,
            onTap: () => Navigator.of(context).pop(),
          ),
        ),
      ],
    );
  }
}
