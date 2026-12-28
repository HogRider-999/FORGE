import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';

/// What the phone is playing right now, read from the Android media
/// session through the notification listener. Display-only: never
/// stored, never uploaded, no listening history is kept.
class NowPlayingState {
  const NowPlayingState({
    this.accessGranted = false,
    this.title,
    this.artist,
    this.playing = false,
    this.artwork,
  });

  /// Whether the user enabled notification access for FORGE. Without
  /// it Android will not share media sessions, so the disc is purely
  /// decorative and tapping it offers to open the system setting.
  final bool accessGranted;
  final String? title;
  final String? artist;
  final bool playing;

  /// Album art as PNG bytes, already downscaled natively.
  final Uint8List? artwork;

  bool get hasTrack => (title ?? '').trim().isNotEmpty;

  String get label {
    final name = (title ?? '').trim();
    final who = (artist ?? '').trim();
    if (name.isEmpty) return who;
    return who.isEmpty ? name : '$name · $who';
  }

  static NowPlayingState parse(Object? raw) {
    if (raw is! Map) return const NowPlayingState();
    String? text(String key) {
      final value = raw[key];
      return value is String && value.trim().isNotEmpty ? value : null;
    }

    final art = raw['artwork'];
    return NowPlayingState(
      accessGranted: raw['accessGranted'] == true,
      title: text('title'),
      artist: text('artist'),
      playing: raw['playing'] == true,
      artwork: art is Uint8List && art.isNotEmpty ? art : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is NowPlayingState &&
      other.accessGranted == accessGranted &&
      other.title == title &&
      other.artist == artist &&
      other.playing == playing &&
      identical(other.artwork, artwork);

  @override
  int get hashCode =>
      Object.hash(accessGranted, title, artist, playing, artwork);
}

/// Bridge to the Android media session (see
/// MediaNotificationListener.kt). Android only; everywhere else
/// [supported] is false and every call is a harmless no-op so the
/// disc simply stays hidden on web/iOS.
class NowPlayingService {
  NowPlayingService({
    MethodChannel? methods,
    EventChannel? events,
    bool? supported,
  }) : _methods = methods ?? const MethodChannel('forge/media'),
       _events = events ?? const EventChannel('forge/media/events'),
       supported =
           supported ??
           (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  final MethodChannel _methods;
  final EventChannel _events;
  final bool supported;

  Future<NowPlayingState> current() async {
    if (!supported) return const NowPlayingState();
    try {
      return NowPlayingState.parse(
        await _methods.invokeMethod<Object?>('state'),
      );
    } catch (_) {
      return const NowPlayingState();
    }
  }

  /// Push updates whenever the track or playback state changes.
  /// Errors (e.g. no native side) are swallowed into a quiet stream.
  Stream<NowPlayingState> watch() {
    if (!supported) return const Stream.empty();
    return _events
        .receiveBroadcastStream()
        .map(NowPlayingState.parse)
        .handleError((Object _) {});
  }

  Future<void> toggle() => _call('toggle');
  Future<void> next() => _call('next');

  /// Opens the system "Notification access" settings page so the
  /// user can allow FORGE to read the media session.
  Future<void> openAccessSettings() => _call('openAccessSettings');

  Future<void> _call(String method) async {
    if (!supported) return;
    try {
      await _methods.invokeMethod<Object?>(method);
    } catch (_) {
      // No media session / no permission: the disc just stays still.
    }
  }
}
