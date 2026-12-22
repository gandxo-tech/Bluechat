import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_info.dart';
import '../data/diagnostic.dart';
import '../data/veille.dart';
import '../nearby/mesh.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';
import '../widgets/bc_avatar.dart';

/// L'état réel de l'app, en mots simples. Sert à tester à deux téléphones.
class DiagnosticsScreen extends StatefulWidget {
  const DiagnosticsScreen({required this.state, super.key});

  final AppState state;

  @override
  State<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class _DiagnosticsScreenState extends State<DiagnosticsScreen> {
  Map<String, dynamic> _status = <String, dynamic>{};

  AppState get _state => widget.state;
  MeshController get _mesh => _state.mesh;

  @override
  void initState() {
    super.initState();
    _mesh.addListener(_refresh);
    _state.veille.addListener(_refresh);
    _refresh();
    _state.veille.refresh();
  }

  @override
  void dispose() {
    _mesh.removeListener(_refresh);
    _state.veille.removeListener(_refresh);
    super.dispose();
  }

  Future<void> _refresh() async {
    final Map<String, dynamic> status = await _mesh.statusSnapshot();
    if (!mounted) return;
    setState(() => _status = status);
  }

  String get _shortCode {
    final String? code = _state.myContactId;
    if (code == null) return 'pas encore créé';
    return code.substring(0, 8).toUpperCase();
  }

  List<DiagnosticEndpoint> get _endpoints {
    final List<MeshEndpoint> list = _mesh.endpoints.values.toList()
      ..sort((MeshEndpoint a, MeshEndpoint b) => a.name.compareTo(b.name));
    return <DiagnosticEndpoint>[
      for (final MeshEndpoint endpoint in list)
        DiagnosticEndpoint(
          name: endpoint.contactName ?? endpoint.name,
          code: _state.shortCodeFor(endpoint.contactId) ?? 'inconnu',
          connected: endpoint.connected,
        ),
    ];
  }

  DiagnosticFacts get _facts => DiagnosticFacts(
    version: appVersion,
    name: _state.displayName,
    code: _shortCode,
    bluetooth: _status['bluetooth'] == true,
    nearbyAllowed: _mesh.permissions.usable,
    receiving: _state.veille.level != VeilleLevel.off,
    atRange: _mesh.endpoints.length,
    pending: _state.pendingSends,
    contacts: _state.contacts.length,
    relay: _state.relayActive ? 'actif' : _state.relayStateLabel,
    lastEvent: _mesh.events.isEmpty ? 'aucun' : _mesh.events.first,
    endpoints: _endpoints,
  );

  Future<void> _copyReport() async {
    await Clipboard.setData(ClipboardData(text: _facts.report()));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(const SnackBar(content: Text('Rapport copié')));
  }

  Future<void> _openDevice(MeshEndpoint endpoint) async {
    await showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (BuildContext sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    endpoint.contactName ?? endpoint.name,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Code ${_state.shortCodeFor(endpoint.contactId) ?? 'inconnu'}'
                    ' · ${endpoint.connected ? 'connecté' : 'pas connecté'}',
                    style: TextStyle(fontSize: 11.5, color: Bc.muted),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: Bc.line),
            _SheetAction(
              icon: BcIconName.send,
              label: 'Envoyer un message de test',
              onTap: () async {
                Navigator.of(sheet).pop();
                await _sendTest(endpoint);
              },
            ),
            Divider(height: 1, color: Bc.line),
            _SheetAction(
              icon: BcIconName.copy,
              label: 'Copier le rapport',
              onTap: () async {
                Navigator.of(sheet).pop();
                await _copyReport();
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _sendTest(MeshEndpoint endpoint) async {
    final String? contactId = endpoint.contactId;
    if (contactId == null) {
      _say('Ce téléphone n\'est pas encore appairé. Attends un instant.');
      return;
    }
    final bool sent = await _state.sendTestMessage(contactId);
    _say(
      sent
          ? 'Message de test envoyé à ${endpoint.contactName ?? endpoint.name}.'
          : 'Contact introuvable : relance la découverte.',
    );
  }

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _discover() async {
    await _mesh.stop();
    await _state.startNearby();
    await _refresh();
  }

  Future<void> _restartReception() async {
    await _state.veille.setReceiving(false);
    await _state.veille.setReceiving(true);
    await _state.veille.refresh();
    await _refresh();
    _say('Réception relancée.');
  }

  @override
  Widget build(BuildContext context) {
    final DiagnosticFacts facts = _facts;
    final List<MeshEndpoint> devices = _mesh.endpoints.values.toList()
      ..sort((MeshEndpoint a, MeshEndpoint b) => a.name.compareTo(b.name));

    return Scaffold(
      body: GridBackground(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                child: SizedBox(
                  height: 48,
                  child: Row(
                    children: <Widget>[
                      BcIconButton(
                        icon: BcIconName.chevronLeft,
                        semanticLabel: 'Retour',
                        tooltip: 'Retour',
                        onTap: () => Navigator.of(context).pop(),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Diagnostic',
                          style: Bc.base.copyWith(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: Bc.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                  children: <Widget>[
                    // Carte de statut
                    BcCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 15,
                      ),
                      child: Row(
                        children: <Widget>[
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: facts.allGood
                                  ? Bc.green
                                  : const Color(0xFFE5484D),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  facts.allGood ? 'Tout va bien' : 'Quelque chose bloque',
                                  style: Bc.base.copyWith(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                    color: Bc.white,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${facts.bluetooth ? 'Bluetooth activé' : 'Bluetooth éteint'} · Bluechat ${facts.version}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Bc.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    BcSectionTitle('Appareils à portée (${devices.length})'),
                    const SizedBox(height: 8),
                    BcListBlock(
                      children: <Widget>[
                        if (devices.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(14),
                            child: Text(
                              'Aucun appareil pour l\'instant.',
                              style: TextStyle(fontSize: 12, color: Bc.muted),
                            ),
                          )
                        else
                          for (final MeshEndpoint endpoint in devices)
                            _DeviceRow(
                              endpoint: endpoint,
                              code:
                                  _state.shortCodeFor(endpoint.contactId) ??
                                  'inconnu',
                              onTap: () => _openDevice(endpoint),
                            ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    BcBar(
                      label: 'Envoyer un message de test',
                      height: 48,
                      onPressed: () async {
                        if (devices.isEmpty) {
                          _say('Aucun appareil à portée.');
                          return;
                        }
                        await _sendTest(devices.first);
                      },
                    ),
                    const SizedBox(height: 10),
                    BcGhost(
                      label: 'Copier le rapport',
                      expand: true,
                      onPressed: _copyReport,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'L\'autre téléphone doit avoir Bluechat ouvert pour recevoir le message de test.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: Bc.muted,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 14),
                    const BcSectionTitle('Cet appareil'),
                    const SizedBox(height: 8),
                    BcListBlock(
                      children: <Widget>[
                        _Row(label: 'Version', value: facts.version),
                        _Row(label: 'Nom affiché', value: facts.name),
                        _Row(label: 'Code du téléphone', value: facts.code),
                        _Row(
                          label: 'Bluetooth',
                          value: facts.bluetooth ? 'Allumé' : 'Éteint',
                          ok: facts.bluetooth,
                        ),
                        _Row(
                          label: 'Autorisation à portée',
                          value: facts.nearbyAllowed ? 'Accordée' : 'Manquante',
                          ok: facts.nearbyAllowed,
                        ),
                        _Row(
                          label: 'Recevoir app fermée',
                          value: facts.receiving ? 'Actif' : 'Arrêté',
                          ok: facts.receiving,
                        ),
                        _Row(
                          label: 'Appareils à portée',
                          value: '${facts.atRange}',
                        ),
                        _Row(
                          label: 'Messages en attente',
                          value: '${facts.pending}',
                        ),
                        _Row(
                          label: 'Contacts connus',
                          value: '${facts.contacts}',
                        ),
                        _Row(
                          label: 'Relais',
                          value: facts.relay,
                          ok: _state.relayActive,
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    const BcSectionTitle('Journal'),
                    const SizedBox(height: 4),
                    BcCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          if (_mesh.events.isEmpty)
                            Text(
                              'Rien pour l\'instant.',
                              style: TextStyle(fontSize: 12, color: Bc.muted),
                            )
                          else
                            for (final String line in _mesh.events.take(30))
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                child: Text(
                                  line,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Bc.muted,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: BcGhost(
                            label: 'Refaire la découverte',
                            icon: BcIconName.refresh,
                            expand: true,
                            onPressed: _discover,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: BcGhost(
                            label: 'Redémarrer la réception',
                            icon: BcIconName.play,
                            expand: true,
                            onPressed: _restartReception,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    BcBar(
                      label: 'Copier le rapport',
                      icon: BcIconName.copy,
                      onPressed: _copyReport,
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

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value, this.ok});

  final String label;
  final String value;
  final bool? ok;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: Bc.muted),
            ),
          ),
          const SizedBox(width: 10),
          if (ok != null) ...<Widget>[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ok! ? Bc.blue : Bc.muted,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _DeviceRow extends StatelessWidget {
  const _DeviceRow({
    required this.endpoint,
    required this.code,
    required this.onTap,
  });

  final MeshEndpoint endpoint;
  final String code;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
        child: Row(
          children: <Widget>[
            Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                BcAvatar(
                  pseudo: endpoint.contactName ?? endpoint.name,
                  size: 38,
                ),
                if (endpoint.connected)
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Bc.green,
                        border: Border.all(color: Bc.surface, width: 2),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    endpoint.contactName ?? endpoint.name,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Code $code',
                    style: TextStyle(fontSize: 11.5, color: Bc.muted),
                  ),
                ],
              ),
            ),
            Text(
              'Tester',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Bc.muted,
              ),
            ),
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}

class _SheetAction extends StatelessWidget {
  const _SheetAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final BcIconName icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
        alignment: Alignment.centerLeft,
      ),
      child: Row(
        children: <Widget>[
          BcIcon(name: icon, size: 18, color: Bc.blueSoft),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }
}
