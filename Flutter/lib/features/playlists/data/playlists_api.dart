import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/bootstrap/bootstrap_providers.dart';
import '../domain/playlist_models.dart';

final Provider<PlaylistsApi> playlistsApiProvider = Provider<PlaylistsApi>(
  (Ref ref) => PlaylistsApi(ref.watch(dioProvider)),
);

/// The server's playlists: membership of videos, the «Смотреть с Алёной»
/// button and the channel rules that fill a playlist by themselves.
class PlaylistsApi {
  PlaylistsApi(this._dio);

  final Dio _dio;

  static final Options _idempotent =
      Options(extra: <String, dynamic>{'idempotent': true});

  Future<List<PlaylistInfo>> getAll() async {
    final Response<dynamic> response =
        await _dio.get<dynamic>('/playlists/getAll', options: _idempotent);
    return _rows(response.data).map(PlaylistInfo.fromJson).toList();
  }

  /// The playlists a video is in, sorted by name.
  Future<List<PlaylistInfo>> forVideo(int videoId) async {
    final Response<dynamic> response = await _dio.get<dynamic>(
      '/playlists/forFile',
      queryParameters: <String, dynamic>{'fileId': videoId},
      options: _idempotent,
    );
    return _rows(response.data).map(PlaylistInfo.fromJson).toList();
  }

  /// The playlists of a page of videos in one request; every asked id is in
  /// the answer, with an empty list when the video is in none.
  Future<Map<int, List<PlaylistInfo>>> forVideos(List<int> videoIds) async {
    if (videoIds.isEmpty) {
      return <int, List<PlaylistInfo>>{};
    }
    final Response<dynamic> response = await _dio.post<dynamic>(
      '/playlists/forFiles',
      data: <String, dynamic>{'fileIds': videoIds.take(1000).toList()},
      options: _idempotent,
    );
    final Map<int, List<PlaylistInfo>> result = <int, List<PlaylistInfo>>{};
    for (final Map<String, dynamic> row in _rows(response.data)) {
      final int fileId = (row['fileId'] as num?)?.toInt() ?? 0;
      result[fileId] =
          _rows(row['playlists']).map(PlaylistInfo.fromJson).toList();
    }
    return result;
  }

  Future<PlaylistChange> add({required int playlistId, required int videoId}) =>
      _change('/playlists/addToPlaylist', playlistId, videoId);

  /// Takes the video out of this playlist only; the file and its other
  /// playlists stay, and channel rules will not bring it back.
  Future<PlaylistChange> remove({
    required int playlistId,
    required int videoId,
  }) =>
      _change('/playlists/removeFromPlaylist', playlistId, videoId);

  /// Adds to «Смотреть с Алёной», creating it on first use; a repeat adds
  /// nothing and answers `changed: false`.
  Future<PlaylistChange> addToWatchWithAlena(int videoId) async {
    final Response<dynamic> response = await _dio.post<dynamic>(
      '/playlists/watchWithAlena',
      data: <String, dynamic>{'fileId': videoId},
      options: _idempotent,
    );
    return PlaylistChange.fromJson(_map(response.data));
  }

  /// The videos of a playlist in its order, as catalogue rows.
  Future<List<Map<String, dynamic>>> videos(int playlistId,
      {int count = 1000}) async {
    final Response<dynamic> response = await _dio.get<dynamic>(
      '/playlists/getFiles',
      queryParameters: <String, dynamic>{'id': playlistId, 'count': count},
      options: _idempotent,
    );
    return _rows(response.data);
  }

  Future<List<PlaylistRule>> rules(int playlistId) async {
    final Response<dynamic> response = await _dio.get<dynamic>(
      '/playlists/rules',
      queryParameters: <String, dynamic>{'playlistId': playlistId},
      options: _idempotent,
    );
    return _rows(response.data).map(PlaylistRule.fromJson).toList();
  }

  /// Creates or updates "videos of this channel go to that playlist".
  Future<PlaylistRule> setRule({
    required int playlistId,
    required int seriesId,
    required bool isEnabled,
  }) async {
    final Response<dynamic> response = await _dio.post<dynamic>(
      '/playlists/rules',
      data: <String, dynamic>{
        'playlistId': playlistId,
        'seriesId': seriesId,
        'isEnabled': isEnabled,
      },
      options: _idempotent,
    );
    return PlaylistRule.fromJson(_map(response.data));
  }

  Future<void> removeRule(int ruleId) async {
    await _dio.delete<dynamic>('/playlists/rules/$ruleId',
        options: _idempotent);
  }

  /// The explicit action that adds a channel's videos already in the
  /// catalogue; returns how many were added.
  Future<int> addExistingChannelVideos(int ruleId) async {
    final Response<dynamic> response = await _dio.post<dynamic>(
      '/playlists/rules/$ruleId/addExisting',
      options: _idempotent,
    );
    return (_map(response.data)['added'] as num?)?.toInt() ?? 0;
  }

  /// Every channel, for choosing one in a rule.
  Future<List<PlaylistChannel>> channels() async {
    final Response<dynamic> response =
        await _dio.get<dynamic>('/series/getAllByOrigin', options: _idempotent);
    return _rows(response.data)
        .map(PlaylistChannel.fromJson)
        .where((PlaylistChannel channel) => channel.id > 0)
        .toList()
      ..sort((PlaylistChannel a, PlaylistChannel b) =>
          a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  Future<PlaylistChange> _change(
      String path, int playlistId, int videoId) async {
    final Response<dynamic> response = await _dio.post<dynamic>(
      path,
      data: <String, dynamic>{'fileId': videoId, 'playlistId': playlistId},
      options: _idempotent,
    );
    return PlaylistChange.fromJson(_map(response.data));
  }

  static List<Map<String, dynamic>> _rows(dynamic payload) {
    if (payload is! List) {
      return <Map<String, dynamic>>[];
    }
    return payload.whereType<Map<dynamic, dynamic>>().map(_map).toList();
  }

  static Map<String, dynamic> _map(dynamic payload) {
    if (payload is! Map) {
      return <String, dynamic>{};
    }
    return payload.map((dynamic key, dynamic value) => MapEntry('$key', value));
  }
}
