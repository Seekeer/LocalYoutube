import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/widgets/lt_widgets.dart';
import '../domain/notes_models.dart';
import 'notes_section.dart';
import 'voice_text_field.dart';

/// Why a delete offered by the Rating dialog did not happen; [message] is shown in the dialog.
class RatingDialogDeleteFailure implements Exception {
  const RatingDialogDeleteFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The one dialog shown after a viewing, whether the video played to its end or was finished by hand.
///
/// It asks for a Rating and a Review; [withNotes] adds the rest of «Заметки» - Topics, Action and
/// Video Query. What was given before is shown to start with, so finishing a video twice changes it
/// rather than asking from nothing. ✕ closes it with nothing saved. A failed save or delete keeps the
/// dialog open with the reason, so nothing typed is lost.
///
/// [onDeleteDownload] and [onDeleteFromServer] put the delete buttons into the title; each is left
/// out when null. They run after what was changed is saved, and throw [RatingDialogDeleteFailure]
/// when the delete did not happen. [isDownloaded] only words the server delete's confirmation.
Future<void> showRatingDialog({
  required BuildContext context,
  required int videoId,
  String title = '',
  bool withNotes = false,
  Future<void> Function()? onDeleteDownload,
  Future<void> Function()? onDeleteFromServer,
  bool isDownloaded = false,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => RatingDialog(
      videoId: videoId,
      title: title,
      withNotes: withNotes,
      isDownloaded: isDownloaded,
      onDeleteDownload: onDeleteDownload,
      onDeleteFromServer: onDeleteFromServer,
    ),
  );
}

/// The dialog of [showRatingDialog]: the delete buttons and ✕ stay in the title and «Сохранить» at
/// the bottom while the notes between them scroll.
class RatingDialog extends ConsumerStatefulWidget {
  const RatingDialog({
    super.key,
    required this.videoId,
    this.title = '',
    this.withNotes = false,
    this.onDeleteDownload,
    this.onDeleteFromServer,
    this.isDownloaded = false,
  });

  final int videoId;
  final String title;

  /// Whether Topics, Action and Video Query are offered besides the Rating and the Review.
  final bool withNotes;

  /// Deletes the copy downloaded to this device; no «Удалить скачанное» button when null.
  final Future<void> Function()? onDeleteDownload;

  /// Deletes the video from the server, and the downloaded copy with it; no «Удалить с сервера»
  /// button when null. Asked about first, since it cannot be undone.
  final Future<void> Function()? onDeleteFromServer;

  /// Whether a downloaded copy exists, which the server delete's confirmation mentions.
  final bool isDownloaded;

  static Key scoreKey(int score) => NotesContent.scoreKey(score);
  static const Key reviewFieldKey = NotesContent.reviewFieldKey;
  static const Key saveKey = Key('rating-save');
  static const Key closeKey = Key('rating-close');
  static const Key deleteDownloadKey = Key('rating-delete-download');
  static const Key deleteFromServerKey = Key('rating-delete-server');
  static const Key deleteFromServerConfirmKey =
      Key('rating-delete-server-confirm');

  @override
  ConsumerState<RatingDialog> createState() => _RatingDialogState();
}

class _RatingDialogState extends ConsumerState<RatingDialog> {
  final GlobalKey<NotesContentState> _notes = GlobalKey<NotesContentState>();
  bool _busy = false;
  bool _saving = false;
  String? _message;
  bool _messageIsError = false;

  void _show(String message, {bool isError = false}) {
    if (mounted) {
      setState(() {
        _message = message;
        _messageIsError = isError;
      });
    }
  }

