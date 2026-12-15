/// Search.
///
/// Typing is debounced and the ranking happens in Rust; the screen only shows
/// three states — resting, loading (skeletons shaped like the results) and a
/// list. The field has a visible label, not just a placeholder.
library;

import 'dart:async';

import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';

import '../app.dart' show kBottomInset;
import '../bridge/models.dart';
import '../bridge/sora_core.dart';
import '../data/sample_catalogue.dart' as catalogue;
import '../design/motion.dart';
import '../design/theme.dart';
import '../design/tokens.dart';
import '../net/provider_client.dart';
import '../state/extensions_state.dart';
import '../state/player_state.dart';
import '../ui/controls.dart';
import 'queue_move_button.dart';
import '../ui/icons.dart';
import '../ui/track_row.dart';
import 'detail_sheet.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, required this.player});

  final PlayerController player;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _field = TextEditingController();
  final _focus = FocusNode();
  final _client = ProviderClient();
  Timer? _debounce;
  Timer? _suggestionDebounce;
  List<Track>? _results;
  bool _loading = false;
  List<String> _recent = const [];

  /// Search suggestions while typing (FEATURES.md, "Search suggestions"):
  /// the InnerTube dropdown, offered as tappable chips.
  List<String> _suggestions = const [];

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  Future<void> _loadRecent() async {
    final r = await SoraCore.instance.recentSearches();
    if (mounted) setState(() => _recent = r);
  }

  /// Saved when a result is played or opened, not on every keystroke.
  void _remember() {
    final q = _field.text.trim();
    if (q.isEmpty) return;
    unawaited(SoraCore.instance.rememberSearch(q).then((_) => _loadRecent()));
  }

  void _useRecent(String q) {
    _field.text = q;
    _onChanged(q);
  }

  Future<void> _forget(String q) async {
    await SoraCore.instance.forgetSearch(q);
    await _loadRecent();
  }

  Widget _recentList(double gutter) => ListView(
        padding: EdgeInsets.fromLTRB(gutter, 0, gutter, kBottomInset),
        children: [
          SettingGroup(
            title: 'Recent searches',
            children: [
              for (final q in _recent)
                SettingRow(
                  label: q,
                  onTap: () => _useRecent(q),
                  trailing: QueueMoveButton(
                    icon: SoraIcons.close,
                    label: 'Remove $q from recent searches',
                    onPressed: () => _forget(q),
                  ),
                ),
            ],
          ),
        ],
      );

  @override
  void dispose() {
    _debounce?.cancel();
    _suggestionDebounce?.cancel();
    _client.close();
    _field.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    if (value.trim().isEmpty) {
      setState(() {
        _results = null;
        _loading = false;
        _suggestions = const [];
      });
      return;
    }
    setState(() => _loading = true);
    // 220ms: long enough not to search mid-word, short enough to feel instant.
    _debounce = Timer(const Duration(milliseconds: 220), () => _run(value));
    // The suggestions follow their own, quicker debounce.
    _suggestionDebounce?.cancel();
    _suggestionDebounce = Timer(const Duration(milliseconds: 140), () async {
      final query = value.trim();
      final suggestions = await _client.suggestions(query);
      // A reply for an older query must not overwrite a newer one.
      if (!mounted || query != _field.text.trim()) return;
      setState(() => _suggestions = suggestions.take(6).toList(growable: false));
    });
  }

  Future<void> _run(String query) async {
    // Remote first: Rust builds the request and parses and ranks the reply.
    // Offline, or without the native core, the local set is ranked instead.
    final remote = await _client.search(query);
    var ranked = (remote != null && remote.isNotEmpty)
        ? remote
        : await SoraCore.instance.rankTracks(
            query,
            [catalogue.featured, ...catalogue.recentlyPlayed],
          );
    // Installed extensions answer too: their tracks join the list after the
    // ranked set, so a plugin's source is searchable the moment it is
    // installed (Extensions > searchTracks, network served by the pump).
    final extensions =
        await ExtensionsController.instance.searchTracks(query);
    if (extensions.isNotEmpty) {
      final seen = ranked.map((t) => t.id).toSet();
      ranked = [...ranked, ...extensions.where((t) => seen.add(t.id))];
    }
    // A slower reply for an older query must not overwrite a newer one.
    if (!mounted || query != _field.text) return;
    setState(() {
      _results = ranked;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(gutter, Space.x4, gutter, Space.x5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Search', style: theme.type.page),
                const SizedBox(height: Space.x5),
                // A real label above the field, as the quality floor requires.
                Text(
                  'Song, artist or album',
                  style: theme.type.sm.copyWith(color: c.text2),
                ),
                const SizedBox(height: Space.x2),
                _SearchField(
                  controller: _field,
                  focusNode: _focus,
                  onChanged: _onChanged,
                ),
                if (_suggestions.isNotEmpty) ...[
                  const SizedBox(height: Space.x3),
                  Wrap(
                    spacing: Space.x2,
                    runSpacing: Space.x2,
                    children: [
                      for (final suggestion in _suggestions)
                        _SuggestionChip(
                          suggestion: suggestion,
                          onTap: () {
                            _field.text = suggestion;
                            _onChanged(suggestion);
                          },
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: SkeletonScope(
              loading: _loading,
              child: _body(context, gutter),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, double gutter) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;

    if (_loading) {
      return ListView.separated(
        padding: EdgeInsets.fromLTRB(gutter, 0, gutter, kBottomInset),
        itemCount: 6,
        separatorBuilder: (_, __) => const SizedBox(height: Space.x4),
        itemBuilder: (context, i) => const _ResultSkeleton(),
      );
    }

    final results = _results;
    if (results == null && _recent.isNotEmpty) {
      return _recentList(gutter);
    }
    if (results == null) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: gutter),
        child: Text(
          'Results come from the providers you have enabled.',
          style: theme.type.md.copyWith(color: c.text3),
        ),
      );
    }

    if (results.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: gutter),
        child: Text(
          'Nothing matched \u201c${_field.text.trim()}\u201d.',
          style: theme.type.md.copyWith(color: c.text2),
        ),
      );
    }

    return ListView.separated(
      padding: EdgeInsets.fromLTRB(gutter, 0, gutter, kBottomInset),
      itemCount: results.length,
      separatorBuilder: (_, __) => const SizedBox(height: Space.x4),
      itemBuilder: (context, i) => TrackRow(
        track: results[i],
        index: i,
        onPlay: () {
          _remember();
          widget.player.load(results, startIndex: i);
        },
        onOpen: () {
          _remember();
          showTrackDetail(context, results[i], widget.player);
        },
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;

    return AnimatedBuilder(
      animation: focusNode,
      builder: (context, _) {
        final focused = focusNode.hasFocus;
        return Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: Space.x4),
          decoration: BoxDecoration(
            color: c.surfaceRaised,
            borderRadius: Radii.smAll,
            border: Border.all(
              // >=3:1 at rest, 2px focus ring when active.
              color: focused ? c.focus : c.borderStrong,
              width: focused ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              SoraIcon(SoraIcons.search, size: 18, color: c.text3),
              const SizedBox(width: Space.x3),
              Expanded(
                child: EditableText(
                  controller: controller,
                  focusNode: focusNode,
                  onChanged: onChanged,
                  style: theme.type.md,
                  cursorColor: c.accent,
                  backgroundCursorColor: c.border,
                  selectionColor: c.accentWash,
                  textInputAction: TextInputAction.search,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// A placeholder shaped like a result row, not a generic grey bar.
class _ResultSkeleton extends StatelessWidget {
  const _ResultSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        Skeleton(width: 56, height: 56, borderRadius: Radii.smAll),
        SizedBox(width: Space.x4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Skeleton(width: 180, height: 14),
              SizedBox(height: Space.x2),
              Skeleton(width: 120, height: 12),
            ],
          ),
        ),
      ],
    );
  }
}


/// One tappable search suggestion, as a chip.
class _SuggestionChip extends StatelessWidget {
  const _SuggestionChip({required this.suggestion, required this.onTap});

  final String suggestion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    return Semantics(
      label: 'Search for $suggestion',
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.x3,
            vertical: Space.x2,
          ),
          decoration: BoxDecoration(
            color: c.surfaceRaised,
            borderRadius: Radii.smAll,
            border: Border.all(color: c.border),
          ),
          child: Text(suggestion, style: theme.type.sm),
        ),
      ),
    );
  }
}
