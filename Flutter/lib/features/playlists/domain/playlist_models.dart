/// The list for watching together; its own button adds a video without a
/// list picker.
const String watchWithAlenaName = 'Смотреть с Алёной';

/// A server playlist with the number of its videos still in the catalogue.
class PlaylistInfo {
  const PlaylistInfo({
    required this.id,
    required this.name,
    this.count = 0,
    this.isWatchWithAlena = false,
  });

  final int id;
  final String name;
  final int count;
  final bool isWatchWithAlena;

  factory PlaylistInfo.fromJson(Map<String, dynamic> map) {
    final int id = (map['id'] as num?)?.toInt() ?? 0;
    final String name = (map['name'] ?? '').toString().trim();
    return PlaylistInfo(
      id: id,
      name: name.isEmpty ? 'Плейлист $id' : name,
      count: (map['count'] as num?)?.toInt() ?? 0,
      isWatchWithAlena:
          map['isWatchWithAlena'] == true || name == watchWithAlenaName,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PlaylistInfo &&
      other.id == id &&
      other.name == name &&
      other.count == count &&
      other.isWatchWithAlena == isWatchWithAlena;

  @override
  int get hashCode => Object.hash(id, name, count, isWatchWithAlena);
}

/// The answer to adding a video to a playlist or taking it out.
class PlaylistChange {
  const PlaylistChange({required this.changed, this.playlist});

  /// False when the video was already in (add) or not in (remove) the list.
  final bool changed;
  final PlaylistInfo? playlist;

  factory PlaylistChange.fromJson(Map<String, dynamic> map) {
    final Object? playlist = map['playlist'];
    return PlaylistChange(
      changed: map['changed'] == true,
      playlist: playlist is Map
          ? PlaylistInfo.fromJson(
              playlist.map((dynamic k, dynamic v) => MapEntry('$k', v)),
            )
          : null,
    );
  }
}

/// "Videos of this channel go to that playlist".
class PlaylistRule {
  const PlaylistRule({
    required this.id,
    required this.playlistId,
    required this.seriesId,
    required this.seriesName,
    required this.isEnabled,
  });

  final int id;
  final int playlistId;
  final int seriesId;
  final String seriesName;
  final bool isEnabled;

  factory PlaylistRule.fromJson(Map<String, dynamic> map) {
    final int seriesId = (map['seriesId'] as num?)?.toInt() ?? 0;
    final String name = (map['seriesName'] ?? '').toString().trim();
    return PlaylistRule(
      id: (map['id'] as num?)?.toInt() ?? 0,
      playlistId: (map['playlistId'] as num?)?.toInt() ?? 0,
      seriesId: seriesId,
      seriesName: name.isEmpty ? 'Канал $seriesId' : name,
      isEnabled: map['isEnabled'] == true,
    );
  }
}

/// A channel (series) a rule can follow.
class PlaylistChannel {
  const PlaylistChannel({required this.id, required this.name});

  final int id;
  final String name;

  factory PlaylistChannel.fromJson(Map<String, dynamic> map) {
    final int id = (map['id'] as num?)?.toInt() ?? 0;
    final String name = (map['name'] ?? '').toString().trim();
    return PlaylistChannel(id: id, name: name.isEmpty ? 'Канал $id' : name);
  }
}

/// «В плейлисте: …» / «В 2 плейлистах: …» with up to [shown] names;
/// null when the video is in none.
String? membershipLine(List<PlaylistInfo> playlists, {int shown = 3}) {
  if (playlists.isEmpty) {
    return null;
  }
  final int count = playlists.length;
  final String prefix;
  if (count == 1) {
    prefix = 'В плейлисте';
  } else {
    // «в 2 плейлистах», but «в 21 плейлисте»
    final bool singular = count % 10 == 1 && count % 100 != 11;
    prefix = 'В $count ${singular ? 'плейлисте' : 'плейлистах'}';
  }
  final List<String> names =
      playlists.take(shown).map((PlaylistInfo p) => p.name).toList();
  final int rest = count - names.length;
  return '$prefix: ${names.join(', ')}${rest > 0 ? ' и ещё $rest' : ''}';
}
