import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/widgets/lt_widgets.dart';
import '../data/notes_repository.dart';
import '../domain/notes_models.dart';

/// What the person entered in the Rating dialog.
@immutable
class RatingDialogResult {
  const RatingDialogResult({required this.rating, required this.review});

  /// From [VideoNotes.minRating] to [VideoNotes.maxRating], or null when none was picked.
  final int? rating;

  /// The Review as typed, trimmed. Empty when nothing was typed.
  final String review;
}

/// Why a delete offered by the Rating dialog did not happen; [message] is shown in the dialog.
class RatingDialogDeleteFailure implements Exception {
  const RatingDialogDeleteFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Asks for the person's Rating of a video they just finished, with their Review beside it.
///
/// What they had already given is shown to start with, so finishing a video twice changes the Rating
/// rather than asking for it from nothing; taking a score back or erasing the Review and saving clears
/// them. ✕ closes it with nothing saved. A failed save or delete keeps the dialog open with the
/// reason, so nothing typed is lost.
///
/// [onDeleteDownload] and [onDeleteFromServer] put the delete buttons into the title; each is left
/// out when null. They run after what was changed is saved, and throw [RatingDialogDeleteFailure]
/// when the delete did not happen. [isDownloaded] only words the server delete's confirmation.
Future<void> showFinishViewingRating({
  required BuildContext context,
  required WidgetRef ref,
  required int videoId,
  String title = '',
  Future<void> Function()? onDeleteDownload,
  Future<void> Function()? onDeleteFromServer,
  bool isDownloaded = false,
}) {
  final NotesRepository notes = ref.read(notesRepositoryProvider);
  // Read in the background, so the dialog opens at once and is filled in when the answer comes.
  final Future<VideoNotes?> current = notes
      .load(videoId)
      .then<VideoNotes?>((NotesSnapshot snapshot) => snapshot.notes)
      .timeout(const Duration(seconds: 10))
      .catchError((Object _) => null);
  // What the server holds after a save made here, so a later save compares with it.
  RatingDialogResult? saved;
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext dialogContext) => RatingDialog(
      title: title,
      current: current,
      isDownloaded: isDownloaded,
      onDeleteDownload: onDeleteDownload,
      onDeleteFromServer: onDeleteFromServer,
      // Only what differs from what was given before is sent, so a taken-back score or an erased
      // Review is saved as such - the same as clearing them in «Заметки».
      onSave: (RatingDialogResult result) async {
        final VideoNotes? known = await current;
        final int? knownRating = saved != null ? saved!.rating : known?.rating;
        final String knownReview =
            saved != null ? saved!.review : (known?.review ?? '').trim();
        if (result.rating != knownRating) {
          await notes.saveRating(videoId, result.rating);
        }
        if (result.review != knownReview) {
          await notes.confirmReview(videoId, result.review, title: title);
        }
        saved = result;
        ref.read(notesRevisionProvider.notifier).state++;
      },
    ),
  );
}

/// The Rating dialog itself: ten scores, a Review field and «Сохранить», with the delete buttons and
/// ✕ in the title.
///
/// [onSave] does the saving. It or a delete throwing keeps the dialog open with the error shown.
class RatingDialog extends StatefulWidget {
  const RatingDialog({
    super.key,
    required this.onSave,
    this.title = '',
    this.current,
    this.onDeleteDownload,
    this.onDeleteFromServer,
    this.isDownloaded = false,
  });

  final String title;

  /// The Rating and Review given before, when they are known; the dialog fills itself in from them
  /// unless the person has already started.
  final Future<VideoNotes?>? current;
  final Future<void> Function(RatingDialogResult result) onSave;

  /// Deletes the copy downloaded to this device; no «Удалить скачанное» button when null.
  final Future<void> Function()? onDeleteDownload;

  /// Deletes the video from the server, and the downloaded copy with it; no «Удалить с сервера»
  /// button when null. Asked about first, since it cannot be undone.
  final Future<void> Function()? onDeleteFromServer;

