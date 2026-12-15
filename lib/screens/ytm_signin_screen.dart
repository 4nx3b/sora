/// The Google sign-in page: the real accounts.google.com in a WebView.
///
/// The user's password goes to Google and nowhere else — the app only keeps
/// the cookies the browser ends up with once it lands signed-in on
/// music.youtube.com, through the WebView's cookie manager. `SAPISID` is the
/// cookie InnerTube authorisation is built from, so when it arrives the
/// flow is done and the screen pops.
library;

import 'package:flutter/widgets.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../design/theme.dart';
import '../design/tokens.dart';
import '../net/ytm_auth.dart';
import '../ui/controls.dart';

Future<Map<String, String>?> showYtmSignIn(BuildContext context) {
  return Navigator.of(context).push<Map<String, String>>(
    PageRouteBuilder<Map<String, String>>(
      pageBuilder: (context, _, __) => const YtmSignInScreen(),
      transitionsBuilder: (context, animation, _, child) {
        if (SoraTheme.of(context).reducedMotion) {
          return FadeTransition(opacity: animation, child: child);
        }
        return FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Motion.ease),
          child: child,
        );
      },
      transitionDuration:
          SoraTheme.of(context).motion(Motion.d3),
    ),
  );
}

class YtmSignInScreen extends StatefulWidget {
  const YtmSignInScreen({super.key});

  @override
  State<YtmSignInScreen> createState() => _YtmSignInScreenState();
}

class _YtmSignInScreenState extends State<YtmSignInScreen> {
  late final WebViewController _controller;
  bool _landed = false;
  bool _collecting = false;
  String _error = '';

  static const _startUrl =
      'https://accounts.google.com/ServiceLogin?service=youtube'
      '&continue=https%3A%2F%2Fmusic.youtube.com%2F'
      '&hl=en&passive=true';

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            // Once the browser lands on music.youtube.com the sign-in round
            // trip is over: collect the cookies it set on the way.
            if (uri != null && (uri.host == 'music.youtube.com' ||
                uri.host == 'www.youtube.com' && uri.path == '/')) {
              if (!_landed && !_collecting) {
                _landed = true;
                _collectCookiesAndFinish();
              }
              return NavigationDecision.navigate;
            }
            return NavigationDecision.navigate;
          },
          onWebResourceError: (error) {
            // Page-level errors (network drops) are shown; frame errors from
            // ads and trackers are not.
            if (error.isForMainFrame == true) {
              setState(() => _error = error.description);
            }
          },
        ),
      )
      ..loadRequest(Uri.parse(_startUrl));
  }

  Future<void> _collectCookiesAndFinish() async {
    if (_collecting) return;
    _collecting = true;
    try {
      final manager = WebViewCookieManager();
      final store = <String, String>{};
      for (final host in const [
        'https://music.youtube.com',
        'https://www.youtube.com',
        'https://accounts.google.com',
      ]) {
        final cookies = await manager.getCookies(domain: Uri.parse(host));
        for (final cookie in cookies) {
          if (cookie.name.isNotEmpty && cookie.value.isNotEmpty) {
            store[cookie.name] = cookie.value;
          }
        }
      }
      if (!mounted) return;
      Navigator.of(context).pop(store);
    } on Object {
      if (mounted) {
        setState(() {
          _collecting = false;
          _landed = false;
          _error = 'Could not read the sign-in cookies. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);

    return Container(
      color: c.surface,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(gutter, Space.x4, gutter, 0),
              child: Row(
                children: [
                  Text('Sign in to YouTube Music', style: theme.type.title),
                  const Spacer(),
                  _CancelButton(onTap: () => Navigator.of(context).pop(null)),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(gutter, Space.x2, gutter, Space.x2),
              child: Text(
                'The Google page itself opens here; Sora keeps only the '
                'cookies it ends up with, never the password.',
                style: theme.type.sm.copyWith(color: c.text3),
              ),
            ),
            if (_error.isNotEmpty)
              Padding(
                padding: EdgeInsets.fromLTRB(gutter, 0, gutter, Space.x2),
                child: Text(
                  _error,
                  style: theme.type.sm.copyWith(color: c.accentText),
                ),
              ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.fromLTRB(gutter, Space.x2, gutter, Space.x2),
                child: ClipRRect(
                  borderRadius: Radii.lgAll,
                  child: WebViewWidget(controller: _controller),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CancelButton extends StatelessWidget {
  const _CancelButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    return Semantics(
      button: true,
      label: 'Cancel sign in',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          child: Text(
            'Cancel',
            style: theme.type.md.copyWith(color: c.accentText),
          ),
        ),
      ),
    );
  }
}
