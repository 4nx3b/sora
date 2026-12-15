/// Settings > Sources > Extensions: Mornye plugins — install by URL, browse
/// a repository's registry.json, list and remove what is installed.
library;

import 'package:flutter/widgets.dart';

import '../app.dart' show kBottomInset;
import '../design/theme.dart';
import '../design/tokens.dart';
import '../net/extension_repo.dart';
import '../state/extensions_state.dart';
import '../ui/controls.dart';
import '../ui/icons.dart';
import '../ui/icons_extra.dart';
import 'queue_move_button.dart';

class ExtensionsScreen extends StatefulWidget {
  const ExtensionsScreen({super.key, this.controller});

  final ExtensionsController? controller;

  @override
  State<ExtensionsScreen> createState() => _ExtensionsScreenState();
}

class _ExtensionsScreenState extends State<ExtensionsScreen> {
  late final ExtensionsController _ext =
      widget.controller ?? ExtensionsController.instance;
  final _manifest = TextEditingController();
  final _script = TextEditingController();
  final _repo = TextEditingController();
  final _manifestFocus = FocusNode();
  final _scriptFocus = FocusNode();
  final _repoFocus = FocusNode();

  /// The registry of the last browse, held until the screen closes.
  ExtensionRegistry? _registry;

  @override
  void initState() {
    super.initState();
    _ext.restore();
  }

  @override
  void dispose() {
    _manifest.dispose();
    _script.dispose();
    _repo.dispose();
    _manifestFocus.dispose();
    _scriptFocus.dispose();
    _repoFocus.dispose();
    super.dispose();
  }

  Future<void> _install() async {
    final ok = await _ext.install(_manifest.text, _script.text);
    if (ok && mounted) {
      _manifest.clear();
      _script.clear();
    }
  }

  Future<void> _browse() async {
    final registry = await _ext.addRepository(_repo.text);
    if (!mounted) return;
    setState(() => _registry = registry);
  }

