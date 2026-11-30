import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/playlists_api.dart';
import '../domain/playlist_models.dart';

/// Opens the sheet where a video joins or leaves playlists; resolves once it
/// is closed, so the caller can read the membership again.
/// [onOpenPlaylist] opens a playlist's page.
Future<void> showVideoPlaylistsSheet({
  required BuildContext context,
  required int videoId,
  required void Function(PlaylistInfo playlist) onOpenPlaylist,
}) async {
  PlaylistInfo? toOpen;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (BuildContext sheetContext) => VideoPlaylistsSheet(
      videoId: videoId,
      onOpenPlaylist: (PlaylistInfo playlist) {
        toOpen = playlist;
        Navigator.of(sheetContext).pop();
      },
    ),
  );
  final PlaylistInfo? playlist = toOpen;
  if (playlist != null) {
    onOpenPlaylist(playlist);
  }
}

/// Every playlist with a check on the ones the video is in; a tap adds the
/// video or takes it out of that playlist only, never touching the file.
class VideoPlaylistsSheet extends ConsumerStatefulWidget {
  const VideoPlaylistsSheet({
    super.key,
    required this.videoId,
    required this.onOpenPlaylist,
  });

  final int videoId;
  final void Function(PlaylistInfo playlist) onOpenPlaylist;

  @override
  ConsumerState<VideoPlaylistsSheet> createState() =>
      _VideoPlaylistsSheetState();
}

class _VideoPlaylistsSheetState extends ConsumerState<VideoPlaylistsSheet> {
  List<PlaylistInfo>? _all;
  Set<int> _memberIds = <int>{};
  final Set<int> _busy = <int>{};
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final PlaylistsApi api = ref.read(playlistsApiProvider);
    try {
      final List<Object> results = await Future.wait<Object>(<Future<Object>>[
        api.getAll(),
        api.forVideo(widget.videoId),
      ]);
      if (!mounted) {
        return;
      }
      final List<PlaylistInfo> all = (results[0] as List<PlaylistInfo>)
        ..sort((PlaylistInfo a, PlaylistInfo b) {
          if (a.isWatchWithAlena != b.isWatchWithAlena) {
            return a.isWatchWithAlena ? -1 : 1;
          }
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
      setState(() {
        _all = all;
        _memberIds = (results[1] as List<PlaylistInfo>)
            .map((PlaylistInfo p) => p.id)
            .toSet();
      });
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Не удалось загрузить плейлисты');
      }
    }
  }

  Future<void> _toggle(PlaylistInfo playlist) async {
    if (_busy.contains(playlist.id)) {
      return;
    }
    final bool isMember = _memberIds.contains(playlist.id);
    setState(() => _busy.add(playlist.id));
    final PlaylistsApi api = ref.read(playlistsApiProvider);
    try {
      if (isMember) {
        await api.remove(playlistId: playlist.id, videoId: widget.videoId);
      } else {
        await api.add(playlistId: playlist.id, videoId: widget.videoId);
      }
      if (!mounted) {
        return;
      }
      setState(() {
        isMember ? _memberIds.remove(playlist.id) : _memberIds.add(playlist.id);
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isMember
                  ? 'Не удалось убрать из «${playlist.name}»'
                  : 'Не удалось добавить в «${playlist.name}»',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy.remove(playlist.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final List<PlaylistInfo>? all = _all;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'Плейлисты видео',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'Отметьте плейлисты; снятая отметка убирает видео только из этого списка, файл остаётся.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Text(_error!),
              )
            else if (all == null)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (all.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text('Плейлистов пока нет'),
              )
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: <Widget>[
                    for (final PlaylistInfo playlist in all)
                      CheckboxListTile(
                        key: ValueKey<String>('video-playlist-${playlist.id}'),
                        value: _memberIds.contains(playlist.id),
                        onChanged: _busy.contains(playlist.id)
                            ? null
                            : (_) => unawaited(_toggle(playlist)),
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(playlist.name),
                        secondary: IconButton(
                          tooltip: 'Посмотреть плейлист',
                          icon: const Icon(Icons.playlist_play_rounded),
                          onPressed: () => widget.onOpenPlaylist(playlist),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
