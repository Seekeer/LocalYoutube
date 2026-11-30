import 'package:flutter_test/flutter_test.dart';
import 'package:localtube_flutter/features/playlists/domain/playlist_models.dart';

PlaylistInfo _playlist(int id, String name) => PlaylistInfo(id: id, name: name);

void main() {
  group('membershipLine', () {
    test('is absent for a video in no playlist', () {
      expect(membershipLine(const <PlaylistInfo>[]), isNull);
    });

    test('names the only playlist', () {
      expect(
        membershipLine(<PlaylistInfo>[_playlist(1, watchWithAlenaName)]),
        'В плейлисте: Смотреть с Алёной',
      );
    });

    test('counts several and names them all when they fit', () {
      expect(
        membershipLine(<PlaylistInfo>[
          _playlist(2, 'Документальные'),
          _playlist(1, watchWithAlenaName),
        ]),
        'В 2 плейлистах: Документальные, Смотреть с Алёной',
      );
    });

    test('cuts a long list and says how many are left', () {
      final List<PlaylistInfo> many = <PlaylistInfo>[
        for (int i = 1; i <= 5; i++) _playlist(i, 'P$i'),
      ];
      expect(membershipLine(many), 'В 5 плейлистах: P1, P2, P3 и ещё 2');
    });

    test('agrees the noun with 21', () {
      final List<PlaylistInfo> many = <PlaylistInfo>[
        for (int i = 1; i <= 21; i++) _playlist(i, 'P$i'),
      ];
      expect(membershipLine(many, shown: 1), 'В 21 плейлисте: P1 и ещё 20');
    });
  });

  test('a playlist from the server keeps its count and the Alena flag', () {
    final PlaylistInfo playlist = PlaylistInfo.fromJson(<String, dynamic>{
      'id': 7,
      'name': watchWithAlenaName,
      'count': 3,
      'isWatchWithAlena': true,
    });
    expect(playlist.id, 7);
    expect(playlist.count, 3);
    expect(playlist.isWatchWithAlena, isTrue);
  });

  test('a change says whether anything was added and the new size', () {
    final PlaylistChange change = PlaylistChange.fromJson(<String, dynamic>{
      'changed': false,
      'playlist': <String, dynamic>{
        'id': 1,
        'name': 'Документальные',
        'count': 4
      },
    });
    expect(change.changed, isFalse);
    expect(change.playlist?.count, 4);
    expect(change.playlist?.isWatchWithAlena, isFalse);
  });

  test('a rule without a channel name still reads', () {
    final PlaylistRule rule = PlaylistRule.fromJson(<String, dynamic>{
      'id': 5,
      'playlistId': 1,
      'seriesId': 10,
      'isEnabled': true,
    });
    expect(rule.seriesName, 'Канал 10');
    expect(rule.isEnabled, isTrue);
  });
}
