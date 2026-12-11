import 'package:flutter/material.dart';

import '../data/legal.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';

/// Les deux pages légales, lues depuis le stockage local du téléphone.
class LegalScreen extends StatefulWidget {
  const LegalScreen({super.key, this.startOnPrivacy = false});

  final bool startOnPrivacy;

  @override
  State<LegalScreen> createState() => _LegalScreenState();
}

class _LegalScreenState extends State<LegalScreen> {
  final LegalStore _store = const LegalStore();
  late bool _privacy;

  String? _terms;
  String? _rules;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _privacy = widget.startOnPrivacy;
    _load();
  }

  Future<void> _load() async {
    try {
      final String terms = await _store.readTerms();
      final String privacy = await _store.readPrivacy();
      if (!mounted) return;
      setState(() {
        _terms = terms;
        _rules = privacy;
      });
    } on Object {
      if (!mounted) return;
      setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final String? text = _privacy ? _rules : _terms;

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
                    const Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: BcTitle('Documents', size: 24),
                      ),
                    ),
                    const BcPastille(),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 8),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: _Tab(
                        label: "Conditions d'utilisation",
                        active: !_privacy,
                        onTap: () => setState(() => _privacy = false),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _Tab(
                        label: 'Confidentialité',
                        active: _privacy,
                        onTap: () => setState(() => _privacy = true),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _failed
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(28),
                          child: Text(
                            'Les pages ne se chargent pas. Ferme et rouvre l\'application.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, color: Bc.muted),
                          ),
                        ),
                      )
                    : text == null
                    ? const Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
                        children: <Widget>[
                          Text(
                            _privacy ? privacyTitle : conditionsTitle,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            legalVersion,
                            style: TextStyle(fontSize: 11, color: Bc.muted),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            text,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.62,
                              color: Bc.white,
                            ),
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

class _Tab extends StatelessWidget {
  const _Tab({required this.label, required this.active, required this.onTap});

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? Bc.blue.withValues(alpha: 0.16) : Bc.surface,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: active ? Bc.blue : Bc.line),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: active ? Bc.blueSoft : Bc.muted,
          ),
        ),
      ),
    );
  }
}
