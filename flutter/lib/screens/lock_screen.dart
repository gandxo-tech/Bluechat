import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';

/// Pavé numérique à 6 chiffres.
class PinPad extends StatefulWidget {
  const PinPad({
    required this.onCompleted,
    super.key,
    this.title,
    this.subtitle,
    this.error,
    this.onChange,
  });

  final ValueChanged<String> onCompleted;
  final String? title;
  final String? subtitle;
  final String? error;
  final ValueChanged<String>? onChange;

  @override
  State<PinPad> createState() => PinPadState();
}

class PinPadState extends State<PinPad> {
  final StringBuffer _code = StringBuffer();

  @override
  void didUpdateWidget(covariant PinPad oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.error != null && oldWidget.error != widget.error) {
      _code.clear();
      widget.onChange?.call('');
    }
  }

  void _press(String digit) {
    if (_code.length >= 6) return;
    HapticFeedback.selectionClick();
    setState(() => _code.write(digit));
    widget.onChange?.call(_code.toString());
    if (_code.length == 6) {
      widget.onCompleted(_code.toString());
    }
  }

  void _erase() {
    if (_code.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      final String next = _code.toString();
      _code
        ..clear()
        ..write(next.substring(0, next.length - 1));
    });
    widget.onChange?.call(_code.toString());
  }

  void clear() {
    _code.clear();
    if (mounted) setState(() {});
    widget.onChange?.call('');
  }

  @override
  Widget build(BuildContext context) {
    final int filled = _code.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (widget.title != null) BcTitle(widget.title!, size: 30),
        if (widget.subtitle != null) ...<Widget>[
          const SizedBox(height: 10),
          Text(
            widget.subtitle!,
            style: const TextStyle(fontSize: 13.5, color: Bc.muted, height: 1.5),
          ),
        ],
        const SizedBox(height: 26),
        Row(
          children: List<Widget>.generate(6, (int i) {
            final bool on = i < filled;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              margin: const EdgeInsets.only(right: 10),
              width: 13,
              height: 13,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: on ? Bc.white : Colors.transparent,
                border: Border.all(color: on ? Bc.white : Bc.line, width: 1.3),
              ),
            );
          }),
        ),
        SizedBox(
          height: 30,
          child: widget.error == null
              ? null
              : Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    widget.error!,
                    style: const TextStyle(fontSize: 12.5, color: Bc.red),
                  ),
                ),
        ),
        for (final List<String> row in <List<String>>[
          <String>['1', '2', '3'],
          <String>['4', '5', '6'],
          <String>['7', '8', '9'],
          <String>['', '0', 'del'],
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: <Widget>[
                for (final String key in row)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: key.isEmpty
                          ? const SizedBox(height: 62)
                          : _Key(
                              label: key,
                              onTap: key == 'del' ? _erase : () => _press(key),
                            ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 62,
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          backgroundColor: Bc.surface,
          foregroundColor: Bc.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: Bc.line),
          ),
        ),
        child: label == 'del'
            ? const BcIcon(name: BcIconName.back, size: 20, color: Bc.muted)
            : Text(
                label,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w600,
                ),
              ),
      ),
    );
  }
}

/// Écran de déverrouillage.
class LockScreen extends StatefulWidget {
  const LockScreen({
    required this.state,
    required this.onUnlocked,
    required this.onWiped,
    super.key,
  });

  final AppState state;
  final VoidCallback onUnlocked;
  final VoidCallback onWiped;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final GlobalKey<PinPadState> _pad = GlobalKey<PinPadState>();
  String? _error;
  bool _checking = false;

  Future<void> _submit(String code) async {
    if (_checking) return;
    setState(() => _checking = true);
    await Future<void>.delayed(const Duration(milliseconds: 90));
    final bool ok = widget.state.checkCode(code);
    if (!mounted) return;
    if (ok) {
      HapticFeedback.mediumImpact();
      widget.onUnlocked();
      return;
    }
    setState(() {
      _checking = false;
      _error = 'Code incorrect.';
    });
    _pad.currentState?.clear();
  }

