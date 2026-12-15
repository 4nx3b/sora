/// The setup wizard (FEATURES.md, "Setup / onboarding wizard") and the
/// launch lock (FEATURES.md, "Profiles + passcode").
///
/// The wizard is a short pushed walkthrough — style, sources, done — that
/// runs once at first launch (and again from Settings > Tools). The lock is
/// the passcode gate the profiles setting arms.
library;

import 'package:flutter/widgets.dart';

import '../design/theme.dart';
import '../design/tokens.dart';
import '../state/profiles.dart';
import '../state/settings_state.dart';
import '../ui/controls.dart';

/// The wizard's three steps.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.settings});

  final SettingsController settings;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int _step = 0;

  void _next() {
    if (_step < 2) {
      setState(() => _step++);
      return;
    }
    widget.settings.setOnboarded();
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);
    final steps = [
      _step1(context),
      _step2(context),
      _step3(context),
    ];
    return Container(
      color: c.surface,
      child: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: EdgeInsets.fromLTRB(gutter, Space.x7, gutter, 0),
                child: steps[_step],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(gutter, Space.x5, gutter, Space.x6),
              child: Row(
                children: [
                  if (_step > 0)
                    Expanded(
                      child: _WizardButton(
                        label: 'Back',
                        onPressed: () => setState(() => _step--),
                      ),
                    ),
                  if (_step > 0) const SizedBox(width: Space.x4),
                  Expanded(child: _WizardButton(label: _step < 2 ? 'Next' : 'Done', onPressed: _next)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _step1(BuildContext context) {
    final theme = SoraTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Welcome to Sora', style: theme.type.hero),
        const SizedBox(height: Space.x4),
        Text(
          'A music player: Flutter for the interface, Rust for the work. '
          'Search YouTube Music, play from your own files, and tune '
          'everything you see.',
          style: theme.type.md.copyWith(color: theme.colors.text2),
        ),
      ],
    );
  }

  Widget _step2(BuildContext context) {
    final theme = SoraTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Pick a style', style: theme.type.title),
        const SizedBox(height: Space.x4),
        Text(
          'Paper is the drafting-paper edition. iOS is Liquid Glass '
          'everywhere. Either one has a dark face.',
          style: theme.type.md.copyWith(color: theme.colors.text2),
        ),
        const SizedBox(height: Space.x6),
        SegmentedChoice<ThemeMode>(
          value: widget.settings.style,
          semanticLabel: 'Style',
          options: const [
            (ThemeMode.paper, 'Paper'),
            (ThemeMode.ios, 'iOS'),
          ],
          onChanged: widget.settings.setStyle,
        ),
      ],
    );
  }

  Widget _step3(BuildContext context) {
    final theme = SoraTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Where the music comes from', style: theme.type.title),
        const SizedBox(height: Space.x4),
        Text(
          'YouTube Music is on from the first run. JioSaavn, SoundCloud and '
          'your Navidrome join from Settings > Sources whenever you want '
          'them, and your own files arrive under Library > Songs.',
          style: theme.type.md.copyWith(color: theme.colors.text2),
        ),
      ],
    );
  }
}

/// A wizard button: the row-level control, quiet until pressed.
class _WizardButton extends StatelessWidget {
  const _WizardButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    return Semantics(
      label: label,
      button: true,
      child: GestureDetector(
        onTap: onPressed,
        child: Container(
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: c.surfaceRaised,
            borderRadius: Radii.smAll,
            border: Border.all(color: c.borderStrong),
          ),
          child: Text(label, style: theme.type.md),
        ),
      ),
    );
  }
}

/// The launch lock: the current profile's passcode, entered on a plain pad.
/// Shown over the app until it matches; profiles without a passcode skip it.
class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.profile, required this.onUnlocked});

  final Profile profile;
  final VoidCallback onUnlocked;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  String _entry = '';
  String? _error;

  void _press(int digit) {
    setState(() {
      if (_entry.length < 6) _entry += '$digit';
      _error = null;
      if (_entry.length >= (widget.profile.passcode?.length ?? 4)) {
        if (_entry == widget.profile.passcode) {
          widget.onUnlocked();
        } else {
          _error = 'Not the code. Try again.';
          _entry = '';
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    return Container(
      color: c.surface,
      child: SafeArea(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('Sora is locked', style: theme.type.title),
            const SizedBox(height: Space.x2),
            Text(
              _error ??
                  'Enter the profile passcode.',
              style: theme.type.sm.copyWith(color: c.text2),
            ),
            const SizedBox(height: Space.x7),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _entry.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.x1),
                    child: Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: c.text,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: Space.x7),
            for (var row = 0; row < 4; row++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.x2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var col = 0; col < 3; col++)
                      () {
                        final digit = row * 3 + col + 1;
                        final label =
                            row == 3 && col == 0 ? '' : '$digit';
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: Space.x3),
                          child: label.isEmpty
                              ? const SizedBox(width: 64, height: 44)
                              : _KeypadButton(label: label, onPressed: () => _press(digit)),
                        );
                      }(),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One keypad key.
class _KeypadButton extends StatelessWidget {
  const _KeypadButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    return Semantics(
      label: label,
      button: true,
      child: GestureDetector(
        onTap: onPressed,
        child: Container(
          width: 64,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: c.surfaceRaised,
            borderRadius: Radii.smAll,
            border: Border.all(color: c.border),
          ),
          child: Text(label, style: theme.type.md),
        ),
      ),
    );
  }
}
