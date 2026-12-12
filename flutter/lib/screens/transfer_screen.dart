import 'dart:async';

import 'package:flutter/material.dart';

import '../data/format.dart';
import '../data/transfer.dart';
import '../nearby/transfer_channel.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';

/// Transfert direct des données vers un autre téléphone.
class TransferScreen extends StatefulWidget {
  const TransferScreen({
    required this.state,
    required this.receiving,
    super.key,
  });

  final AppState state;
  final bool receiving;

  @override
  State<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends State<TransferScreen> {
  final TextEditingController _code = TextEditingController();
  TransferSession? _session;
  String? _error;
  String _receiveCode = '';
  bool _starting = false;
  TransferScope _scope = TransferScope.all;
  int _allSize = 0;
  int _discussionsSize = 0;

  @override
  void initState() {
    super.initState();
    _weigh();
    if (widget.receiving) {
      _receiveCode = TransferCode.generate();
    }
  }

  Future<void> _weigh() async {
    final int all = await widget.state.bundleWeight();
    final int text = await widget.state.bundleWeight(withMedia: false);
    if (!mounted) return;
    setState(() {
      _allSize = all;
      _discussionsSize = text;
    });
  }

  @override
  void dispose() {
    _session?.dispose();
    widget.state.resumeAfterTransfer();
    _code.dispose();
    super.dispose();
  }

  Future<bool> _access() async {
    if (widget.state.mesh.permissions.usable) return true;
    await widget.state.mesh.requestAccess();
    if (!mounted) return false;
    if (!widget.state.mesh.permissions.usable) {
      setState(() {
        _error =
            'Le Bluetooth est nécessaire. Autorise-le dans les réglages Android.';
      });
      return false;
    }
    return true;
  }

  Future<void> _startReceive() async {
    setState(() {
      _starting = true;
      _error = null;
    });
    if (!await _access()) {
      if (mounted) setState(() => _starting = false);
      return;
    }
    await widget.state.pauseForTransfer();
    if (!mounted) return;
    final TransferSession session = TransferSession(
      transport: widget.state.mesh.transport,
      receiving: true,
      code: _receiveCode,
      displayName: widget.state.displayName,
      buildBundle: (TransferScope scope) => widget.state.buildBundle(
        everything: scope == TransferScope.all,
        withMedia: scope == TransferScope.all,
      ),
      applyBundle: (Map<String, dynamic> bundle) =>
          widget.state.applyBundle(bundle, replace: false),
    );
    setState(() {
      _session = session;
      _starting = false;
    });
    session.addListener(_refresh);
    await session.start();
  }

  Future<void> _startSend() async {
    final String code = TransferCode.normalize(_code.text);
    if (!TransferCode.isValid(code)) {
      setState(() => _error = 'Saisis les 6 chiffres affichés sur l\'autre téléphone.');
      return;
    }
    setState(() {
      _starting = true;
      _error = null;
    });
    if (!await _access()) {
      if (mounted) setState(() => _starting = false);
      return;
    }
    await widget.state.pauseForTransfer();
    if (!mounted) return;
    final TransferSession session = TransferSession(
      transport: widget.state.mesh.transport,
      receiving: false,
      code: code,
      displayName: widget.state.displayName,
      buildBundle: (TransferScope scope) => widget.state.buildBundle(
        everything: scope == TransferScope.all,
        withMedia: scope == TransferScope.all,
      ),
      applyBundle: (Map<String, dynamic> bundle) =>
          widget.state.applyBundle(bundle, replace: false),
    );
    setState(() {
      _session = session;
      _starting = false;
    });
    session.addListener(_refresh);
    await session.selectScope(_scope);
    await session.start();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final TransferSession? session = _session;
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
                          widget.receiving
                              ? 'Recevoir un transfert'
                              : 'Envoyer mes données',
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
                    if (session == null && widget.receiving)
                      _receiveIntro()
                    else if (session == null)
                      _sendIntro()
                    else
                      _progress(session),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _receiveIntro() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Sur l\'autre téléphone, choisis « Envoyer mes données ». Il te demandera ce code.',
          style: TextStyle(fontSize: 13, color: Bc.muted, height: 1.5),
        ),
        const SizedBox(height: 22),
        BcCard(
          child: Column(
            children: <Widget>[
              Text(
                'Ton code',
                style: TextStyle(fontSize: 12, color: Bc.muted),
              ),
              const SizedBox(height: 8),
              Text(
                _receiveCode,
                style: TextStyle(
                  fontSize: 44,
                  letterSpacing: 10,
                  fontWeight: FontWeight.w800,
                  color: Bc.blue,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        BcBar(
          label: _starting ? 'Préparation…' : 'Afficher ce code et attendre',
          icon: BcIconName.play,
          onPressed: _starting ? null : _startReceive,
        ),
        const SizedBox(height: 10),
        Text(
          'Les deux téléphones doivent rester proches, Bluetooth allumé. '
          'Rien ne sort du téléphone.',
          style: TextStyle(fontSize: 11.5, color: Bc.muted, height: 1.45),
        ),
      ],
    );
  }

  Widget _sendIntro() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Choisis ce que tu envoies, puis saisis le code affiché sur l\'autre téléphone.',
          style: TextStyle(fontSize: 13, color: Bc.muted, height: 1.5),
        ),
        const SizedBox(height: 12),
        for (final TransferScope scope in TransferScope.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              onTap: () => setState(() => _scope = scope),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _scope == scope
                      ? Bc.blue.withValues(alpha: 0.1)
                      : Bc.surface,
                  border: Border.all(
                    color: _scope == scope ? Bc.blue : Bc.line,
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: <Widget>[
                    BcIcon(
                      name: _scope == scope
                          ? BcIconName.radioOn
                          : BcIconName.radioOff,
                      size: 20,
                      color: _scope == scope ? Bc.blueSoft : Bc.muted,
                      filled: _scope == scope,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            scope.label,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            scope.description,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Bc.muted,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      BcFormat.size(
                        scope == TransferScope.all
                            ? _allSize
                            : _discussionsSize,
                      ),
                      style: TextStyle(fontSize: 11.5, color: Bc.muted),
                    ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 12),
        TextField(
          controller: _code,
          keyboardType: TextInputType.number,
          maxLength: 6,
          onChanged: (String value) {
            final String clean = TransferCode.normalize(value);
            if (clean != value) {
              _code.value = TextEditingValue(
                text: clean,
                selection: TextSelection.collapsed(offset: clean.length),
              );
            }
          },
          decoration: const InputDecoration(
            labelText: 'Code à 6 chiffres',
            hintText: '000000',
            counterText: '',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        BcBar(
          label: _starting ? 'Connexion…' : 'Chercher le téléphone',
          icon: BcIconName.bluetooth,
          onPressed: _starting ? null : _startSend,
        ),
        const SizedBox(height: 10),
        Text(
          'Reste tout près de l\'autre téléphone. Si la connexion coupe, '
          'le transfert reprend tout seul.',
          style: TextStyle(fontSize: 11.5, color: Bc.muted, height: 1.45),
        ),
      ],
    );
  }

  Widget _progress(TransferSession session) {
    if (session.stage == TransferStage.done) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const SizedBox(height: 10),
          BcIcon(
            name: BcIconName.done,
            size: 36,
            color: Bc.blueSoft,
            filled: true,
          ),
          const SizedBox(height: 12),
          BcTitle(
            'Terminé. ${session.total} discussions, ${session.messages} messages.',
            size: 24,
          ),
          const SizedBox(height: 10),
          Text(
            'Tu peux ouvrir Bluechat et retrouver tes discussions.',
            style: TextStyle(fontSize: 12.5, color: Bc.muted, height: 1.45),
          ),
          const SizedBox(height: 18),
          BcBar(
            label: 'Ouvrir Bluechat',
            icon: BcIconName.send,
            onPressed: () =>
                Navigator.of(context).popUntil((Route<void> route) => route.isFirst),
          ),
        ],
      );
    }
    final int done = widget.receiving
        ? session.receivedConversations
        : session.sent;
    final int total = session.total;
    final double ratio = total == 0 ? 0 : (done / total).clamp(0, 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (widget.receiving) ...<Widget>[
          Text(
            'Code : ${_receiveCode}',
            style: TextStyle(
              fontSize: 15,
              letterSpacing: 3,
              fontWeight: FontWeight.w700,
              color: Bc.blue,
            ),
          ),
          const SizedBox(height: 10),
        ],
        Text(
          session.notice,
          style: const TextStyle(fontSize: 13.5, height: 1.45),
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: total == 0 ? null : ratio,
            minHeight: 8,
            backgroundColor: Bc.line,
            color: Bc.blue,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          total == 0
              ? 'Préparation du transfert…'
              : '$done sur $total discussions. '
                    '${(total - done).clamp(0, total)} restantes.',
          style: TextStyle(fontSize: 12, color: Bc.muted),
        ),
        const SizedBox(height: 14),
        Text(
          'Garde les deux téléphones proches et l\'écran allumé.',
          style: TextStyle(fontSize: 11.5, color: Bc.muted, height: 1.45),
        ),
      ],
    );
  }
}