  /// Whether a downloaded copy exists, which the server delete's confirmation mentions.
  final bool isDownloaded;

  static Key scoreKey(int score) => Key('rating-score-$score');
  static const Key reviewFieldKey = Key('rating-review');
  static const Key saveKey = Key('rating-save');
  static const Key closeKey = Key('rating-close');
  static const Key deleteDownloadKey = Key('rating-delete-download');
  static const Key deleteFromServerKey = Key('rating-delete-server');
  static const Key deleteFromServerConfirmKey =
      Key('rating-delete-server-confirm');

  @override
  State<RatingDialog> createState() => _RatingDialogState();
}

class _RatingDialogState extends State<RatingDialog> {
  final TextEditingController _review = TextEditingController();
  int? _rating;
  bool _touched = false;
  bool _busy = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final Future<VideoNotes?>? current = widget.current;
    if (current != null) {
      unawaited(current.then(_fillFrom));
    }
  }

  void _fillFrom(VideoNotes? notes) {
    if (!mounted || _touched || notes == null) {
      return;
    }
    setState(() {
      _rating = notes.rating;
      _review.text = notes.review ?? '';
    });
  }

  @override
  void dispose() {
    _review.dispose();
    super.dispose();
  }

  /// Saving is offered once the person changed something, a taken-back score included.
  bool get _canSave => !_busy && _touched;

  /// Saves what was changed; false, with the reason shown, when that failed.
  Future<bool> _saveChanges() async {
    if (!_touched) {
      return true;
    }
    try {
      await widget.onSave(
        RatingDialogResult(rating: _rating, review: _review.text.trim()),
      );
      // Saved; a delete that fails after this does not save it again.
      _touched = false;
      return true;
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error is NotesFailure
              ? error.message
              : 'Не удалось сохранить оценку.';
        });
      }
      return false;
    }
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _saving = true;
      _error = null;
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
    await _saveThenDelete(widget.onDeleteFromServer!);
  }

  /// The Rating and Review go first, so a delete never loses what was typed.
  Future<void> _saveThenDelete(Future<void> Function() delete) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    if (await _saveChanges()) {
      try {
        await delete();
        if (mounted) {
          Navigator.of(context).pop();
        }
        return;
      } catch (error) {
        if (mounted) {
          setState(() {
            _error = error is RatingDialogDeleteFailure
                ? error.message
                : 'Не удалось удалить видео.';
          });
        }
      }
    }
    if (mounted) {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color danger = theme.colorScheme.error;
    final String title = widget.title.trim();
    final Future<void> Function()? onDeleteDownload = widget.onDeleteDownload;
    return AlertDialog(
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
              onPressed:
                  _busy ? null : () => _saveThenDelete(onDeleteDownload),
            ),
          if (widget.onDeleteFromServer != null)
            IconButton(
              key: RatingDialog.deleteFromServerKey,
              tooltip: 'Удалить с сервера',
              color: danger,
              icon: const Icon(Icons.delete_forever),
              onPressed: _busy ? null : _deleteFromServer,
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
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (title.isNotEmpty) ...<Widget>[
                Text(title, style: theme.textTheme.bodyMedium),
                const SizedBox(height: 12),
              ],
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (int score = VideoNotes.minRating;
                      score <= VideoNotes.maxRating;
                      score++)
                    ChoiceChip(
                      key: RatingDialog.scoreKey(score),
                      label: Text('$score'),
                      selected: _rating == score,
                      onSelected: _busy
                          ? null
                          : (bool selected) => setState(() {
                                _touched = true;
                                _rating = selected ? score : null;
                              }),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                key: RatingDialog.reviewFieldKey,
                controller: _review,
                enabled: !_busy,
                minLines: 2,
                maxLines: 6,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Отзыв',
                  hintText: 'Что запомнилось',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() => _touched = true),
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: TextStyle(color: danger),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        FilledButton(
          key: RatingDialog.saveKey,
          onPressed: _canSave ? _save : null,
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
