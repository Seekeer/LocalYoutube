import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/bootstrap/bootstrap_providers.dart';
import '../../../app/router/app_routes.dart';
import '../../../shared/widgets/lt_widgets.dart';
import '../../../shared/widgets/state_feedback.dart';
import '../../../shared/widgets/video_list_item.dart';
import '../../player/presentation/player_navigation_result.dart';
import '../data/playlists_api.dart';
import '../domain/playlist_models.dart';

/// One playlist: its videos in order, playback from any of them (opening the
/// page never starts it), taking a video out, and the channel rules that add
/// new videos by themselves.
class PlaylistPage extends ConsumerStatefulWidget {
  const PlaylistPage({super.key, required this.playlistId});

  final int playlistId;

  @override
  ConsumerState<PlaylistPage> createState() => _PlaylistPageState();
}

class _PlaylistPageState extends ConsumerState<PlaylistPage> {
  PlaylistInfo? _playlist;
  List<Map<String, dynamic>>? _videos;
  List<PlaylistRule> _rules = <PlaylistRule>[];
  List<PlaylistChannel>? _channels;
  final Set<int> _busyRules = <int>{};
  String? _error;

  PlaylistsApi get _api => ref.read(playlistsApiProvider);

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final List<Object> results = await Future.wait<Object>(<Future<Object>>[
        _api.getAll(),
        _api.videos(widget.playlistId),
        _api.rules(widget.playlistId),
      ]);
      if (!mounted) {
        return;
      }
      final List<PlaylistInfo> all = results[0] as List<PlaylistInfo>;
      final PlaylistInfo? playlist =
          all.where((PlaylistInfo p) => p.id == widget.playlistId).firstOrNull;
      setState(() {
        _playlist = playlist;
        _videos = results[1] as List<Map<String, dynamic>>;
        _rules = results[2] as List<PlaylistRule>;
        _error = playlist == null ? 'Такого плейлиста нет' : null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Не удалось загрузить плейлист');
      }
    }
  }

  int _videoId(Map<String, dynamic> row) => (row['id'] as num?)?.toInt() ?? 0;

  String _videoTitle(Map<String, dynamic> row) =>
      (row['displayName'] ?? row['name'] ?? row['title'] ?? 'Видео').toString();

  String? _coverUrl(int videoId) {
    try {
      return Uri.parse(ref.read(appConfigProvider).apiBaseUrl)
          .resolve('/api/files/getImage?fileId=$videoId&isMobile=true')
          .toString();
    } catch (_) {
      return null;
    }
  }

  Future<void> _play(Map<String, dynamic> row) async {
    final String description = (row['description'] ?? '').toString().trim();
    final PlayerNavigationResult? result =
        await context.push<PlayerNavigationResult>(
      '${AppRoutes.player}/${_videoId(row)}',
      extra: <String, String>{
        'title': _videoTitle(row),
        if (description.isNotEmpty) 'description': description,
      },
    );
    if (!mounted) {
      return;
    }
    showPlayerNavigationResultSnackBar(context, result);
    unawaited(_load());
  }

  Future<void> _remove(Map<String, dynamic> row) async {
    final int videoId = _videoId(row);
    try {
      final PlaylistChange change =
          await _api.remove(playlistId: widget.playlistId, videoId: videoId);
      if (!mounted) {
        return;
      }
      setState(() {
        _videos = _videos
            ?.where((Map<String, dynamic> item) => _videoId(item) != videoId)
            .toList();
        _playlist = change.playlist ?? _playlist;
      });
      _snack('Убрано из «${_playlist?.name ?? ''}»');
    } catch (_) {
      _snack('Не удалось убрать видео');
    }
  }

  Future<void> _withRule(
      PlaylistRule rule, Future<void> Function() action) async {
    setState(() => _busyRules.add(rule.id));
    try {
      await action();
    } catch (_) {
      _snack('Не удалось изменить правило');
    } finally {
      if (mounted) {
        setState(() => _busyRules.remove(rule.id));
      }
    }
  }

  Future<void> _toggleRule(PlaylistRule rule, bool enabled) => _withRule(
        rule,
        () async {
          final PlaylistRule updated = await _api.setRule(
            playlistId: widget.playlistId,
            seriesId: rule.seriesId,
            isEnabled: enabled,
          );
          if (mounted) {
            setState(() {
              _rules = _rules
                  .map((PlaylistRule r) => r.id == updated.id ? updated : r)
                  .toList();
            });
          }
        },
      );

  Future<void> _removeRule(PlaylistRule rule) => _withRule(rule, () async {
        await _api.removeRule(rule.id);
        if (mounted) {
          setState(() {
            _rules = _rules.where((PlaylistRule r) => r.id != rule.id).toList();
          });
        }
      });

  Future<void> _addExisting(PlaylistRule rule) => _withRule(rule, () async {
        final int added = await _api.addExistingChannelVideos(rule.id);
        _snack(
          added > 0
              ? 'Добавлено видео: $added'
              : 'Новых видео канала нет — все уже здесь или убраны вручную',
        );
        if (added > 0) {
          await _load();
        }
      });

  Future<void> _addRule() async {
    List<PlaylistChannel>? channels = _channels;
    if (channels == null) {
      try {
        channels = await _api.channels();
        _channels = channels;
      } catch (_) {
        _snack('Не удалось загрузить каналы');
        return;
      }
    }
    if (!mounted) {
      return;
    }
    final Set<int> used = _rules.map((PlaylistRule r) => r.seriesId).toSet();
    final List<PlaylistChannel> free =
        channels.where((PlaylistChannel c) => !used.contains(c.id)).toList();
    final PlaylistChannel? picked = await showModalBottomSheet<PlaylistChannel>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext sheetContext) => _ChannelPicker(channels: free),
    );
    if (picked == null || !mounted) {
      return;
    }
    try {
      final PlaylistRule rule = await _api.setRule(
        playlistId: widget.playlistId,
        seriesId: picked.id,
        isEnabled: true,
      );
      if (!mounted) {
        return;
      }
      setState(() => _rules = <PlaylistRule>[..._rules, rule]);
      _snack('Новые видео канала «${rule.seriesName}» будут добавляться сюда');
    } catch (_) {
      _snack('Не удалось сохранить правило');
    }
  }

  void _snack(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final PlaylistInfo? playlist = _playlist;
    final List<Map<String, dynamic>>? videos = _videos;
    return Scaffold(
      appBar: AppBar(
        title: Text(playlist?.name ?? 'Плейлист'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Обновить',
            icon: const Icon(Icons.refresh),
            onPressed: () => unawaited(_load()),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: _error != null
              ? StateFeedbackPlaceholder(
                  icon: Icons.error_outline,
                  title: _error!,
                  message: 'Потяните вниз или нажмите «Повторить».',
                  actionLabel: 'Повторить',
                  onAction: () => unawaited(_load()),
                )
              : playlist == null || videos == null
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: _buildList(context, playlist, videos),
                    ),
        ),
      ),
    );
  }

  Widget _buildList(
    BuildContext context,
    PlaylistInfo playlist,
    List<Map<String, dynamic>> videos,
  ) {
    final ThemeData theme = Theme.of(context);
    return ListView(
      key: const Key('playlist-page-list'),
      padding: ltListPadding(context, top: 4),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '${playlist.count} видео',
                  key: const Key('playlist-page-count'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              FilledButton.icon(
                key: const Key('playlist-page-play'),
                onPressed: videos.isEmpty
                    ? null
                    : () => unawaited(_play(videos.first)),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Смотреть'),
              ),
            ],
          ),
        ),
        if (videos.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('В плейлисте пока нет видео.'),
          ),
        for (final Map<String, dynamic> row in videos)
          PortraitVideoListItem(
            key: ValueKey<int>(_videoId(row)),
            imageUrl: _coverUrl(_videoId(row)),
            allowNetworkFallback: true,
            title: _videoTitle(row),
            metadataLine: (row['seriesName'] ?? '').toString(),
            watchedFraction: null,
            isDownloaded: false,
            onTap: () => unawaited(_play(row)),
            trailing: IconButton(
              tooltip: 'Убрать из плейлиста (файл останется)',
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: () => unawaited(_remove(row)),
            ),
          ),
        const SizedBox(height: 16),
        LtSectionCard(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Автодобавление по каналам',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                'Новые видео выбранных каналов попадают в конец плейлиста сами. '
                'Видео, убранные вручную, правило не возвращает.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              for (final PlaylistRule rule in _rules)
                _RuleTile(
                  rule: rule,
                  busy: _busyRules.contains(rule.id),
                  onToggle: (bool value) => unawaited(_toggleRule(rule, value)),
                  onAddExisting: () => unawaited(_addExisting(rule)),
                  onRemove: () => unawaited(_removeRule(rule)),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('playlist-page-add-rule'),
                  onPressed: () => unawaited(_addRule()),
                  icon: const Icon(Icons.add),
                  label: const Text('Добавлять видео канала сюда'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RuleTile extends StatelessWidget {
  const _RuleTile({
    required this.rule,
    required this.busy,
    required this.onToggle,
    required this.onAddExisting,
    required this.onRemove,
  });

  final PlaylistRule rule;
  final bool busy;
  final ValueChanged<bool> onToggle;
  final VoidCallback onAddExisting;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SwitchListTile(
          key: ValueKey<String>('playlist-rule-${rule.id}'),
          contentPadding: EdgeInsets.zero,
          title: Text(rule.seriesName),
          subtitle:
              Text(rule.isEnabled ? 'Новые видео добавляются' : 'Выключено'),
          value: rule.isEnabled,
          onChanged: busy ? null : onToggle,
        ),
        Wrap(
          spacing: 8,
          children: <Widget>[
            OutlinedButton.icon(
              onPressed: busy ? null : onAddExisting,
              icon: const Icon(Icons.playlist_add_rounded),
              label: const Text('Добавить существующие видео канала'),
            ),
            TextButton.icon(
              onPressed: busy ? null : onRemove,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Удалить правило'),
            ),
          ],
        ),
        const Divider(),
      ],
    );
  }
}

class _ChannelPicker extends StatefulWidget {
  const _ChannelPicker({required this.channels});

  final List<PlaylistChannel> channels;

  @override
  State<_ChannelPicker> createState() => _ChannelPickerState();
}

class _ChannelPickerState extends State<_ChannelPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final String query = _query.trim().toLowerCase();
    final List<PlaylistChannel> shown = query.isEmpty
        ? widget.channels
        : widget.channels
            .where((PlaylistChannel c) => c.name.toLowerCase().contains(query))
            .toList();
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                autofocus: false,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Канал',
                ),
                onChanged: (String value) => setState(() => _query = value),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: shown.length,
                itemBuilder: (BuildContext context, int index) => ListTile(
                  title: Text(shown[index].name),
                  onTap: () => Navigator.of(context).pop(shown[index]),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
