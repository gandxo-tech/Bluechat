import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../data/comfort.dart';
import '../data/safety.dart';
import '../screens/media_viewer_screen.dart';
import 'safety_notice.dart';
import 'bc_avatar.dart';

import '../data/format.dart';
import '../data/haptics.dart';
import '../data/models.dart';
import '../data/reactions.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    required this.message,
    super.key,
    this.senderName,
    this.senderPhoto,
    this.selected = false,
    this.selectionMode = false,
    this.grouped = false,
    this.highlight = false,
    this.onTap,
    this.onLongPress,
    this.onReply,
    this.onCopy,
    this.onDelete,
    this.onDeleteForAll,
    this.onPin,
    this.onOpenQuoted,
    this.quotedDeleted = false,
    this.onInstallPack,
    this.onReact,
    this.onEdit,
    this.onSelect,
    this.nameFor,
    this.photoFor,
    this.onForward,
  });

  final ChatMessage message;
  final String? senderName;

  /// Photo de l'auteur, affichée à côté de son nom dans un salon.
  final String? senderPhoto;
  final bool selected;
  final bool selectionMode;

  /// Message consécutif du même auteur : moins d'espace, coins plus serrés.
  final bool grouped;
  final bool highlight;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onReply;
  final VoidCallback? onCopy;
  final VoidCallback? onDelete;
  final VoidCallback? onDeleteForAll;
  final VoidCallback? onPin;
  final VoidCallback? onOpenQuoted;

  /// Le message cité a été effacé pour tout le monde.
  final bool quotedDeleted;

  /// Installe un paquet d'autocollants reçu (fichier .bluechatstickers).
  final VoidCallback? onInstallPack;

  /// Réaction choisie depuis la barre rapide ou le clavier d'émojis.
  final ValueChanged<String>? onReact;
  final VoidCallback? onEdit;
  final VoidCallback? onSelect;
  final String Function(String key)? nameFor;
  final String? Function(String key)? photoFor;
  final VoidCallback? onForward;

  static String formatDuration(int ms) => BcFormat.duration(ms);

  Future<void> _menu(BuildContext context) async {
    if (message.deleted) return;
    final bool out = message.outgoing;
    final bool hasText = message.text.trim().isNotEmpty;
    await showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (BuildContext sheet) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 0, 0, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _reactionRow(sheet),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 12, 10),
                  child: Row(
                    children: <Widget>[
                      BcPastille(),
                      SizedBox(width: 8),
                      Text(
                        out ? 'MON MESSAGE' : 'MESSAGE REÇU',
                        style: TextStyle(
                          fontSize: 10.5,
                          letterSpacing: 1.8,
                          fontWeight: FontWeight.w700,
                          color: Bc.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: 62,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(
                      children: <Widget>[
                        if (onReply != null)
                          _Quick(
                            icon: BcIconName.back,
                            label: 'Répondre',
                            onTap: () {
                              Navigator.of(sheet).pop();
                              onReply!();
                            },
                          ),
                        if (onPin != null)
                          _Quick(
                            icon: BcIconName.pin,
                            label: message.pinned
                                ? 'Désépingler'
                                : 'Épingler dans la conversation',
                            onTap: () {
                              Navigator.of(sheet).pop();
                              onPin!();
                            },
                          ),
                        if (message.editable && onEdit != null)
                          _Quick(
                            icon: BcIconName.edit,
                            label: 'Modifier',
                            onTap: () {
                              Navigator.of(sheet).pop();
                              onEdit!();
                            },
                          ),
                        if (onForward != null)
                          _Quick(
                            icon: BcIconName.send,
                            label: 'Transférer',
                            onTap: () {
                              Navigator.of(sheet).pop();
                              onForward!();
                            },
                          ),
                        if (onSelect != null &&
                            (onReply != null || onCopy != null))
                          _Quick(
                            icon: BcIconName.check,
                            label: 'Sélectionner',
                            onTap: () {
                              Navigator.of(sheet).pop();
                              onSelect!();
                            },
                          ),
                        if (hasText && onCopy != null)
                          _Quick(
                            icon: BcIconName.copy,
                            label: 'Copier le texte',
                            onTap: () {
                              Navigator.of(sheet).pop();
                              onCopy!();
                            },
                          ),
                        if (onDeleteForAll != null && out)
                          _Quick(
                            icon: BcIconName.trash,
                            label: 'Effacer pour tout le monde',
                            onTap: () {
                              Navigator.of(sheet).pop();
                              onDeleteForAll!();
                            },
                          ),
                        if (onDelete != null)
                          _Quick(
                            icon: BcIconName.trash,
                            label: 'Supprimer pour moi',
                            onTap: () {
                              Navigator.of(sheet).pop();
                              onDelete!();
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Rangée des six réactions rapides, en haut du menu d'un message.
  Widget _reactionRow(BuildContext sheet) {
    return Container(
      decoration: BoxDecoration(
        color: Bc.surface,
        border: Border(bottom: BorderSide(color: Bc.line)),
      ),
      child: Row(
        children: <Widget>[
          for (final BcReaction item in reactions)
            Expanded(
              child: Tooltip(
                message: item.label,
                child: InkWell(
                  onTap: () {
                    Navigator.of(sheet).pop();
                    onReact?.call(item.id);
                  },
                  child: SizedBox(
                    height: 54,
                    child: Center(
                      child: BcIcon(
                        name: item.icon,
                        size: 22,
                        color: message.reactions['me'] == item.id
                            ? Bc.blueSoft
                            : Bc.white,
                        stroke: message.reactions['me'] == item.id ? 1.9 : 1.4,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Au toucher d'une pastille, montre qui a réagi, avec son nom.
  void _whoReacted(BuildContext context) {
    final List<MapEntry<String, String>> people = message.reactions.entries
        .toList();
    if (people.isEmpty) return;
    showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
              child: Text(
                people.length > 1
                    ? '${people.length} RÉACTIONS'
                    : 'UNE RÉACTION',
                style: TextStyle(
                  fontSize: 10.5,
                  letterSpacing: 1.8,
                  fontWeight: FontWeight.w700,
                  color: Bc.muted,
                ),
              ),
            ),
            for (final MapEntry<String, String> entry in people)
              Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: Bc.line)),
                ),
                child: Row(
                  children: <Widget>[
                    BcAvatar(
                      pseudo:
                          entry.key == 'me'
                              ? 'Moi'
                              : (message.reactionNames[entry.key] ??
                                    nameFor?.call(entry.key) ??
                                    'Quelqu\'un'),
                      photoPath: photoFor?.call(entry.key),
                      size: 28,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        entry.key == 'me'
                            ? 'Moi'
                            : (message.reactionNames[entry.key] ??
                                  nameFor?.call(entry.key) ??
                                  'Quelqu\'un'),
                        style: const TextStyle(fontSize: 14),
                      ),
                    ),
                    BcIcon(
                      name: reactionFor(entry.value).icon,
                      size: 17,
                      color: Bc.blueSoft,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      reactionFor(entry.value).label,
                      style: TextStyle(fontSize: 12, color: Bc.muted),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Pastilles plates sous la bulle : icône au trait et nombre.
  Widget _reactionPills(BuildContext context) {
    if (message.reactions.isEmpty) return const SizedBox.shrink();
    final Map<String, int> counts = <String, int>{};
    for (final String emoji in message.reactions.values) {
      counts[emoji] = (counts[emoji] ?? 0) + 1;
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 6, top: 1),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: <Widget>[
          for (final MapEntry<String, int> entry in counts.entries)
            InkWell(
              onTap: () => _whoReacted(context),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 7,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: Bc.surface,
                  border: Border.all(color: Bc.line),
                  borderRadius: BorderRadius.circular(2),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    BcIcon(
                      name: reactionFor(entry.key).icon,
                      size: 14,
                      color: Bc.blueSoft,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      entry.value > 1 ? '${entry.value}' : '',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool out = message.outgoing;
    final Color text = out ? Bc.outgoingText : Bc.incomingText;
    final Color quiet = out
        ? Bc.outgoingText.withValues(alpha: 0.72)
        : Bc.muted;
    final Color bubble = out ? Bc.outgoing : Bc.incoming;
    final bool sending =
        out && message.progress != null && message.progress! < 1;

    if (message.kind == MessageKind.sticker) {
      final bool exists =
          message.filePath != null && File(message.filePath!).existsSync();
      return Align(
        alignment: out ? Alignment.centerRight : Alignment.centerLeft,
        child: GestureDetector(
          onLongPress: onLongPress ?? () => _menu(context),
          onTap: onTap,
          child: Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Bc.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Bc.line),
            ),
            child: exists
                ? Image.file(
                    File(message.filePath!),
                    width: 96,
                    height: 96,
                    fit: BoxFit.contain,
                    cacheWidth: 512,
                    errorBuilder:
                        (
                          BuildContext context,
                          Object error,
                          StackTrace? stack,
                        ) => Text(
                          'Autocollant',
                          style: TextStyle(fontSize: 13, color: quiet),
                        ),
                  )
                : Text(
                    'Autocollant',
                    style: TextStyle(fontSize: 13, color: quiet),
                  ),
          ),
        ),
      );
    }

    final Widget bubbleWidget = AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          margin: EdgeInsets.only(
            bottom: grouped ? 3 : 8,
            right: out ? 4 : 0,
            left: out ? 0 : 4,
          ),
          padding: const EdgeInsets.fromLTRB(13, 10, 13, 8),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.76,
          ),
          decoration: BoxDecoration(
            gradient: out ? Bc.accentGradient : null,
            color: out ? null : bubble,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(Bc.radiusBubble),
              topRight: const Radius.circular(Bc.radiusBubble),
              bottomLeft: Radius.circular(
                out ? Bc.radiusBubble : Bc.radiusTail,
              ),
              bottomRight: Radius.circular(
                out ? Bc.radiusTail : Bc.radiusBubble,
              ),
            ),
            border: Border.all(
              color: selected
                  ? Bc.blueSoft
                  : highlight
                  ? Bc.blue
                  : (out ? Colors.transparent : Bc.line),
              width: selected || highlight ? 1.8 : 1,
            ),
            boxShadow: out
                ? null
                : const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x0F000000),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (senderName != null && !out && !grouped) ...<Widget>[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    BcAvatar(
                      pseudo: senderName!,
                      photoPath: senderPhoto,
                      size: 20,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        senderName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                          color: Bc.blueSoft,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
              ],
              if (message.replyText != null)
                _Quoted(
                  message: message,
                  out: out,
                  deleted: quotedDeleted,
                  onTap: quotedDeleted ? null : onOpenQuoted,
                ),
              if (message.deleted)
                Text(
                  'Message supprimé',
                  style: TextStyle(
                    fontSize: 13,
                    fontStyle: FontStyle.italic,
                    color: quiet,
                  ),
                )
              else
                _Body(
                  message: message,
                  out: out,
                  text: text,
                  quiet: quiet,
                  sending: sending,
                  onInstallPack: onInstallPack,
                ),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (message.pinned) ...<Widget>[
                    BcIcon(name: BcIconName.pin, size: 11, color: quiet),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    BcFormat.time(message.at),
                    style: TextStyle(
                      fontSize: 10,
                      color: out
                          ? Bc.outgoingText.withValues(alpha: 0.72)
                          : quiet,
                    ),
                  ),
                  if (out) ...<Widget>[
                    const SizedBox(width: 4),
                    BcIcon(
                      name: message.state == MessageState.read ||
                              message.state == MessageState.delivered
                          ? BcIconName.doneAll
                          : BcIconName.done,
                      size: 13,
                      color: Bc.outgoingText.withValues(alpha: 0.78),
                    ),
                  ],
                  if (message.edited) ...<Widget>[
                    Text(
                      ' · modifié',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontStyle: FontStyle.italic,
                        color: quiet,
                      ),
                    ),
                  ],
                  if (selectionMode) ...<Widget>[
                    const SizedBox(width: 8),
                    BcIcon(
                      name: selected ? BcIconName.radioOn : BcIconName.radioOff,
                      size: 15,
                      color: selected ? Bc.blueSoft : quiet,
                    ),
                  ],
                ],
              ),
            ],
          ),
        );


  Widget _statusLine(BuildContext context, Color quiet) {
    if (!message.outgoing) return const SizedBox.shrink();
    final bool sending = message.progress != null && message.progress! < 1;
    if (!sending && message.state != MessageState.queued) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, right: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          BcIcon(
            name:
                message.state == MessageState.read ||
                    message.state == MessageState.delivered
                ? BcIconName.doneAll
                : message.state == MessageState.sent
                ? BcIconName.done
                : BcIconName.clock,
            size: 13,
            color: Bc.blueSoft,
            stroke: 1.7,
            filled: message.state == MessageState.read,
          ),
          const SizedBox(width: 4),
          Text(
            sending
                ? 'envoi ${(message.progress! * 100).round()} %'
                : message.state.label,
            style: TextStyle(fontSize: 11, color: Bc.blueSoft),
          ),
        ],
      ),
    );
  }

    Widget gesture() => SwipeToReply(
      onReply: onReply,
      child: GestureDetector(
        onTap: selectionMode ? onTap : onTap,
        onLongPress: onLongPress ?? () => _menu(context),
        child: bubbleWidget,
      ),
    );

    final CrossAxisAlignment align = out
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start;

    if (!message.safetyFlagged) {
      return Align(
        alignment: out ? Alignment.centerRight : Alignment.centerLeft,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: align,
          children: <Widget>[
            gesture(),
            _statusLine(context, Bc.muted),
            _reactionPills(context),
          ],
        ),
      );
    }
    return Align(
      alignment: out ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment:
            out ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: <Widget>[
          SafetyNotice(message: message),
          GestureDetector(
            onTap: selectionMode ? onTap : onTap,
            onLongPress: onLongPress ?? () => _menu(context),
            child: SafetyHidden(
              enabled: message.safetyLevel == SafetyLevel.hide,
              child: bubbleWidget,
            ),
          ),
          _statusLine(context, Bc.muted),
          _reactionPills(context),
        ],
      ),
    );
  }
}

class _Quoted extends StatelessWidget {
  const _Quoted({
    required this.message,
    required this.out,
    required this.deleted,
    this.onTap,
  });

  final ChatMessage message;
  final bool out;
  final bool deleted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Color tone = out ? Bc.outgoingText : Bc.incomingText;
    // Trait bleu fin à gauche, nom en bleu, extrait sur une seule ligne.
    final Color name = out ? Bc.outgoingText : Bc.blueSoft;
    final String text = deleted ? 'Message supprimé' : (message.replyText ?? '');
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: Bc.blue, width: 2)),
          color: Bc.blue.withValues(alpha: 0.07),
          borderRadius: const BorderRadius.only(
            topRight: Radius.circular(2),
            bottomRight: Radius.circular(2),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              message.replyName ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: name,
              ),
            ),
            Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontStyle: deleted ? FontStyle.italic : FontStyle.normal,
                color: tone.withValues(alpha: 0.8),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.message,
    required this.out,
    required this.text,
    required this.quiet,
    required this.sending,
    this.onInstallPack,
  });

  final ChatMessage message;
  final bool out;
  final Color text;
  final Color quiet;
  final bool sending;
  final VoidCallback? onInstallPack;

  @override
  Widget build(BuildContext context) {
    switch (message.kind) {
      case MessageKind.location:
        final List<String> coords = message.text.split(',');
        final double? lat = coords.length == 2
            ? double.tryParse(coords[0])
            : null;
        final double? lng = coords.length == 2
            ? double.tryParse(coords[1])
            : null;
        return Container(
          width: 220,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFFF3F6FC),
            border: Border.all(color: const Color(0xFFD9E2F0)),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  BcIcon(
                    name: BcIconName.pin,
                    size: 18,
                    color: Color(0xFF2E6BFF),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Position approximative',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF16213A),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                lat == null || lng == null
                    ? 'Position'
                    : '${lat.toStringAsFixed(3)}, ${lng.toStringAsFixed(3)}',
                style: const TextStyle(
                  fontSize: 11,
                  color: Color(0xFF6B7A90),
                ),
              ),
              if (lat != null && lng != null)
                TextButton(
                  onPressed: () => Comfort.openMap(lat, lng),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 30),
                  ),
                  child: const Text(
                    'Ouvrir dans Plans',
                    style: TextStyle(fontSize: 11.5),
                  ),
                ),
            ],
          ),
        );
      case MessageKind.photo:
        final bool exists =
            message.filePath != null && File(message.filePath!).existsSync();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (exists)
              GestureDetector(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => MediaViewerScreen(
                      paths: <String>[message.filePath!],
                      caption: message.text,
                    ),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.file(
                    File(message.filePath!),
                    width: 220,
                    fit: BoxFit.cover,
                    cacheWidth: 640,
                  ),
                ),
              )
            else
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  BcIcon(name: BcIconName.gallery, size: 18, color: text),
                  const SizedBox(width: 8),
                  Text('Photo', style: TextStyle(fontSize: 13.5, color: text)),
                ],
              ),
            if (sending) _Progress(value: message.progress!, text: text),
          ],
        );
      case MessageKind.file:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                BcIcon(name: BcIconName.file, size: 20, color: text),
                const SizedBox(width: 8),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        message.fileName ?? 'Fichier',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13.5, color: text),
                      ),
                      Text(
                        BcFormat.size(message.fileSize),
                        style: TextStyle(fontSize: 10.5, color: quiet),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (message.fileName?.endsWith('.bluechatstickers') == true &&
                onInstallPack != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: TextButton(
                  onPressed: onInstallPack,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    minimumSize: const Size(0, 32),
                  ),
                  child: Text(
                    'Installer ce paquet',
                    style: TextStyle(fontSize: 12, color: Bc.blueSoft),
                  ),
                ),
              ),
            if (sending) _Progress(value: message.progress!, text: text),
          ],
        );
      case MessageKind.audio:
        return _AudioContent(message: message, out: out);
      case MessageKind.sticker:
        return const SizedBox.shrink();
      case MessageKind.system:
        return Text(message.text, style: TextStyle(fontSize: 12, color: quiet));
      case MessageKind.text:
        return Text(
          message.text,
          style: TextStyle(fontSize: 14, height: 1.4, color: text),
        );
    }
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.value, required this.text});

  final double value;
  final Color text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: value,
              minHeight: 4,
              backgroundColor: text.withValues(alpha: 0.22),
              valueColor: AlwaysStoppedAnimation<Color>(text),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Envoi ${(value * 100).round()} %',
            style: TextStyle(fontSize: 10, color: text.withValues(alpha: 0.8)),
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
    final Color tone = out ? Bc.outgoingText : Bc.incomingText;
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
              color: tone.withValues(alpha: 0.16),
            ),
            alignment: Alignment.center,
            child: BcIcon(
              name: _playing ? BcIconName.pause : BcIconName.play,
              size: 15,
              color: tone,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          BcFormat.duration(widget.message.durationMs),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: tone,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          'note vocale',
          style: TextStyle(fontSize: 10.5, color: tone.withValues(alpha: 0.7)),
        ),
      ],
    );
  }
}

