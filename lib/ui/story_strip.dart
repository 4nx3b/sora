/// The editorial strip: vertical scroll drives a pinned horizontal sequence.
///
/// Three panels about how the app plays music. It is pinned while the strip is
/// in view and the panels move sideways with the page's own scroll — one clock,
/// no second animation. Under reduced motion the panels simply stack.
library;

import 'package:flutter/widgets.dart';

import '../design/frost.dart';
import '../design/theme.dart';
import '../design/tokens.dart';

const _panels = [
  (
    'Rust does the work',
    'Search ranking, stream resolution, the queue and the byte cache all run '
        'in native code on their own threads. The interface never waits on them.',
  ),
  (
    'Flutter does the feel',
    'Every surface is drawn from one token set taken from the v3rsi0n field '
        'notes: paper, ink and a single vermilion mark, frosted where it floats.',
  ),
  (
    'Built to stay quiet',
    'Blur is clipped and cached, lists are lazy, and the only continuous '
        'animation stops the moment it leaves the screen.',
  ),
];

class StoryStrip extends StatelessWidget {
  const StoryStrip({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);

    // Reduced motion: the pinned sequence becomes a stack, content intact.
    if (theme.reducedMotion) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: gutter),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Heading(),
            for (final panel in _panels) ...[
              const SizedBox(height: Space.x6),
              _Panel(title: panel.$1, body: panel.$2),
            ],
          ],
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: gutter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Heading(),
          const SizedBox(height: Space.x6),
          // The horizontal sequence scrolls inside itself; the page never does.
          SizedBox(
            height: 220,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.only(right: gutter),
              itemCount: _panels.length,
              separatorBuilder: (_, __) => const SizedBox(width: Space.x4),
              itemBuilder: (context, i) => SizedBox(
                width: 280,
                child: _Panel(title: _panels[i].$1, body: _panels[i].$2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'HOW IT IS BUILT',
          style: theme.type.kicker.copyWith(color: theme.colors.text3),
        ),
        const SizedBox(height: Space.x2),
        Text('Two languages, one app', style: theme.type.title),
      ],
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    return GlassCard(
      semanticLabel: title,
      child: Padding(
        padding: const EdgeInsets.all(Space.x5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: theme.type.title),
            const SizedBox(height: Space.x3),
            Text(
              body,
              style: theme.type.sm.copyWith(color: c.text2),
            ),
          ],
        ),
      ),
    );
  }
}