  Future<void> _confirmWipe() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        backgroundColor: Bc.surface,
        title: const Text('Effacer les données ?', style: TextStyle(fontSize: 17)),
        content: const Text(
          'Le profil, les photos et les messages de ce téléphone seront supprimés. C\'est irréversible.',
          style: TextStyle(fontSize: 13.5, color: Bc.muted, height: 1.55),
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
    await widget.state.wipe();
    if (mounted) widget.onWiped();
  }

  @override
  Widget build(BuildContext context) {
    final String pseudo = widget.state.profile?.pseudo ?? '';

    return Scaffold(
      body: GridBackground(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 30, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const BcPastille(),
                    const SizedBox(width: 10),
                    const BcTitle('Bluechat', size: 22),
                    const Spacer(),
                    const BcIcon(name: BcIconName.lock, size: 18, color: Bc.muted),
                  ],
                ),
                const SizedBox(height: 28),
                if (pseudo.isNotEmpty)
                  Text(
                    pseudo.toUpperCase(),
                    style: const TextStyle(
                      fontSize: 11,
                      letterSpacing: 2,
                      fontWeight: FontWeight.w700,
                      color: Bc.blueSoft,
                    ),
                  ),
                const SizedBox(height: 10),
                PinPad(
                  key: _pad,
                  title: 'Entre ton code',
                  subtitle: 'Six chiffres pour ouvrir l\'application.',
                  error: _error,
                  onChange: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  onCompleted: _submit,
                ),
                const SizedBox(height: 16),
                Center(
                  child: TextButton(
                    onPressed: _confirmWipe,
                    child: const Text(
                      'Code oublié ? Effacer et recommencer',
                      style: TextStyle(fontSize: 12.5, color: Bc.muted),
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
}

/// Création du code, en deux temps (choix puis confirmation).
class CodeSetupScreen extends StatefulWidget {
  const CodeSetupScreen({required this.state, required this.onDone, super.key});

  final AppState state;
  final VoidCallback onDone;

  @override
  State<CodeSetupScreen> createState() => _CodeSetupScreenState();
}

class _CodeSetupScreenState extends State<CodeSetupScreen> {
  final GlobalKey<PinPadState> _pad = GlobalKey<PinPadState>();
  String? _first;
  String? _error;

  Future<void> _submit(String code) async {
    if (_first == null) {
      setState(() {
        _first = code;
        _error = null;
      });
      _pad.currentState?.clear();
      return;
    }
    if (_first != code) {
      setState(() => _error = 'Les deux codes diffèrent. Recommence.');
      _pad.currentState?.clear();
      return;
    }
    await widget.state.setCode(code);
    if (mounted) widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final bool confirm = _first != null;

    return Scaffold(
      body: GridBackground(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 26, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const BcPastille(),
                    const SizedBox(width: 10),
                    Text(
                      confirm ? 'CONFIRMATION' : 'CODE D\'ACCÈS',
                      style: const TextStyle(
                        fontSize: 10,
                        letterSpacing: 2,
                        fontWeight: FontWeight.w700,
                        color: Bc.muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 26),
                if (confirm)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => setState(() {
                        _first = null;
                        _error = null;
                        _pad.currentState?.clear();
                      }),
                      icon: const BcIcon(name: BcIconName.back, size: 16, color: Bc.muted),
                      label: const Text(
                        'Changer',
                        style: TextStyle(fontSize: 12.5, color: Bc.muted),
                      ),
                    ),
                  ),
                PinPad(
                  key: _pad,
                  title: confirm ? 'Répète ton code' : 'Choisis six chiffres',
                  subtitle: confirm
                      ? 'Un second passage pour éviter les fautes de frappe.'
                      : 'Il ouvrira l\'application. Il ne quitte pas ce téléphone.',
                  error: _error,
                  onChange: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  onCompleted: _submit,
                ),
                const SizedBox(height: 10),
                const Text(
                  'Le code est enregistré sous forme d\'empreinte : l\'app ne connaît pas les chiffres eux-mêmes.',
                  style: TextStyle(fontSize: 11.5, color: Bc.muted, height: 1.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