class _Quick extends StatelessWidget {
  const _Quick({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final BcIconName icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color tone = Bc.white;
    return Tooltip(
      message: label,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 46,
          height: 62,
          child: Center(
            child: BcIcon(name: icon, size: 21, color: tone),
          ),
        ),
      ),
    );
  }
}


/// Geste Telegram : glisser un message vers la droite pour y répondre.
class SwipeToReply extends StatefulWidget {
  const SwipeToReply({
    required this.child,
    required this.onReply,
    super.key,
  });

  final Widget child;
  final VoidCallback? onReply;

  /// Seuil de déclenchement, comme chez Telegram.
  static const double threshold = 50;

  @override
  State<SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<SwipeToReply> {
  double _dx = 0;

  bool _vibrated = false;

  void _end() {
    if (_dx >= SwipeToReply.threshold) widget.onReply?.call();
    _vibrated = false;
    setState(() => _dx = 0);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onReply == null) return widget.child;
    final double travel = _dx.clamp(0, 96);
    return GestureDetector(
      onHorizontalDragUpdate: (DragUpdateDetails d) {
        final double next = (_dx + d.delta.dx).clamp(0, 96);
        if (!_vibrated && next >= SwipeToReply.threshold) {
          _vibrated = true;
          BcHaptics.threshold();
        } else if (next < SwipeToReply.threshold) {
          _vibrated = false;
        }
        setState(() => _dx = next);
      },
      onHorizontalDragEnd: (_) => _end(),
      onHorizontalDragCancel: () => setState(() => _dx = 0),
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.centerLeft,
        children: <Widget>[
          if (travel > 12)
            Positioned(
              left: 6,
              child: Opacity(
                opacity: (travel / SwipeToReply.threshold).clamp(0, 1),
                child: Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Bc.blueWash,
                    border: Border.all(color: Bc.blueTint),
                  ),
                  child: BcIcon(
                    name: BcIconName.back,
                    size: 16,
                    color: Bc.blueSoft,
                  ),
                ),
              ),
            ),
          Transform.translate(offset: Offset(travel, 0), child: widget.child),
        ],
      ),
    );
  }
}
