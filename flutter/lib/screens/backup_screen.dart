import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../data/backup_file.dart';
import '../data/bundle.dart';
import '../data/format.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';

/// Créer ou restaurer un fichier de sauvegarde protégé par un mot de passe.
class BackupScreen extends StatefulWidget {
  const BackupScreen({
    required this.state,
    required this.creating,
    super.key,
  });

  final AppState state;
  final bool creating;

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  final TextEditingController _password = TextEditingController();
  final TextEditingController _confirm = TextEditingController();
  final TextEditingController _restorePassword = TextEditingController();

  Uint8List? _picked;
  String? _pickedName;
  BackupPreview? _preview;
  String? _error;
  String? _info;
  bool _busy = false;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    _restorePassword.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final String password = _password.text;
    if (password.length < 6) {
      setState(() => _error = 'Choisis un mot de passe d\'au moins 6 caractères.');
      return;
    }
    if (password != _confirm.text) {
      setState(() => _error = 'Les deux mots de passe ne sont pas identiques.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      final DateTime now = DateTime.now();
      final Uint8List bytes = await BcBackupFile.encrypt(
        await widget.state.buildBundle(includeIdentity: true),
        password,
      );
      final String name = BcBackupFile.fileName(now);
      final Uri? target = await FilePicker.saveFile(
        fileName: name,
        bytes: bytes,
        mimeType: 'application/octet-stream',
        dialogTitle: 'Enregistrer la sauvegarde Bluechat',
      );
      if (target == null) {
        setState(() {
          _busy = false;
          _info = 'Sauvegarde annulée. Rien n\'a été créé.';
        });
        return;
      }
      final String place = target.isScheme('file')
          ? target.path
          : target.toString();
      setState(() {
        _busy = false;
        _info =
            'Fichier enregistré : $name, ${BcFormat.size(bytes.length)}.\n'
            'Il est parti ici : $place';
      });
    } on Object {
      setState(() {
        _busy = false;
        _error = 'Le fichier n\'a pas pu être enregistré.';
      });
    }
  }