  /// Saves what was changed; false, with the reason shown, when that failed.
  /// With [keepUnsent] false, for a video about to leave the server, no Drafts are made for it.
  Future<bool> _saveChanges({bool keepUnsent = true}) async {
    final ScaffoldMessengerState? messenger =
        ScaffoldMessenger.maybeOf(context);
    try {
      final String? notice =
          await _notes.currentState!.saveChanges(keepUnsent: keepUnsent);
      if (notice != null) {
        // The dialog is about to close, so this is said on the screen below it.
        messenger?.showSnackBar(SnackBar(content: Text(notice)));
      }
      return true;
    } catch (error) {
      _show(
        error is NotesFailure ? error.message : 'Не удалось сохранить.',
        isError: true,
      );
      return false;
    }
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _saving = true;
      _message = null;
    });
    final bool saved = await _saveChanges();
    if (!mounted) {
      return;
    }
    if (saved) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = false;
      _saving = false;
    });
  }

  Future<void> _deleteFromServer() async {
    final bool confirmed = await ltConfirm(
      context,
      title: 'Удалить видео с сервера?',
      message: widget.isDownloaded
          ? 'Видео исчезнет из библиотеки на всех устройствах. '
              'Скачанная копия тоже будет удалена.'
          : 'Видео исчезнет из библиотеки на всех устройствах.',
      confirmLabel: 'Удалить',
      confirmKey: RatingDialog.deleteFromServerConfirmKey,
    );
    if (!confirmed || !mounted) {
      return;
    }
    await _saveThenDelete(widget.onDeleteFromServer!, keepUnsent: false);
  }

  /// What was entered goes first, so a delete never loses it.
  Future<void> _saveThenDelete(
    Future<void> Function() delete, {
    bool keepUnsent = true,
  }) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    if (await _saveChanges(keepUnsent: keepUnsent)) {
      try {
        await delete();
        if (mounted) {
          Navigator.of(context).pop();
        }
        return;
      } catch (error) {
        _show(
          error is RatingDialogDeleteFailure
              ? error.message
              : 'Не удалось удалить видео.',
          isError: true,
        );
      }
    }
    if (mounted) {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // A recording in progress would be lost by saving, so saving waits for it.
    return ValueListenableBuilder<Object?>(
      valueListenable: ref.watch(voiceRecordingOwnerProvider),
      builder: (BuildContext context, Object? recording, _) => PopScope(
        canPop: !_busy,
        child: _buildDialog(context, recording: recording != null),
      ),
    );
  }

  Widget _buildDialog(BuildContext context, {required bool recording}) {
    final ThemeData theme = Theme.of(context);
    final Color danger = theme.colorScheme.error;
    final String title = widget.title.trim();
    final String? message = _message;
    final NotesContentState? notes = _notes.currentState;
    final bool ready = !_busy && !recording && !(notes?.isWorking ?? false);
    final Future<void> Function()? onDeleteDownload = widget.onDeleteDownload;
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      titlePadding: const EdgeInsets.fromLTRB(24, 16, 12, 0),
      title: Row(
        children: <Widget>[
          const Expanded(child: Text('Оцените видео')),
          if (onDeleteDownload != null)
            IconButton(
              key: RatingDialog.deleteDownloadKey,
              tooltip: 'Удалить скачанное',
              color: danger,
              icon: const Icon(Icons.file_download_off),
              onPressed: ready ? () => _saveThenDelete(onDeleteDownload) : null,
            ),
          if (widget.onDeleteFromServer != null)
            IconButton(
              key: RatingDialog.deleteFromServerKey,
              tooltip: 'Удалить с сервера',
              color: danger,
              icon: const Icon(Icons.delete_forever),
              onPressed: ready ? _deleteFromServer : null,
            ),
          IconButton(
            key: RatingDialog.closeKey,
            tooltip: 'Закрыть',
            icon: const Icon(Icons.close),
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
          ),
        ],
      ),
      content: SizedBox(
        width: widget.withNotes ? 640 : 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (title.isNotEmpty) ...<Widget>[
                      Text(title, style: theme.textTheme.bodyMedium),
                      const SizedBox(height: 12),
                    ],
                    NotesContent.rating(
                      key: _notes,
                      videoId: widget.videoId,
                      title: widget.title,
                      withNotes: widget.withNotes,
                      enabled: !_busy,
                      onChanged: () {
                        if (mounted) {
                          setState(() {});
                        }
                      },
                      onMessage: _show,
                    ),
                  ],
                ),
              ),
            ),
            if (message != null) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                message,
                style: _messageIsError ? TextStyle(color: danger) : null,
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        FilledButton(
          key: RatingDialog.saveKey,
          onPressed: ready && (notes?.hasChanges ?? false) ? _save : null,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Сохранить'),
        ),
      ],
    );
  }
}
