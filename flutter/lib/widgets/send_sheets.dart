import 'dart:io';

import 'package:flutter/material.dart';
import 'package:record/record.dart';

import '../data/attachments.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';

/// Aperçu avant envoi d'une photo ou d'un fichier.
Future<void> showAttachmentPreview(
  BuildContext context,
  AppState state,
  PickedAttachment attachment, {
  String? contactId,
  String? roomId,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Bc.bg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (BuildContext sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                const BcPastille(),
                const SizedBox(width: 8),
                Text(
                  attachment.kind == MessageKind.photo ? 'APERÇU DE LA PHOTO' : 'APERÇU DU FICHIER',
                  style: TextStyle(
                    fontSize: 10.5,
                    letterSpacing: 1.8,
                    fontWeight: FontWeight.w700,
                    color: Bc.muted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (attachment.kind == MessageKind.photo && File(attachment.path).existsSync())
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.file(
                  File(attachment.path),
                  height: 220,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  cacheWidth: 900,
                ),
              )
            else
              BcCard(
                child: Row(
                  children: <Widget>[
                    BcIcon(name: BcIconName.file, size: 22, color: Bc.blueSoft),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            attachment.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13.5),
                          ),
                          Text(
                            '${(attachment.size / 1024).toStringAsFixed(0)} Ko',
                            style: TextStyle(fontSize: 11, color: Bc.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Text(
              'Envoi par morceaux par Bluetooth. Le message n\'apparaît chez l\'autre qu\'une fois le transfert terminé.',
              style: TextStyle(fontSize: 11.5, color: Bc.muted, height: 1.5),
            ),
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                Expanded(
                  child: BcGhost(
                    label: 'Annuler',
                    expand: true,
                    onPressed: () => Navigator.of(sheet).pop(),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: BcBar(
                    label: 'Envoyer',
                    icon: BcIconName.send,
                    onPressed: () async {
                      Navigator.of(sheet).pop();
                      await state.sendAttachment(
                        path: attachment.path,
                        name: attachment.name,
                        size: attachment.size,
                        kind: attachment.kind,
                        contactId: contactId,
                        roomId: roomId,
                      );
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

/// Enregistrement d'une note vocale, avec minuteur.
Future<void> showVoiceRecorder(
  BuildContext context,
  AppState state, {
  String? contactId,
  String? roomId,
}) async {
  final String dir = await state.store.attachmentsDir();
  final String path = '$dir/note-${DateTime.now().millisecondsSinceEpoch}.m4a';
  final AudioRecorder recorder = AudioRecorder();
  bool denied = false;
  try {
    if (!await recorder.hasPermission()) {
      denied = true;
    } else {
      await recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 32000,
          sampleRate: 22050,
          numChannels: 1,
        ),
        path: path,
      );
    }
  } on Object {
    denied = true;
  }

  if (!context.mounted) {
    await recorder.dispose();
    return;
  }

  if (denied) {
    await recorder.dispose();
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            'Micro non autorisé. Autorise le micro dans les réglages Android, puis réessaie.',
          ),
        ),
      );
    return;
  }

  await showModalBottomSheet<void>(
    context: context,
    isDismissible: false,
    enableDrag: false,
    backgroundColor: Bc.bg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (BuildContext sheet) => _VoiceSheet(
      recorder: recorder,
      path: path,
      state: state,
      contactId: contactId,
      roomId: roomId,
    ),
  );
}

class _VoiceSheet extends StatefulWidget {
  const _VoiceSheet({
    required this.recorder,
    required this.path,
    required this.state,
    this.contactId,
    this.roomId,
  });

  final AudioRecorder recorder;
  final String path;
  final AppState state;
  final String? contactId;
  final String? roomId;

  @override
  State<_VoiceSheet> createState() => _VoiceSheetState();
}

class _VoiceSheetState extends State<_VoiceSheet> {
  int _seconds = 0;
  bool _stopped = false;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _tick();
  }

  Future<void> _tick() async {
    while (!_stopped && mounted) {
      await Future<void>.delayed(const Duration(seconds: 1));
      if (!mounted || _stopped) return;
      setState(() => _seconds += 1);
      if (_seconds >= 120) await _stop();
    }
  }

  Future<void> _stop() async {
    if (_stopped) return;
    _stopped = true;
    await widget.recorder.stop();
    if (mounted) setState(() {});
  }

  Future<void> _cancel() async {
    if (!_stopped) {
      _stopped = true;
      await widget.recorder.stop();
    }
    await widget.recorder.dispose();
    final File file = File(widget.path);
    if (await file.exists()) await file.delete();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _send() async {
    if (_sending) return;
    setState(() => _sending = true);
    if (!_stopped) await _stop();
    await widget.recorder.dispose();
    final File file = File(widget.path);
    final int size = await file.exists() ? await file.length() : 0;
    if (size > 0) {
      await widget.state.sendAttachment(
        path: widget.path,
        name: 'note-vocale.m4a',
        size: size,
        kind: MessageKind.audio,
        durationMs: _seconds * 1000,
        contactId: widget.contactId,
        roomId: widget.roomId,
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _stopped = true;
    widget.recorder.dispose();
    super.dispose();
  }

  String get _clock {
    final int minutes = _seconds ~/ 60;
    final int seconds = _seconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                BcPastille(size: 7, color: _stopped ? Bc.muted : Bc.red),
                const SizedBox(width: 8),
                Text(
                  _stopped ? 'NOTE PRÊTE' : 'ENREGISTREMENT',
                  style: TextStyle(
                    fontSize: 10.5,
                    letterSpacing: 1.8,
                    fontWeight: FontWeight.w700,
                    color: Bc.muted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              _clock,
              style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              _stopped ? 'Durée maximale : 2 minutes.' : 'Touche « Arrêter » pour terminer.',
              style: TextStyle(fontSize: 12, color: Bc.muted),
            ),
            const SizedBox(height: 20),
            if (!_stopped)
              BcBar(
                label: 'Arrêter',
                icon: BcIconName.mic,
                onPressed: _stop,
              )
            else
              Row(
                children: <Widget>[
                  Expanded(
                    child: BcGhost(label: 'Jeter', danger: true, expand: true, onPressed: _cancel),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: BcBar(
                      label: 'Envoyer',
                      icon: BcIconName.send,
                      busy: _sending,
                      onPressed: _sending ? null : _send,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
