import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../data/photo.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';
import '../widgets/bc_avatar.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({
    required this.state,
    required this.onDone,
    required this.onBack,
    super.key,
  });

  final AppState state;
  final VoidCallback onDone;
  final VoidCallback onBack;

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final TextEditingController _pseudo = TextEditingController();
  final TextEditingController _bio = TextEditingController();
  String? _photoPath;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _pseudo.dispose();
    _bio.dispose();
    super.dispose();
  }

  bool get _canContinue => _pseudo.text.trim().isNotEmpty && !_saving;

  Future<void> _pick(ImageSource source) async {
    try {
      final String? path = await pickAndKeepPhoto(widget.state, source);
      if (path != null && mounted) {
        setState(() => _photoPath = path);
      }
    } on Object {
      if (!mounted) return;
      setState(() => _error = 'Photo impossible à lire. Réessaie.');
    }
  }

  Future<void> _submit() async {
    if (!_canContinue) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.state.createProfile(
        pseudo: _pseudo.text,
        bio: _bio.text,
        photoPath: _photoPath,
      );
      if (!mounted) return;
      widget.onDone();
    } on Object {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Enregistrement impossible. Vérifie l\'espace libre.';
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
                padding: const EdgeInsets.fromLTRB(14, 12, 22, 4),
                child: Row(
                  children: <Widget>[
                    TextButton(
                      onPressed: widget.onBack,
                      style: TextButton.styleFrom(
                        foregroundColor: Bc.muted,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: const Row(
                        children: <Widget>[
                          BcIcon(name: BcIconName.back, size: 18, color: Bc.muted),
                          SizedBox(width: 6),
                          Text('Retour', style: TextStyle(fontSize: 13)),
                        ],
                      ),
                    ),
                    const Spacer(),
                    const BcPastille(),
                    const SizedBox(width: 8),
                    const Text(
                      'INSCRIPTION',
                      style: TextStyle(
                        fontSize: 10,
                        letterSpacing: 2,
                        fontWeight: FontWeight.w700,
                        color: Bc.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(22, 10, 22, 24),
                  children: <Widget>[
                    const BcTitle('Ton profil', size: 32),
                    const SizedBox(height: 8),
                    const Text(
                      'Tout reste sur ce téléphone. Aucun compte, aucun email.',
                      style: TextStyle(fontSize: 13.5, color: Bc.muted, height: 1.5),
                    ),
                    const SizedBox(height: 24),
                    Center(
                      child: Column(
                        children: <Widget>[
                          BcAvatar(
                            pseudo: _pseudo.text,
                            photoPath: _photoPath,
                            size: 96,
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              BcGhost(
                                label: 'Appareil photo',
                                icon: BcIconName.camera,
                                onPressed: () => _pick(ImageSource.camera),
                              ),
                              const SizedBox(width: 8),
                              BcGhost(
                                label: 'Galerie',
                                icon: BcIconName.gallery,
                                onPressed: () => _pick(ImageSource.gallery),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'La photo est facultative.',
                            style: TextStyle(fontSize: 11.5, color: Bc.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 26),
                    const BcSectionTitle('Pseudo'),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _pseudo,
                      maxLength: 20,
                      textInputAction: TextInputAction.next,
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.deny(RegExp(r'[\n\r]')),
                      ],
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(fontSize: 15),
                      decoration: const InputDecoration(
                        hintText: 'Ex. Exaucé',
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: 18),
                    const BcSectionTitle('Bio courte'),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _bio,
                      maxLength: 140,
                      maxLines: 3,
                      style: const TextStyle(fontSize: 15),
                      decoration: const InputDecoration(
                        hintText: 'Une phrase. Ce que tu fabriques, par exemple.',
                        counterStyle: TextStyle(color: Bc.muted, fontSize: 11),
                      ),
                    ),
                    if (_error != null) ...<Widget>[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: const TextStyle(fontSize: 12.5, color: Bc.red),
                      ),
                    ],
                    const SizedBox(height: 20),
                    BcBar(
                      label: 'Continuer',
                      icon: BcIconName.check,
                      busy: _saving,
                      onPressed: _canContinue ? _submit : null,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Tu choisiras ensuite un code à 6 chiffres pour verrouiller l\'application.',
                      style: TextStyle(fontSize: 11.5, color: Bc.muted, height: 1.5),
                    ),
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
