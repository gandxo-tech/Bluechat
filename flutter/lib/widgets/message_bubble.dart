import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../data/models.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';

/// Bulle de message : texte, photo, fichier, note vocale, réponse citée.
class MessageBubble extends StatelessWidget {
  const MessageBubble({
    required this.message,
    super.key,
    this.senderName,
    this.onReply,
    this.onCopy,
    this.onDelete,
    this.onDeleteForAll,
  });

  final ChatMessage message;
  final String? senderName;
  final VoidCallback? onReply;
  final VoidCallback? onCopy;
  final VoidCallback? onDelete;
  final VoidCallback? onDeleteForAll;

  static String formatDuration(int ms) {
    final int totalSeconds = (ms / 1000).round();
    final int minutes = totalSeconds ~/ 60;
    final int seconds = totalSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  static String formatSize(int bytes) {
    if (bytes < 1024) return '$bytes o';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} Ko';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} Mo';
  }

  String get _time {
    final String h = message.at.hour.toString().padLeft(2, '0');
    final String m = message.at.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  Future<void> _openActions(BuildContext context) async {
    if (message.deleted) return;
    final bool out = message.outgoing;
    final bool hasText = message.text.trim().isNotEmpty;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Bc.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (BuildContext sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const BcPastille(),
                  const SizedBox(width: 8),
                  Text(
                    out ? 'MON MESSAGE' : 'MESSAGE REÇU',
                    style: const TextStyle(
                      fontSize: 10.5,
                      letterSpacing: 1.8,
                      fontWeight: FontWeight.w700,
                      color: Bc.muted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (onReply != null)
                _Action(
                  icon: BcIconName.back,
                  label: 'Répondre',
                  onTap: () {
                    Navigator.of(sheet).pop();
                    onReply!();
                  },
                ),
              if (hasText && onCopy != null)
                _Action(
                  icon: BcIconName.copy,
                  label: 'Copier le texte',
                  onTap: () {
                    Navigator.of(sheet).pop();
                    onCopy!();
                  },
                ),
              if (onDelete != null)
                _Action(
                  icon: BcIconName.trash,
                  label: 'Supprimer pour moi',
                  onTap: () {
                    Navigator.of(sheet).pop();
                    onDelete!();
                  },
                ),
              if (out && onDeleteForAll != null)
                _Action(
                  icon: BcIconName.trash,
                  label: 'Supprimer pour tout le monde',
                  danger: true,
                  onTap: () {
                    Navigator.of(sheet).pop();
                    onDeleteForAll!();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool out = message.outgoing;
    final Color textColor = out ? Bc.bg : Bc.white;
    final Color muted = out ? Bc.bg.withValues(alpha: 0.55) : Bc.muted;

    return Align(
      alignment: out ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: () => _openActions(context),
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.fromLTRB(13, 10, 13, 8),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.78,
          ),
          decoration: BoxDecoration(
            color: out ? Bc.white : Bc.surfaceSoft,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(13),
              topRight: const Radius.circular(13),
              bottomLeft: Radius.circular(out ? 13 : 4),
              bottomRight: Radius.circular(out ? 4 : 13),
            ),
            border: Border.all(color: out ? Bc.white : Bc.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (senderName != null && !out) ...<Widget>[
                Text(
                  senderName!,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: Bc.blueSoft,
                  ),
                ),
                const SizedBox(height: 4),
              ],
              if (message.replyText != null) _Quoted(message: message, dark: out),
              if (message.deleted)
                Text(
                  'Message supprimé',
                  style: TextStyle(fontSize: 13, fontStyle: FontStyle.italic, color: muted),
                )
              else
                _Body(message: message, out: out, textColor: textColor, muted: muted),
              const SizedBox(height: 5),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(_time, style: TextStyle(fontSize: 10.5, color: muted)),
                  if (out) ...<Widget>[
                    const SizedBox(width: 8),
                    BcPastille(
                      size: 5,
                      color: message.state == MessageState.queued ? Bc.red : Bc.bg,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        message.state.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10.5, color: muted),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Quoted extends StatelessWidget {
  const _Quoted({required this.message, required this.dark});

  final ChatMessage message;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final Color line = dark ? Bc.bg.withValues(alpha: 0.5) : Bc.blueSoft;
    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: line, width: 2)),
        color: dark ? Bc.bg.withValues(alpha: 0.06) : Bc.white.withValues(alpha: 0.04),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            message.replyName ?? '',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: dark ? Bc.bg.withValues(alpha: 0.7) : Bc.blueSoft,
            ),
          ),
          Text(
            message.replyText ?? '',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              color: dark ? Bc.bg.withValues(alpha: 0.7) : Bc.muted,
            ),
          ),
        ],
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.message,
    required this.out,
    required this.textColor,
    required this.muted,
  });

  final ChatMessage message;
  final bool out;
  final Color textColor;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    switch (message.kind) {
      case MessageKind.photo:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (message.filePath != null && File(message.filePath!).existsSync())
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.file(
                  File(message.filePath!),
                  width: 210,
                  fit: BoxFit.cover,
                  cacheWidth: 640,
                ),
              ),
            if (message.progress != null && message.progress! < 1)
              _Progress(value: message.progress!, dark: out)
            else
              const SizedBox(height: 2),
          ],
        );
      case MessageKind.file:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                BcIcon(name: BcIconName.file, size: 20, color: textColor),
                const SizedBox(width: 8),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        message.fileName ?? 'Fichier',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13.5, color: textColor),
                      ),
                      Text(
                        MessageBubble.formatSize(message.fileSize),
                        style: TextStyle(fontSize: 10.5, color: muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (message.progress != null && message.progress! < 1)
              _Progress(value: message.progress!, dark: out),
          ],
        );
      case MessageKind.audio:
        return _AudioContent(message: message, out: out);
      case MessageKind.system:
        return Text(message.text, style: TextStyle(fontSize: 12, color: muted));
      case MessageKind.text:
        return Text(
          message.text,
          style: TextStyle(fontSize: 14.5, height: 1.45, color: textColor),
        );
    }
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.value, required this.dark});

  final double value;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: <Widget>[
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: value,
                minHeight: 4,
                backgroundColor: dark ? Bc.bg.withValues(alpha: 0.15) : Bc.line,
                valueColor: AlwaysStoppedAnimation<Color>(dark ? Bc.bg : Bc.blueSoft),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${(value * 100).round()} %',
            style: TextStyle(
              fontSize: 10,
              color: dark ? Bc.bg.withValues(alpha: 0.6) : Bc.muted,
            ),
          ),
        ],
      ),
    );
  }
}