  Future<void> _pick() async {
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
      _preview = null;
    });
    try {
      final PlatformFile? file = await FilePicker.pickFile(
        dialogTitle: 'Choisir une sauvegarde Bluechat',
        type: FileType.any,
      );
      if (file == null) {
        setState(() => _busy = false);
        return;
      }
      final Uint8List bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        setState(() {
          _busy = false;
          _error = 'Fichier abîmé ou vide. Rien n\'a été touché.';
        });
        return;
      }
      setState(() {
        _busy = false;
        _picked = bytes;
        _pickedName = file.name;
      });
      if (!mounted) return;
    } on Object {
      setState(() {
        _busy = false;
        _error = 'Fichier illisible. Rien n\'a été touché.';
      });
    }
  }

  Future<void> _inspect() async {
    final Uint8List? bytes = _picked;
    if (bytes == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final BackupPreview preview = await BcBackupFile.inspect(
        bytes,
        _restorePassword.text,
      );
      setState(() {
        _busy = false;
        _preview = preview;
      });
    } on BackupException catch (error) {
      setState(() {
        _busy = false;
        _preview = null;
        _error = error.message;
      });
    } on Object {
      setState(() {
        _busy = false;
        _preview = null;
        _error = 'Fichier abîmé. Rien n\'a été touché.';
      });
    }
  }

  Future<void> _restore({required bool replace}) async {
    final Uint8List? bytes = _picked;
    if (bytes == null) return;
    // Une confirmation explicite : aucune donnée n'est écrasée avant elle.
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(replace ? 'Remplacer les données ?' : 'Fusionner ?'),
        content: Text(
          replace
              ? 'Les discussions actuellement sur ce téléphone seront remplacées '
                    'par celles de la sauvegarde.'
              : 'Les discussions de la sauvegarde seront ajoutées à celles déjà '
                    'présentes. Rien ne sera supprimé.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              replace ? 'Remplacer' : 'Fusionner',
              style: TextStyle(color: replace ? Bc.red : Bc.blue),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final Map<String, dynamic> bundle = await BcBackupFile.decrypt(
        bytes,
        _restorePassword.text,
      );
      await widget.state.applyBundle(bundle, replace: replace);
      final BundleSummary summary = BundleSummary.of(bundle);
      setState(() {
        _busy = false;
        _preview = null;
        _picked = null;
        _pickedName = null;
        _restorePassword.clear();
        _info =
            'Sauvegarde restaurée : ${summary.conversations} discussions, '
            '${summary.messages} messages.';
      });
    } on BackupException catch (error) {
      setState(() {
        _busy = false;
        _error = error.message;
      });
    } on Object {
      setState(() {
        _busy = false;
        _error = 'Restauration impossible. Rien n\'a été touché.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: GridBackground(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 6, 16, 4),
                child: Row(
                  children: <Widget>[
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: 'Retour',
                      icon: BcIcon(name: BcIconName.back, color: Bc.muted),
                    ),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: BcTitle(
                          widget.creating
                              ? 'Créer une sauvegarde'
                              : 'Restaurer une sauvegarde',
                          size: 22,
                        ),
                      ),
                    ),
                    const BcPastille(),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
                  children: <Widget>[
                    if (_error != null) ...<Widget>[
                      BcCard(
                        child: Text(
                          _error!,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Bc.red,
                            height: 1.45,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_info != null) ...<Widget>[
                      BcCard(
                        child: Text(
                          _info!,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Bc.muted,
                            height: 1.45,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (widget.creating) _createForm() else _restoreForm(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _createForm() {
    final int strength = BcBackupFile.strength(_password.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Le fichier sera enregistré où tu choisis. Il est chiffré par ton mot '
          'de passe : sans lui, personne ne peut le lire.',
          style: TextStyle(fontSize: 12.5, color: Bc.muted, height: 1.5),
        ),
        const SizedBox(height: 16),
        _PasswordField(controller: _password, onChanged: (_) => setState(() {})),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            for (int i = 0; i < 4; i++)
              Expanded(
                child: Container(
                  height: 5,
                  margin: const EdgeInsets.only(right: 4),
                  decoration: BoxDecoration(
                    color: i < strength ? _strengthColor(strength) : Bc.line,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            const SizedBox(width: 8),
            Text(
              BcBackupFile.strengthLabel(strength),
              style: TextStyle(fontSize: 11.5, color: Bc.muted),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _PasswordField(controller: _confirm, label: 'Répète le mot de passe'),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Bc.red.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Bc.red.withValues(alpha: 0.4)),
          ),
          child: Text(
            'Si tu perds ce mot de passe, personne ne pourra ouvrir ce fichier. '
            'Même pas nous.',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: Bc.red,
              height: 1.45,
            ),
          ),
        ),
        const SizedBox(height: 16),
        BcBar(
          label: _busy ? 'Création…' : 'Créer le fichier',
          icon: BcIconName.save,
          onPressed: _busy ? null : _create,
        ),
        const SizedBox(height: 10),
        Text(
          'Le fichier porte la date du jour. Il ne passe pas par internet.',
          style: TextStyle(fontSize: 11.5, color: Bc.muted, height: 1.45),
        ),
      ],
    );
  }

  Widget _restoreForm() {
    final BackupPreview? preview = _preview;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Choisis le fichier, puis son mot de passe. Tu verras ce qu\'il contient '
          'avant de changer quoi que ce soit.',
          style: TextStyle(fontSize: 12.5, color: Bc.muted, height: 1.5),
        ),
        const SizedBox(height: 16),
        BcGhost(
          label: _pickedName == null
              ? 'Choisir un fichier'
              : 'Fichier choisi : $_pickedName',
          icon: BcIconName.file,
          expand: true,
          onPressed: _busy ? null : _pick,
        ),
        const SizedBox(height: 12),
        _PasswordField(
          controller: _restorePassword,
          label: 'Mot de passe du fichier',
        ),
        const SizedBox(height: 12),
        BcBar(
          label: _busy ? 'Vérification…' : 'Voir l\'aperçu',
          icon: BcIconName.eye,
          onPressed: _busy || _picked == null ? null : _inspect,
        ),
        if (preview != null) ...<Widget>[
          const SizedBox(height: 16),
          BcCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Aperçu de la sauvegarde',
                  style: TextStyle(fontSize: 12, color: Bc.muted),
                ),
                const SizedBox(height: 6),
                Text(
                  '${preview.summary.conversations} discussions, '
                  '${preview.summary.messages} messages.',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (preview.createdAt != null) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    'Sauvegarde du ${BcFormat.day(preview.createdAt!)} '
                    'à ${BcFormat.time(preview.createdAt!)}.',
                    style: TextStyle(fontSize: 12, color: Bc.muted),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          BcGhost(
            label: 'Fusionner avec ce qui est déjà là',
            icon: BcIconName.plus,
            expand: true,
            onPressed: _busy ? null : () => _restore(replace: false),
          ),
          const SizedBox(height: 8),
          BcGhost(
            label: 'Remplacer les données actuelles',
            icon: BcIconName.trash,
            danger: true,
            expand: true,
            onPressed: _busy ? null : () => _restore(replace: true),
          ),
        ],
      ],
    );
  }

  Color _strengthColor(int score) {
    if (score <= 1) return Bc.red;
    if (score == 2) return const Color(0xFFE0A33A);
    return Bc.blueSoft;
  }
}

class _PasswordField extends StatelessWidget {
  const _PasswordField({
    required this.controller,
    this.label = 'Mot de passe',
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      obscureText: true,
      autocorrect: false,
      enableSuggestions: false,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
    );
  }
}
