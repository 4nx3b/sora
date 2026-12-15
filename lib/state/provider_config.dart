/// The provider configuration the search and stream flows read.
///
/// The settings persist the user's choices; this is the in-memory view the
/// `ProviderClient`s (one per screen, one for the player) share, refreshed by
/// the settings controller on restore and on change.
library;

import '../net/navidrome.dart';

class ProviderConfig {
  ProviderConfig._();

  /// Provider ids in the user's merge order (FEATURES.md, "Provider order").
  static List<String> order = ['local', 'innertube', 'jiosaavn', 'navidrome', 'soundcloud'];

  /// Which providers are on.
  static Set<String> enabled = {'local', 'innertube'};

  /// The Navidrome server fields, when configured.
  static NavidromeServer navidrome =
      const NavidromeServer(url: '', username: '', password: '');

  static bool isOn(String id) => enabled.contains(id);

  /// The ordered list of enabled remote search providers.
  static List<String> get searchOrder =>
      [for (final id in order) if (id != 'local' && isOn(id)) id];

  /// Apply a full configuration (from the persisted settings).
  static void configure({
    required List<String> order,
    required Set<String> enabled,
    required String navidromeUrl,
    required String navidromeUser,
    required String navidromePassword,
  }) {
    ProviderConfig.order = order;
    ProviderConfig.enabled = enabled;
    navidrome = NavidromeServer(
      url: navidromeUrl,
      username: navidromeUser,
      password: navidromePassword,
    );
  }

  static void reset() {
    order = ['local', 'innertube', 'jiosaavn', 'navidrome', 'soundcloud'];
    enabled = {'local', 'innertube'};
    navidrome = const NavidromeServer(url: '', username: '', password: '');
  }
}
