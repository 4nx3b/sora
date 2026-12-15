/// Placeholder catalogue.
///
/// Original titles and artists — nothing here is a real release. The app reads
/// its real catalogue from the providers in `rust/src/providers.rs`; this gives
/// the interface something concrete to lay out before a provider is configured,
/// and keeps the screens testable offline.
library;

import '../bridge/models.dart';

const _provider = 'sample';

/// Deterministic seed per track, so the drawn key art is stable across rebuilds.
int artSeed(String id) => id.codeUnits.fold(7, (a, b) => (a * 31 + b) & 0xffff);

const featured = Track(
  id: 'sample:night-ferry',
  title: 'Night Ferry',
  artist: 'Hana Oyama',
  album: 'Harbour Lights',
  durationMs: 241000,
  provider: _provider,
);

const recentlyPlayed = <Track>[
  Track(
    id: 'sample:paper-lanterns',
    title: 'Paper Lanterns',
    artist: 'Hana Oyama',
    album: 'Harbour Lights',
    durationMs: 198000,
    provider: _provider,
  ),
  Track(
    id: 'sample:low-tide',
    title: 'Low Tide, No Wind',
    artist: 'Mera Low',
    album: 'Field Recordings',
    durationMs: 312000,
    provider: _provider,
    localPath: '/music/low-tide.opus',
  ),
  Track(
    id: 'sample:second-shift',
    title: 'Second Shift',
    artist: 'Tessellate',
    album: 'Night Work',
    durationMs: 174000,
    provider: _provider,
  ),
  Track(
    id: 'sample:kerosene',
    title: 'Kerosene Morning',
    artist: 'Ilse Brandt',
    album: 'Quiet Machines',
    durationMs: 226000,
    provider: _provider,
  ),
  Track(
    id: 'sample:glasshouse',
    title: 'Glasshouse',
    artist: 'Tessellate',
    album: 'Night Work',
    durationMs: 265000,
    provider: _provider,
  ),
  Track(
    id: 'sample:tin-roof',
    title: 'Tin Roof Static',
    artist: 'Mera Low',
    album: 'Field Recordings',
    durationMs: 203000,
    provider: _provider,
  ),
];

const albums = <Album>[
  Album(
    id: 'sample:harbour-lights',
    title: 'Harbour Lights',
    artist: 'Hana Oyama',
    year: 2024,
    trackCount: 11,
    provider: _provider,
  ),
  Album(
    id: 'sample:night-work',
    title: 'Night Work',
    artist: 'Tessellate',
    year: 2023,
    trackCount: 9,
    provider: _provider,
  ),
  Album(
    id: 'sample:field-recordings',
    title: 'Field Recordings',
    artist: 'Mera Low',
    year: 2025,
    trackCount: 14,
    provider: _provider,
  ),
  Album(
    id: 'sample:quiet-machines',
    title: 'Quiet Machines',
    artist: 'Ilse Brandt',
    year: 2022,
    trackCount: 8,
    provider: _provider,
  ),
];

/// An excerpt, written for this placeholder record.
const featuredLyrics = '''
[00:12.00]First light on the harbour wall
[00:18.40]Diesel and salt in the air
[00:24.80]The last boat leaves without a sound
[00:31.20]
[00:34.00]Count the lamps along the pier
[00:40.50]Nine, and then the dark
''';

const featuredSynopsis =
    'Recorded over two winters in a shipping office on the east quay. '
    'Field tape, upright piano and a borrowed drum machine; the ferry '
    'timetable gave the record its tempo.';
