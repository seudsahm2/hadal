import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/core/ui/tap_gate.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:hadal/features/descent/ui/privacy_panel.dart';
import 'package:hadal/features/descent/ui/save_panels.dart';
import 'package:hadal/features/multiplayer/data/pilot_account.dart';
import 'package:material_ui/material_ui.dart';

/// The pilot's account: Google sign-in, sign out and deletion. Questions are
/// asked inside the panel, never on top of it.
class AccountPanel extends ConsumerStatefulWidget {
  const AccountPanel({super.key});

  @override
  ConsumerState<AccountPanel> createState() => _AccountPanelState();
}

class _AccountPanelState extends ConsumerState<AccountPanel> {
  bool _deleting = false, _reading = false;

  @override
  Widget build(BuildContext context) {
    if (_reading) {
      return PrivacyPanel(onBack: () => setState(() => _reading = false));
    }
    final account = ref.watch(pilotAccountProvider);
    final won = ref.watch(descentProgressProvider.select((p) => p.onlineLumen));
    final actions = ref.read(pilotAccountProvider.notifier);
    final pilot = account.pilot;

    final (title, text) = _deleting
        ? (
            'DELETE THIS ACCOUNT?',
            'Your online save, pilot name and online winnings are deleted '
                'for good. Progress on this phone stays.',
          )
        : account.taken
        ? (
            'THIS GOOGLE ACCOUNT HAS A PILOT',
            'Switch to it? The guest on this phone is deleted'
                '${won > 0 ? ', with its $won Lumens won online' : ''}. '
                'Your other progress stays on this phone.',
          )
        : switch (pilot) {
            null => (
              'PLAYING OFFLINE',
              'Sign in to keep your progress when you change phones. '
                  'You can always play without it.',
            ),
            (guest: true, email: _, id: _) => (
              'GUEST PILOT',
              'If you lose this phone or remove the game, a guest cannot be '
                  'recovered. Google keeps your pilot safe.',
            ),
            final p => (
              'SIGNED IN WITH GOOGLE',
              '${p.email ?? 'Your pilot is safe'}\n'
                  'Sign in on another phone to continue there.',
            ),
          };

    Widget pair(String no, VoidCallback onNo, String yes, VoidCallback onYes) =>
        Row(
          children: [
            Expanded(
              child: ChunkyButton(
                label: no,
                tone: ChunkyTone.steel,
                height: 52,
                fontSize: 16,
                enabled: !account.busy,
                onTap: onNo,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ChunkyButton(
                label: yes,
                tone: ChunkyTone.coral,
                height: 52,
                fontSize: 16,
                enabled: !account.busy,
                onTap: onYes,
              ),
            ),
          ],
        );

    Widget link(String text, VoidCallback onTap) => TextButton(
      onPressed: onTap,
      child: Text(text, style: HUi.body(13, color: HUi.mist)),
    );

    return Stack(
      children: [
        RibbonPanel(
          title: 'ACCOUNT',
          titleSize: 24,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: HUi.display(19)),
              const SizedBox(height: 6),
              Text(text, style: HUi.body(14, color: HUi.mist)),
              const SizedBox(height: 14),
              if (!_deleting && !account.taken) ...[
                const SaveLine(),
                const SizedBox(height: 16),
              ],
              if (_deleting)
                pair(
                  'KEEP ACCOUNT',
                  () => setState(() => _deleting = false),
                  'DELETE',
                  () async {
                    await actions.deleteAccount();
                    if (mounted) setState(() => _deleting = false);
                  },
                )
              else if (account.taken)
                pair(
                  'STAY AS GUEST',
                  actions.cancelSwitch,
                  'SWITCH PILOT',
                  actions.switchPilot,
                )
              else if (pilot == null || pilot.guest)
                _GoogleButton(
                  enabled: !account.busy,
                  onTap: actions.connectGoogle,
                )
              else
                ChunkyButton(
                  label: 'SIGN OUT',
                  tone: ChunkyTone.steel,
                  height: 52,
                  fontSize: 16,
                  enabled: !account.busy,
                  onTap: actions.signOut,
                ),
              SizedBox(
                height: 44,
                child: account.busy
                    ? Center(
                        child: Text(
                          'One moment…',
                          style: HUi.body(13, color: HUi.mist),
                        ),
                      )
                    : account.message.isNotEmpty
                    ? Center(
                        child: Text(
                          account.message,
                          textAlign: TextAlign.center,
                          style: HUi.body(13, color: HUi.gold),
                        ),
                      )
                    : !_deleting && !account.taken
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          link(
                            'Privacy and rules',
                            () => setState(() => _reading = true),
                          ),
                          if (pilot != null)
                            link(
                              'Delete account',
                              () => setState(() => _deleting = true),
                            ),
                        ],
                      )
                    : null,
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

/// Google's own button style: dark theme, standard colours and wording.
class _GoogleButton extends StatelessWidget {
  const _GoogleButton({required this.enabled, required this.onTap});
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: enabled ? 1 : 0.5,
    child: Material(
      color: const Color(0xFF131314),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(4),
        side: const BorderSide(color: Color(0xFF8E918F)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled
            ? () {
                if (TapGate.accept()) onTap();
              }
            : null,
        child: SizedBox(
          height: 52,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Image.asset('assets/images/google_g.png', width: 22, height: 22),
              const SizedBox(width: 12),
              const Text(
                'Continue with Google',
                style: TextStyle(
                  fontFamily: 'Roboto',
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFFE3E3E3),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
