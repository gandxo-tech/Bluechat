import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/models.dart';
import '../data/photo.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';
import '../widgets/bc_avatar.dart';
import 'contacts_screen.dart';
import 'diagnostics_screen.dart';
import 'lock_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({required this.state, super.key});

  final AppState state;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String? _notice;

  AppState get _state => widget.state;

  void _say(String message) {
    if (!mounted) return;
    setState(() => _notice = message);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _editProfile() async {
    final Profile? current = _state.profile;
    if (current == null) return;
    final TextEditingController pseudo =
        TextEditingController(text: current.pseudo);
    final TextEditingController bio = TextEditingController(text: current.bio);
    String? photo = current.photoPath;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Bc.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheet) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                22,
                18,
                22,
                22 + MediaQuery.of(context).viewInsets.bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const BcPastille(),
                      const SizedBox(width: 8),
                      const Text(
                        'MODIFIER LE PROFIL',
                        style: TextStyle(
                          fontSize: 10.5,
                          letterSpacing: 1.8,
                          fontWeight: FontWeight.w700,
                          color: Bc.muted,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const BcIcon(
                          name: BcIconName.close,
                          size: 18,
                          color: Bc.muted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      BcAvatar(
                        pseudo: pseudo.text,
                        photoPath: photo,
                        size: 64,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            BcGhost(
                              label: 'Changer la photo',
                              icon: BcIconName.camera,
                              onPressed: () async {
                                try {
                                  final String? path = await pickAndKeepPhoto(
                                    _state,
                                    ImageSource.gallery,
                                  );
                                  if (path != null) {
                                    setSheet(() => photo = path);
                                  }
                                } on Object {
                                  _say('Photo impossible à lire.');
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: pseudo,
                    maxLength: 20,
                    style: const TextStyle(fontSize: 15),
                    decoration: const InputDecoration(
                      hintText: 'Pseudo',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: bio,
                    maxLines: 3,
                    maxLength: 140,
                    style: const TextStyle(fontSize: 14),
                    decoration: const InputDecoration(hintText: 'Bio courte'),
                  ),
                  const SizedBox(height: 8),
                  BcBar(
                    label: 'Enregistrer',
                    icon: BcIconName.save,
                    onPressed: () async {
                      await _state.saveProfile(
                        current.copyWith(
                          pseudo: pseudo.text.trim().isEmpty
                              ? current.pseudo
                              : pseudo.text.trim(),
                          bio: bio.text.trim(),
                          photoPath: photo,
                        ),
                      );
                      if (sheetContext.mounted) Navigator.of(sheetContext).pop();
                      _say('Profil enregistré.');
                    },
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    pseudo.dispose();
    bio.dispose();
  }

  Future<void> _changeCode() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        backgroundColor: Bc.surface,
        title: Text(
          _state.hasCode ? 'Modifier le code' : 'Créer un code',
          style: const TextStyle(fontSize: 17),
        ),
        content: const Text(
          'Tu vas choisir six nouveaux chiffres. L\'ancien code ne marchera plus.',
          style: TextStyle(fontSize: 13.5, color: Bc.muted, height: 1.5),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler', style: TextStyle(color: Bc.muted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Continuer'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Bc.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (BuildContext context) => _NewCodeSheet(state: _state),
    );
    if (mounted) setState(() {});
  }

  Future<void> _removeCode() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        backgroundColor: Bc.surface,
        title: const Text('Retirer le code ?', style: TextStyle(fontSize: 17)),
        content: const Text(
          'L\'application s\'ouvrira sans code. Les données restent chiffrées sur le téléphone.',
          style: TextStyle(fontSize: 13.5, color: Bc.muted, height: 1.5),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler', style: TextStyle(color: Bc.muted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Retirer', style: TextStyle(color: Bc.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _state.removeCode();
    _say('Code retiré.');
    if (mounted) setState(() {});
  }

  Future<void> _backup() async {
    try {
      final BackupEntry entry = await _state.createBackup();
      _say('Sauvegarde créée (${_size(entry.size)}).');
    } on Object {
      _say('Sauvegarde impossible : aucun message pour l\'instant.');
    }
    if (mounted) setState(() {});
  }

  Future<void> _restore(BackupEntry entry) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        backgroundColor: Bc.surface,
        title: const Text('Restaurer ?', style: TextStyle(fontSize: 17)),
        content: Text(
          'La sauvegarde du ${_date(entry.createdAt)} remplacera les données actuelles.',
          style: const TextStyle(fontSize: 13.5, color: Bc.muted, height: 1.5),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler', style: TextStyle(color: Bc.muted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Restaurer'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _state.restoreBackup(entry);
      _say('Sauvegarde restaurée.');
    } on Object {
      _say('Restauration impossible : fichier illisible.');
    }
    if (mounted) setState(() {});
  }

  Future<void> _wipe() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        backgroundColor: Bc.surface,
        title: const Text('Effacer les données ?', style: TextStyle(fontSize: 17)),
        content: const Text(
          'Profil, photo, code et messages seront supprimés de ce téléphone. C\'est irréversible.',
          style: TextStyle(fontSize: 13.5, color: Bc.muted, height: 1.5),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler', style: TextStyle(color: Bc.muted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Effacer', style: TextStyle(color: Bc.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _state.wipe();
    if (mounted) Navigator.of(context).pop();
  }

  static String _date(DateTime value) {
    String two(int number) => number.toString().padLeft(2, '0');
    return '${two(value.day)}/${two(value.month)}/${value.year} à ${two(value.hour)}:${two(value.minute)}';
  }

  static String _size(int bytes) {
    if (bytes < 1024) return '$bytes o';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} Ko';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} Mo';
  }

  @override
  Widget build(BuildContext context) {
    final Profile? profile = _state.profile;

    return Scaffold(
      body: GridBackground(
        opacity: 0.04,
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 8, 20, 6),
                child: Row(
                  children: <Widget>[
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: 'Retour',
                      icon: const BcIcon(
                        name: BcIconName.back,
                        color: Bc.muted,
                      ),
                    ),
                    const BcTitle('Réglages', size: 24),
                    const Spacer(),
                    const BcPastille(),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
                  children: <Widget>[
                    if (profile != null)
                      BcCard(
                        child: Row(
                          children: <Widget>[
                            BcAvatar(
                              pseudo: profile.pseudo,
                              photoPath: profile.photoPath,
                              size: 56,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    profile.pseudo,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    profile.bio.isEmpty
                                        ? 'Pas encore de bio.'
                                        : profile.bio,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: Bc.muted,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            BcGhost(
                              label: 'Modifier',
                              icon: BcIconName.kid,
                              onPressed: _editProfile,
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 22),
                    const BcSectionTitle('Bluetooth'),
                    const SizedBox(height: 10),
                    BcCard(
                      child: Column(
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              BcPastille(size: 7, color: _state.mesh.anyConnected ? Bc.white : Bc.red),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _state.mesh.status.label,
                                  style: const TextStyle(fontSize: 13.5),
                                ),
                              ),
                              BcPill(
                                label: '${_state.mesh.endpoints.length} À PORTÉE',
                                active: _state.mesh.endpoints.isNotEmpty,
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          BcGhost(
                            label: 'Contacts à portée',
                            icon: BcIconName.bluetooth,
                            expand: true,
                            onPressed: () async {
                              await Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (BuildContext context) =>
                                      ContactsScreen(state: _state),
                                ),
                              );
                              if (mounted) setState(() {});
                            },
                          ),
                          const SizedBox(height: 8),
                          BcGhost(
                            label: 'Diagnostic Bluetooth',
                            icon: BcIconName.gear,
                            expand: true,
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (BuildContext context) =>
                                    DiagnosticsScreen(state: _state),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    const BcSectionTitle('Visibilité'),
                    const SizedBox(height: 10),
                    for (final BcVisibility option in BcVisibility.values)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _VisibilityRow(
                          option: option,
                          selected: _state.visibility == option,
                          onTap: () async {
                            await _state.setVisibility(option);
                            if (mounted) setState(() {});
                          },
                        ),
                      ),
                    const SizedBox(height: 6),
                    const Text(
                      'Ces réglages s\'appliqueront quand un contact sera à portée.',
                      style: TextStyle(fontSize: 11.5, color: Bc.muted, height: 1.5),
                    ),
                    const SizedBox(height: 22),
                    const BcSectionTitle('Code d\'accès'),
                    const SizedBox(height: 10),
                    BcCard(
                      child: Column(
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              const BcIcon(
                                name: BcIconName.lock,
                                size: 18,
                                color: Bc.blueSoft,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _state.hasCode
                                      ? 'Code à 6 chiffres actif'
                                      : 'Aucun code pour l\'instant',
                                  style: const TextStyle(fontSize: 13.5),
                                ),
                              ),
                              BcPill(
                                label: _state.hasCode ? 'ACTIF' : 'INACTIF',
                                active: _state.hasCode,
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: BcGhost(
                                  label: _state.hasCode
                                      ? 'Modifier le code'
                                      : 'Créer un code',
                                  icon: BcIconName.key,
                                  expand: true,
                                  onPressed: _changeCode,
                                ),
                              ),
                              if (_state.hasCode) ...<Widget>[
                                const SizedBox(width: 8),
                                BcGhost(
                                  label: 'Retirer',
                                  danger: true,
                                  onPressed: _removeCode,
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    const BcSectionTitle('Sauvegarde locale'),
                    const SizedBox(height: 10),
                    BcCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          const Text(
                            'Une copie chiffrée du fichier local. Rien ne sort du téléphone.',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Bc.muted,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 12),
                          BcGhost(
                            label: 'Créer une sauvegarde',
                            icon: BcIconName.save,
                            expand: true,
                            onPressed: _backup,
                          ),
                          if (_state.backups.isEmpty) ...<Widget>[
                            const SizedBox(height: 10),
                            const Text(
                              'Aucune sauvegarde pour l\'instant.',
                              style: TextStyle(fontSize: 11.5, color: Bc.muted),
                            ),
                          ] else
                            for (final BackupEntry entry in _state.backups)
                              Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          Text(
                                            _date(entry.createdAt),
                                            style: const TextStyle(fontSize: 12.5),
                                          ),
                                          Text(
                                            _size(entry.size),
                                            style: const TextStyle(
                                              fontSize: 11,
                                              color: Bc.muted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () => _restore(entry),
                                      child: const Text(
                                        'Restaurer',
                                        style: TextStyle(fontSize: 12.5),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    const BcSectionTitle('Effacer'),
                    const SizedBox(height: 10),
                    BcGhost(
                      label: 'Effacer toutes les données',
                      icon: BcIconName.trash,
                      danger: true,
                      expand: true,
                      onPressed: _wipe,
                    ),
                    const SizedBox(height: 24),
                    const Center(
                      child: Text(
                        'Bluechat 1.0  ·  tout reste sur l\'appareil',
                        style: TextStyle(fontSize: 10.5, color: Bc.muted),
                      ),
                    ),
                    if (_notice != null) const SizedBox(height: 6),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VisibilityRow extends StatelessWidget {
  const _VisibilityRow({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final BcVisibility option;
  final bool selected;
  final VoidCallback onTap;

  static const Map<BcVisibility, String> _help = <BcVisibility, String>{
    BcVisibility.visible:
        'Ton pseudo et ta photo s\'affichent quand un contact te trouve.',
    BcVisibility.invisible:
        'Ton appareil reste joignable, sans nom ni photo.',
    BcVisibility.anonymous:
        'Tu apparais comme un appareil sans nom, avec une seule pastille.',
  };

  BcIconName get _icon => switch (option) {
    BcVisibility.visible => BcIconName.eye,
    BcVisibility.invisible => BcIconName.eyeOff,
    BcVisibility.anonymous => BcIconName.mask,
  };

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? Bc.surfaceSoft : Bc.surface,
      borderRadius: BorderRadius.circular(Bc.radius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Bc.radius),
        child: Container(
          padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Bc.radius),
            border: Border.all(color: selected ? Bc.blueSoft : Bc.line),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              BcIcon(
                name: _icon,
                size: 20,
                color: selected ? Bc.blueSoft : Bc.muted,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      option.label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: selected ? Bc.white : Bc.white.withValues(alpha: 0.8),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _help[option] ?? '',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Bc.muted,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 16,
                height: 16,
                margin: const EdgeInsets.only(top: 2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? Bc.white : Bc.line,
                    width: 1.4,
                  ),
                ),
                child: selected
                    ? Center(
                        child: Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Bc.red,
                          ),
                        ),
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NewCodeSheet extends StatefulWidget {
  const _NewCodeSheet({required this.state});

  final AppState state;

  @override
  State<_NewCodeSheet> createState() => _NewCodeSheetState();
}

class _NewCodeSheetState extends State<_NewCodeSheet> {
  final GlobalKey<PinPadState> _pad = GlobalKey<PinPadState>();
  String? _first;
  String? _error;

  Future<void> _submit(String code) async {
    if (_first == null) {
      setState(() => _first = code);
      _pad.currentState?.clear();
      return;
    }
    if (_first != code) {
      setState(() => _error = 'Les deux codes diffèrent. Recommence.');
      _pad.currentState?.clear();
      return;
    }
    await widget.state.setCode(code);
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(const SnackBar(content: Text('Code enregistré.')));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        22,
        18,
        22,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                const BcPastille(),
                const SizedBox(width: 8),
                Text(
                  _first == null ? 'NOUVEAU CODE' : 'CONFIRMATION',
                  style: const TextStyle(
                    fontSize: 10.5,
                    letterSpacing: 1.8,
                    fontWeight: FontWeight.w700,
                    color: Bc.muted,
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const BcIcon(
                    name: BcIconName.close,
                    size: 18,
                    color: Bc.muted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            PinPad(
              key: _pad,
              title: _first == null ? 'Choisis six chiffres' : 'Répète le code',
              subtitle: 'Il ouvrira l\'application sur ce téléphone.',
              error: _error,
              onChange: (_) {
                if (_error != null) setState(() => _error = null);
              },
              onCompleted: _submit,
            ),
          ],
        ),
      ),
    );
  }
}