  Future<void> _installEntry(RegistryEntry entry) async {
    await _ext.installEntry(entry);
  }

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);

    return Container(
      color: c.surface,
      child: Column(
        children: [
          SizedBox(height: MediaQuery.paddingOf(context).top),
          const PageHeader(title: 'Extensions'),
          Expanded(
            child: AnimatedBuilder(
              animation: _ext,
              builder: (context, _) => ListView(
                padding: EdgeInsets.fromLTRB(gutter, 0, gutter, kBottomInset),
                children: [
                  Text(
                    'Extensions are Mornye plugins: a manifest and one script. '
                    'They run in a sandboxed JavaScript runtime inside the core. '
                    'Browse a repository to install the same packages Mornye '
                    'offers.',
                    style: theme.type.md.copyWith(color: c.text2),
                  ),
                  if (!_ext.available) ...[
                    const SizedBox(height: Space.x4),
                    Text(
                      'The native core did not load on this device, so '
                      'extensions cannot run.',
                      style: theme.type.sm.copyWith(color: c.accentText),
                    ),
                  ],
                  const SizedBox(height: Space.x6),
                  SettingGroup(
                    title: 'Installed',
                    children: [
                      if (_ext.items.isEmpty)
                        const SettingRow(label: 'No extensions installed yet'),
                      for (final e in _ext.items)
                        SettingRow(
                          label: e.name,
                          description: [
                            if (e.version.isNotEmpty) 'v${e.version}',
                            if (e.description.isNotEmpty) e.description,
                          ].join(' \u00b7 '),
                          trailing: QueueMoveButton(
                            icon: SoraIcons.close,
                            label: 'Remove ${e.name}',
                            onPressed: () => _ext.remove(e),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: Space.x6),
                  SettingGroup(
                    title: 'Repositories',
                    note: "A registry.json URL, as Mornye's Repo tab uses.",
                    children: [
                      _UrlField(
                        label: 'Repository URL (registry.json)',
                        controller: _repo,
                        focusNode: _repoFocus,
                      ),
                      SettingRow(
                        label: _ext.busy
                            ? 'Fetching\u2026'
                            : 'Browse repository',
                        description:
                            'Lists the extensions the registry offers.',
                        onTap: _ext.busy || _repo.text.trim().isEmpty
                            ? null
                            : _browse,
                      ),
                    ],
                  ),
                  if (_registry != null) ...[
                    const SizedBox(height: Space.x6),
                    SettingGroup(
                      title:
                          _registry!.name.isEmpty ? 'Registry' : _registry!.name,
                      children: [
                        if (_registry!.entries.isEmpty)
                          const SettingRow(
                            label:
                                'No installable extensions in this registry',
                          ),
                        for (final entry in _registry!.entries)
                          SettingRow(
                            label: entry.label,
                            description: [
                              if (entry.version.isNotEmpty)
                                'v${entry.version}',
                              if (entry.description != null &&
                                  entry.description!.isNotEmpty)
                                entry.description,
                              if (entry.category != null &&
                                  entry.category!.isNotEmpty)
                                entry.category,
                            ].join(' \u00b7 '),
                            trailing: QueueMoveButton(
                              icon: SoraIconsExtra.download,
                              label: 'Install ${entry.label}',
                              onPressed: _ext.busy || !_ext.available
                                  ? null
                                  : () => _installEntry(entry),
                            ),
                          ),
                      ],
                    ),
                  ],
                  if (_ext.repos.isNotEmpty) ...[
                    const SizedBox(height: Space.x6),
                    SettingGroup(
                      title: 'Saved repositories',
                      children: [
                        for (final url in _ext.repos)
                          SettingRow(
                            label: url,
                            description:
                                'Kept and re-browsable after a restart.',
                            trailing: QueueMoveButton(
                              icon: SoraIcons.close,
                              label: 'Remove $url',
                              onPressed: () {
                                _ext.removeRepository(url);
                                if (mounted) setState(() {});
                              },
                            ),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: Space.x6),
                  SettingGroup(
                    title: 'Install directly',
                    children: [
                      _UrlField(
                        label: 'Manifest URL (manifest.json)',
                        controller: _manifest,
                        focusNode: _manifestFocus,
                      ),
                      _UrlField(
                        label: 'Script URL (.js)',
                        controller: _script,
                        focusNode: _scriptFocus,
                      ),
                      SettingRow(
                        label: _ext.busy ? 'Installing\u2026' : 'Install extension',
                        description: 'Downloads both files and checks the manifest.',
                        onTap: _ext.busy || !_ext.available ? null : _install,
                      ),
                    ],
                  ),
                  if (_ext.error != null) ...[
                    const SizedBox(height: Space.x4),
                    Text(
                      _ext.error!,
                      style: theme.type.sm.copyWith(color: c.accentText),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UrlField extends StatelessWidget {
  const _UrlField({
    required this.label,
    required this.controller,
    required this.focusNode,
  });

  final String label;
  final TextEditingController controller;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.x2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.type.sm.copyWith(color: c.text2)),
          const SizedBox(height: Space.x2),
          AnimatedBuilder(
            animation: focusNode,
            builder: (context, child) => AnimatedContainer(
              duration: theme.motion(Motion.d2),
              curve: Motion.ease,
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(
                horizontal: Space.x3,
                vertical: Space.x3,
              ),
              decoration: BoxDecoration(
                color: c.surfaceSunk,
                borderRadius: Radii.mdAll,
                border: Border.all(
                  color: focusNode.hasFocus ? c.focus : c.borderStrong,
                  width: focusNode.hasFocus ? 2 : 1,
                ),
              ),
              child: child,
            ),
            child: Semantics(
              textField: true,
              label: label,
              child: EditableText(
                controller: controller,
                focusNode: focusNode,
                style: theme.type.md.copyWith(color: c.text),
                cursorColor: c.accent,
                backgroundCursorColor: c.text3,
                keyboardType: TextInputType.url,
                autocorrect: false,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