class _AudioContent extends StatefulWidget {
  const _AudioContent({required this.message, required this.out});

  final ChatMessage message;
  final bool out;

  @override
  State<_AudioContent> createState() => _AudioContentState();
}

class _AudioContentState extends State<_AudioContent> {
  AudioPlayer? _player;
  bool _playing = false;

  Future<void> _toggle() async {
    final String? path = widget.message.filePath;
    if (path == null || !File(path).existsSync()) return;
    _player ??= AudioPlayer();
    final AudioPlayer player = _player!;
    if (_playing) {
      await player.pause();
      if (mounted) setState(() => _playing = false);
      return;
    }
    await player.setSourceDeviceFile(path);
    player.onPlayerComplete.listen((void _) {
      if (mounted) setState(() => _playing = false);
    });
    await player.resume();
    if (mounted) setState(() => _playing = true);
  }

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool out = widget.out;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        InkWell(
          onTap: _toggle,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: out ? Bc.bg : Bc.blue.withValues(alpha: 0.18),
            ),
            alignment: Alignment.center,
            child: BcIcon(
              name: _playing ? BcIconName.pause : BcIconName.play,
              size: 16,
              color: out ? Bc.white : Bc.blueSoft,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          MessageBubble.formatDuration(widget.message.durationMs),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: out ? Bc.bg : Bc.white,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          'note vocale',
          style: TextStyle(
            fontSize: 10.5,
            color: out ? Bc.bg.withValues(alpha: 0.55) : Bc.muted,
          ),
        ),
      ],
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  final BcIconName icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final Color tone = danger ? Bc.red : Bc.white;
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 4),
        alignment: Alignment.centerLeft,
      ),
      child: Row(
        children: <Widget>[
          BcIcon(name: icon, size: 18, color: tone),
          const SizedBox(width: 12),
          Text(label, style: TextStyle(fontSize: 14, color: tone)),
        ],
      ),
    );
  }
}
