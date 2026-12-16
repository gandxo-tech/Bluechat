import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/format.dart';
import '../data/legal.dart';
import '../data/models.dart';
import '../data/veille.dart';
import '../data/photo.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';
import '../widgets/bc_avatar.dart';
import 'blocked_contacts_screen.dart';
import 'contacts_screen.dart';
import 'diagnostics_screen.dart';
import 'backup_screen.dart';
import 'legal_screen.dart';
import 'lock_screen.dart';
import 'relay_screen.dart';
import 'security_settings_screen.dart';
import 'stickers_settings_screen.dart';
import 'transfer_screen.dart';
import '../data/app_info.dart';
import 'veille_help_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    required this.state,
    super.key,
    this.embedded = false,
  });

  final AppState state;

  /// Vrai dans l'onglet Profil : pas de bouton retour.
  final bool embedded;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  AppState get _state => widget.state;

  @override
  void initState() {
    super.initState();
    _state.addListener(_onState);
    WidgetsBinding.instance.addPostFrameCallback((_) => _state.veille.refresh());
  }

  @override
  void dispose() {
    _state.removeListener(_onState);
    super.dispose();
  }

  void _onState() {
    if (mounted) setState(() {});
  }

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _editProfile() async {
    final Profile? current = _state.profile;
    if (current == null) return;
    final TextEditingController pseudo = TextEditingController(
      text: current.pseudo,
    );
    final TextEditingController bio = TextEditingController(text: current.bio);
    String? photo = current.photoPath;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheet) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                22,
                16,
                22,
                20 + MediaQuery.of(context).viewInsets.bottom,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        BcPastille(),
                        const SizedBox(width: 8),
                        Text(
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
                          tooltip: 'Fermer',
                          icon: BcIcon(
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
                          child: BcGhost(
                            label: 'Changer la photo',
                            icon: BcIconName.camera,
                            expand: true,
                            onPressed: () async {
                              try {
                                final String? path = await pickAndKeepPhoto(
                                  _state,
                                  ImageSource.gallery,
                                );
                                if (path != null) setSheet(() => photo = path);
                              } on Object {
                                _say('Photo impossible à lire.');
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: pseudo,
                      maxLength: 20,
                      onChanged: (_) => setSheet(() {}),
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
                        if (sheetContext.mounted)
                          Navigator.of(sheetContext).pop();
                        _say('Profil enregistré.');
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    pseudo.dispose();
    bio.dispose();
  }

  Future<void> _showNouveautes() async {
    const List<String> nouveautes = <String>[
      'Transférer un message et sélectionner plusieurs messages',
      'Messages épinglés et recherche dans les messages et les salons',
      'Albums de photos, appareil photo, médias et documents, notifications, messages qui disparaissent, position',
      'Relais entre téléphones : un message passe par un téléphone entre deux sans qu\'il puisse le lire',
    ];

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (BuildContext sheetContext) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  BcPastille(),
                  const SizedBox(width: 8),
                  Text(
                    'NOUVEAUTÉS',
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
                    tooltip: 'Fermer',
                    icon: BcIcon(
                      name: BcIconName.close,
                      size: 18,
                      color: Bc.muted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              for (final String item in nouveautes)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: BcIcon(
                          name: BcIconName.radioOn,
                          size: 15,
                          color: Bc.blueSoft,
                          filled: true,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          item,
                          style: const TextStyle(fontSize: 13, height: 1.45),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _changeCode() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(_state.hasCode ? 'Modifier le code' : 'Créer un code'),
        content: const Text(
          'Tu vas choisir six nouveaux chiffres. L\'ancien code ne marchera plus.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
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
        title: const Text('Retirer le code ?'),
        content: const Text(
          'L\'application s\'ouvrira sans code. Les données restent chiffrées sur le téléphone.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('Retirer', style: TextStyle(color: Bc.red)),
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
      _say('Sauvegarde créée (${BcFormat.size(entry.size)}).');
    } on Object {
      _say('Sauvegarde impossible : aucun message pour l\'instant.');
    }
    if (mounted) setState(() {});
  }

  Future<void> _restore(BackupEntry entry) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Restaurer ?'),
        content: Text(
          'La sauvegarde du ${BcFormat.day(entry.createdAt)} à ${BcFormat.time(entry.createdAt)} '
          'remplacera les données actuelles.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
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
        title: const Text('Effacer toutes les données ?'),
        content: const Text(
          'Profil, photo, code, contacts, salons et messages seront supprimés de ce téléphone. '
          'Cette action est irréversible.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('Tout effacer', style: TextStyle(color: Bc.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _state.wipe();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final Profile? profile = _state.profile;

    return Scaffold(
      backgroundColor: Bc.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: <Widget>[
                    if (!widget.embedded)
                      Semantics(
                        button: true,
                        label: 'Retour',
                        child: Tooltip(
                          message: 'Retour',
                          child: InkResponse(
                            onTap: () => Navigator.of(context).pop(),
                            radius: 24,
                            child: Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: Bc.surface,
                                shape: BoxShape.circle,
                                border: Border.all(color: Bc.line),
                                boxShadow: const <BoxShadow>[
                                  BoxShadow(
                                    color: Color(0x14000000),
                                    blurRadius: 6,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Center(
                                child: BcIcon(
                                  name: BcIconName.back,
                                  size: 18,
                                  color: Bc.blue,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (!widget.embedded) const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Réglages',
                        style: Bc.base.copyWith(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: Bc.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 30),
                  children: <Widget>[
                    const BcSectionTitle('Profil'),
                    const SizedBox(height: 8),
                    if (profile != null)
                      InkWell(
                        onTap: _editProfile,
                        borderRadius: BorderRadius.circular(16),
                        child: BcCard(
                          child: Row(
                            children: <Widget>[
                              BcAvatar(
                                pseudo: profile.pseudo.isEmpty
                                    ? '?'
                                    : profile.pseudo.substring(0, 1),
                                photoPath: profile.photoPath,
                                size: 54,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      profile.pseudo,
                                      style: const TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      'Code du téléphone affiché',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Bc.muted,
                                        height: 1.4,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              BcIcon(
                                name: BcIconName.chevronRight,
                                size: 18,
                                color: Bc.muted,
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 20),
                    const BcSectionTitle('Apparence'),
                    const SizedBox(height: 10),
                    BcCard(
                      child: Column(
                        children: <Widget>[
                          for (final BcThemeMode mode in BcThemeMode.values)
                            _ChoiceRow(
                              icon: switch (mode) {
                                BcThemeMode.light => BcIconName.sun,
                                BcThemeMode.dark => BcIconName.moon,
                                BcThemeMode.system => BcIconName.gear,
                              },
                              label: mode.label,
                              selected: _state.themeMode == mode,
                              onTap: () async {
                                await _state.setThemeMode(mode);
                                if (mounted) setState(() {});
                              },
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    const BcSectionTitle('Taille du texte'),
                    const SizedBox(height: 10),
                    BcCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              for (final BcTextSize size in BcTextSize.values)
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: _SizeChip(
                                      label: size.label,
                                      selected: _state.textSize == size,
                                      onTap: () async {
                                        await _state.setTextSize(size);
                                        if (mounted) setState(() {});
                                      },
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Aperçu : un message écrit avec cette taille.',
                            style: TextStyle(fontSize: 13.5, color: Bc.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    const BcSectionTitle('Notifications'),
                    const SizedBox(height: 10),
                    BcCard(
                      child: Column(
                        children: <Widget>[
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            value: _state.haptics,
                            onChanged: (bool value) async {
                              await _state.setHaptics(value);
                              if (mounted) setState(() {});
                            },
                            title: const Text(
                              'Vibrer',
                              style: TextStyle(fontSize: 13.5),
                            ),
                            subtitle: Text(
                              'Vibration courte à l\'envoi, plus marquée au glisser pour répondre.',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Bc.muted,
                                height: 1.4,
                              ),
                            ),
                          ),
                          Divider(height: 1, color: Bc.line),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            value: _state.notifications,
                            onChanged: (bool value) async {
                              await _state.setNotifications(value);
                              if (mounted) setState(() {});
                            },
                            title: const Text(
                              'Notifications Bluechat',
                              style: TextStyle(fontSize: 13.5),
                            ),
                            subtitle: Text(
                              'Coupe les notifications de messages sans couper la veille.',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Bc.muted,
                                height: 1.4,
                              ),
                            ),
                          ),
                          Divider(height: 1, color: Bc.line),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            value: _state.notifyPreview,
                            onChanged: (bool value) async {
                              await _state.setNotifyPreview(value);
                              if (mounted) setState(() {});
                            },
                            title: const Text(
                              'Aperçu du texte',
                              style: TextStyle(fontSize: 13.5),
                            ),
                            subtitle: Text(
                              _state.notifyPreview
                                  ? 'Le texte du message s\'affiche dans la notification.'
                                  : 'La notification dit seulement « Nouveau message ».',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Bc.muted,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    const BcSectionTitle('Portée'),
                    const SizedBox(height: 10),
                    BcCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            value: _state.veille.receiving,
                            onChanged: (bool value) async {
                              await _state.veille.setReceiving(value);
                              if (value && !_state.veille.notifications) {
                                await _state.veille.askNotifications();
                              }
                              if (mounted) setState(() {});
                            },
                            title: const Text(
                              'Recevoir app fermée',
                              style: TextStyle(fontSize: 13.5),
                            ),
                            subtitle: Text(
                              'Bluechat reste à l\'écoute quand tu fermes l\'app.\n'
                              'Ça utilise un peu de batterie. Rien ne passe par internet.',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Bc.muted,
                                height: 1.45,
                              ),
                            ),
                          ),
                          const Divider(height: 18),
                          Text(
                            'Android affiche une notification permanente, sans son.',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Bc.muted,
                              height: 1.45,
                            ),
                          ),
                          const SizedBox(height: 8),
                          for (final VeilleLevel level in VeilleLevel.values)
                            _VeilleChoice(
                              level: level,
                              selected: _state.veille.level == level,
                              onTap: () async {
                                await _state.veille.setLevel(level);
                                if (level != VeilleLevel.off &&
                                    !_state.veille.notifications) {
                                  await _state.veille.askNotifications();
                                }
                                if (mounted) setState(() {});
                              },
                            ),
                          const Divider(height: 20),
                          Row(
                            children: <Widget>[
                              BcIcon(
                                name: _state.veille.state == VeilleRunState.running
                                    ? BcIconName.bluetooth
                                    : BcIconName.bellOff,
                                size: 18,
                                color: _state.veille.state == VeilleRunState.running
                                    ? Bc.blueSoft
                                    : Bc.muted,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _state.veille.state.label,
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                              BcPill(
                                label: '${_state.veille.battery} %',
                                active: _state.veille.charging,
                              ),
                            ],
                          ),
                          if (_state.veille.state == VeilleRunState.paused)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                'Reprise seule à ${_state.veille.pauseLabel}.',
                                style: TextStyle(fontSize: 11.5, color: Bc.muted),
                              ),
                            ),
                          if (_state.veille.state == VeilleRunState.lowBattery)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                'La veille reprend dès que le téléphone est branché.',
                                style: TextStyle(fontSize: 11.5, color: Bc.muted),
                              ),
                            ),
                          if (_state.veille.state == VeilleRunState.off)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                'Plus de messages jusqu\'à la réouverture de l\'app.',
                                style: TextStyle(fontSize: 11.5, color: Bc.red),
                              ),
                            ),
                          const SizedBox(height: 10),
                          if (_state.veille.state == VeilleRunState.paused)
                            BcGhost(
                              label: 'Reprendre maintenant',
                              icon: BcIconName.play,
                              expand: true,
                              onPressed: () async {
                                await _state.veille.resume();
                                if (mounted) setState(() {});
                              },
                            )
                          else
                            Row(
                              children: <Widget>[
                                for (final MapEntry<String, Duration?> item
                                    in <String, Duration?>{
                                      '1 h': const Duration(hours: 1),
                                      '8 h': const Duration(hours: 8),
                                      'Demain': null,
                                    }.entries)
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: BcGhost(
                                        label: item.key,
                                        expand: true,
                                        onPressed: () async {
                                          await _state.veille.pause(item.value);
                                          if (mounted) setState(() {});
                                        },
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          const SizedBox(height: 8),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            value: _state.veille.boot,
                            onChanged: (bool value) async {
                              await _state.veille.setBoot(value);
                              if (mounted) setState(() {});
                            },
                            title: const Text(
                              'Reprendre au redémarrage',
                              style: TextStyle(fontSize: 13),
                            ),
                            subtitle: Text(
                              _state.veille.boot
                                  ? 'La veille se relance après un redémarrage du téléphone.'
                                  : 'Après un redémarrage, la veille attend l\'ouverture de l\'app.',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Bc.muted,
                                height: 1.4,
                              ),
                            ),
                          ),
                          if (!_state.veille.notifications) ...<Widget>[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Bc.blue.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    'Android a besoin de la permission de notification pour afficher la veille. Sans elle, la veille ne peut pas rester active.',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: Bc.muted,
                                      height: 1.45,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  BcGhost(
                                    label: 'Autoriser les notifications',
                                    icon: BcIconName.bell,
                                    expand: true,
                                    onPressed: () async {
                                      await _state.veille.askNotifications();
                                      if (mounted) setState(() {});
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 8),
                          BcGhost(
                            label: 'Si Bluechat s\'arrête tout seul',
                            icon: BcIconName.info,
                            expand: true,
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (BuildContext context) =>
                                    VeilleHelpScreen(state: _state),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          _LegalRow(
                            label: 'Diagnostic',
                            icon: BcIconName.gear,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (BuildContext context) =>
                                    DiagnosticsScreen(state: _state),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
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
                    const SizedBox(height: 20),
                    const BcSectionTitle('Confidentialité'),
                    const SizedBox(height: 10),
                    BcCard(
                      child: InkWell(
                        onTap: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (BuildContext context) =>
                                  BlockedContactsScreen(state: _state),
                            ),
                          );
                          if (mounted) setState(() {});
                        },
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 56),
                          child: Row(
                            children: <Widget>[
                              BcIcon(
                                name: BcIconName.userX,
                                size: 20,
                                color: Bc.muted,
                              ),
                              const SizedBox(width: 12),
                              const Expanded(
                                child: Text(
                                  'Contacts bloqués',
                                  style: TextStyle(fontSize: 14),
                                ),
                              ),
                              Text(
                                '${_state.blockedContacts.length}',
                                style: TextStyle(fontSize: 13, color: Bc.muted),
                              ),
                              const SizedBox(width: 6),
                              BcIcon(
                                name: BcIconName.back,
                                size: 16,
                                color: Bc.muted,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    const BcSectionTitle('Bluetooth'),
                    const SizedBox(height: 10),
                    BcCard(
                      child: Column(
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              BcPastille(
                                size: 7,
                                color: _state.mesh.anyConnected
                                    ? Bc.blue
                                    : Bc.muted,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _state.mesh.status.label,
                                  style: const TextStyle(fontSize: 13.5),
                                ),
                              ),
                              BcPill(
                                label:
                                    '${_state.mesh.endpoints.length} À PORTÉE',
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
                            label: 'Portée et relais',
                            icon: BcIconName.bluetooth,
                            expand: true,
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (BuildContext context) =>
                                    RelayScreen(state: _state),
                              ),
                            ),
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
                          const SizedBox(height: 8),
                          Text(
                            'Il sert quand quelque chose ne marche pas : il montre ce que le Bluetooth a fait, étape par étape.',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Bc.muted,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    const BcSectionTitle('Code d\'accès'),
                    const SizedBox(height: 10),
                    BcCard(
                      child: Column(
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              BcIcon(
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
                    const SizedBox(height: 20),
                    const BcSectionTitle('Sécurité'),
                    const SizedBox(height: 10),
                    BcCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Le filtre regarde seulement les messages reçus. '
                            'Tu choisis pour les liens, les textes et le '
                            'comportement : rien, avertir, masquer ou bloquer.',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Bc.muted,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 10),
                          BcGhost(
                            label: 'Ouvrir la sécurité',
                            icon: BcIconName.shield,
                            expand: true,
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (BuildContext context) =>
                                    SecuritySettingsScreen(state: _state),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    const BcSectionTitle('Autocollants'),
                    const SizedBox(height: 10),
                    BcCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Les paquets s\'ouvrent dans le clavier, à côté des '
                            'émojis. Tu peux en créer un avec tes photos et le '
                            'partager par Bluetooth.',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Bc.muted,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 10),
                          BcGhost(
                            label: 'Gérer les paquets',
                            icon: BcIconName.mix,
                            expand: true,
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (BuildContext context) =>
                                    StickersSettingsScreen(state: _state),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    const BcSectionTitle('Sauvegarde'),
                    const SizedBox(height: 10),
                    BcCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Deux façons de garder tes données : les envoyer '
                            'directement à un autre téléphone, ou créer un fichier '
                            'protégé par un mot de passe. Rien ne passe par internet.',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Bc.muted,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 12),
                          BcGhost(
                            label: 'Envoyer mes données sur un autre téléphone',
                            icon: BcIconName.send,
                            expand: true,
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (BuildContext context) =>
                                    TransferScreen(
                                      state: _state,
                                      receiving: false,
                                    ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          BcGhost(
                            label: 'Recevoir un transfert',
                            icon: BcIconName.bluetooth,
                            expand: true,
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (BuildContext context) =>
                                    TransferScreen(
                                      state: _state,
                                      receiving: true,
                                    ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          BcGhost(
                            label: 'Créer un fichier de sauvegarde',
                            icon: BcIconName.lock,
                            expand: true,
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (BuildContext context) =>
                                    BackupScreen(
                                      state: _state,
                                      creating: true,
                                    ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          BcGhost(
                            label: 'Restaurer une sauvegarde',
                            icon: BcIconName.refresh,
                            expand: true,
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (BuildContext context) =>
                                    BackupScreen(
                                      state: _state,
                                      creating: false,
                                    ),
                              ),
                            ),
                          ),
                          const Divider(height: 24),
                          Text(
                            'Copies gardées sur ce téléphone.',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Bc.muted,
                            ),
                          ),
                          const SizedBox(height: 8),
                          BcGhost(
                            label: 'Créer une copie locale',
                            icon: BcIconName.save,
                            expand: true,
                            onPressed: _backup,
                          ),
                          if (_state.backups.isEmpty) ...<Widget>[
                            const SizedBox(height: 10),
                            Text(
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
                                            '${BcFormat.day(entry.createdAt)} à ${BcFormat.time(entry.createdAt)}',
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                            ),
                                          ),
                                          Text(
                                            BcFormat.size(entry.size),
                                            style: TextStyle(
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
                    const SizedBox(height: 20),
                    const BcSectionTitle('Données'),
                    const SizedBox(height: 10),
                    BcGhost(
                      label: 'Effacer toutes les données',
                      icon: BcIconName.trash,
                      danger: true,
                      expand: true,
                      onPressed: _wipe,
                    ),
                    const SizedBox(height: 22),
                    const BcSectionTitle('À propos'),
                    const SizedBox(height: 10),
                    BcCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          const Text(
                            'Bluechat',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Discussion de téléphone à téléphone, par Bluetooth. Aucun serveur, aucun compte, '
                            'aucune connexion internet. Les messages sont chiffrés de bout en bout.',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Bc.muted,
                              height: 1.55,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'La recherche reste sur l\'appareil : elle lit tes messages en mémoire et n\'envoie rien sur internet.',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Bc.muted,
                              height: 1.55,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Code du téléphone : ${_state.myFingerprint ?? 'pas encore créé'}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontFamily: 'monospace',
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Un code court qui identifie ce téléphone. S\'il est identique des deux côtés, c\'est bien le même contact.',
                            style: TextStyle(
                              fontSize: 11,
                              color: Bc.muted,
                              height: 1.45,
                            ),
                          ),
                          const SizedBox(height: 14),
                          _LegalRow(
                            label: conditionsTitle,
                            icon: BcIconName.doc,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const LegalScreen(),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          _LegalRow(
                            label: 'Nouveautés',
                            icon: BcIconName.info,
                            onTap: _showNouveautes,
                          ),
                          const SizedBox(height: 8),
                          _LegalRow(
                            label: privacyTitle,
                            icon: BcIconName.shield,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    const LegalScreen(startOnPrivacy: true),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _state.termsAcceptedAt == null
                                ? 'Conditions pas encore acceptées.'
                                : 'Conditions acceptées le ${BcFormat.day(_state.termsAcceptedAt!)}.',
                            style: TextStyle(fontSize: 10.5, color: Bc.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      appVersionLine,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Bc.muted,
                      ),
                    ),
                    const SizedBox(height: 26),
                  ],
                ),
              ),
            ],
          ),
        ),
    );
  }
}

class _VeilleChoice extends StatelessWidget {
  const _VeilleChoice({
    required this.level,
    required this.selected,
    required this.onTap,
  });

  final VeilleLevel level;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (selected)
              BcIcon(name: BcIconName.check, size: 18, color: Bc.blueSoft),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          level.label,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                      Text(
                        level.cost,
                        style: TextStyle(
                          fontSize: 11,
                          color: selected ? Bc.blueSoft : Bc.muted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    level.description,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Bc.muted,
                      height: 1.4,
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

class _LegalRow extends StatelessWidget {
  const _LegalRow({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final BcIconName icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        alignment: Alignment.centerLeft,
      ),
      child: Row(
        children: <Widget>[
          BcIcon(name: icon, size: 17, color: Bc.blueSoft),
          const SizedBox(width: 10),
          Expanded(child: Text(label, style: const TextStyle(fontSize: 12.5))),
          BcIcon(name: BcIconName.back, size: 13, color: Bc.muted),
        ],
      ),
    );
  }
}

class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final BcIconName icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
        child: Row(
          children: <Widget>[
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Bc.blue.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                child: BcIcon(
                  name: icon,
                  size: 18,
                  color: Bc.blue,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  color: Bc.white,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
            if (selected)
              BcIcon(name: BcIconName.check, size: 18, color: Bc.blueSoft),
          ],
        ),
      ),
    );
  }
}

class _SizeChip extends StatelessWidget {
  const _SizeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? Bc.blue : Bc.surfaceSoft,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: selected ? Bc.blue : Bc.line),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: selected ? Bc.outgoingText : Bc.white,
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
    BcVisibility.visible: 'Ton pseudo apparaît dans les invitations, les listes de membres et les messages.',
    BcVisibility.invisible: 'Tu apparais partout comme « Contact Bluechat ».',
    BcVisibility.anonymous:
        'Tu apparais comme « Anonyme » suivi de quatre caractères de ta clé.',
  };

  BcIconName get _icon => switch (option) {
    BcVisibility.visible => BcIconName.eye,
    BcVisibility.invisible => BcIconName.eyeOff,
    BcVisibility.anonymous => BcIconName.mask,
  };

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? Bc.blue.withValues(alpha: 0.08) : Bc.surface,
      borderRadius: BorderRadius.circular(Bc.radius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Bc.radius),
        child: Container(
          padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Bc.radius),
            border: Border.all(color: selected ? Bc.blue : Bc.line),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              BcIcon(
                name: _icon,
                size: 20,
                color: selected ? Bc.blueSoft : Bc.muted,
                filled: selected,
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
                        color: Bc.white,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _help[option] ?? '',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Bc.muted,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (selected)
                BcIcon(name: BcIconName.check, size: 18, color: Bc.blueSoft),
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
        16,
        22,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                BcPastille(),
                const SizedBox(width: 8),
                Text(
                  _first == null ? 'NOUVEAU CODE' : 'CONFIRMATION',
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
                  icon: BcIcon(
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
