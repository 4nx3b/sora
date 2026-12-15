/// The link from a detail sheet through to an artist's page.
///
/// Kept out of `detail_sheet.dart` so the sheet does not depend on the artist
/// screen's route helper, which in turn builds sheets.
library;

import 'package:flutter/widgets.dart';

import '../design/motion.dart';

import '../design/theme.dart';
import '../design/tokens.dart';
import '../state/player_state.dart';
import '../ui/icons.dart';
import 'artist_screen.dart';

class ArtistLink extends StatelessWidget {
  const ArtistLink({super.key, required this.name, required this.player});

  final String name;
  final PlayerController player;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;

    return Semantics(
      button: true,
      label: 'Open $name',
      excludeSemantics: true,
      child: FocusableActionDetector(
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              Navigator.of(context).maybePop();
              showArtist(context, name, player);
              return null;
            },
          ),
        },
        child: Builder(
          builder: (context) {
            final focused = Focus.of(context).hasFocus;
            return Pressable(
              onTap: () {
                Navigator.of(context).maybePop();
                showArtist(context, name, player);
              },
              behavior: HitTestBehavior.opaque,
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(
                  borderRadius: Radii.smAll,
                  border:
                      focused ? Border.all(color: c.focus, width: 2) : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'All by $name',
                      style: theme.type.sm.copyWith(
                        color: c.accentText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: Space.x1),
                    SoraIcon(
                      SoraIcons.chevronRight,
                      size: 14,
                      color: c.accentText,
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
