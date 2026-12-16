import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_info.dart';
import '../data/diagnostic.dart';
import '../data/veille.dart';
import '../nearby/mesh.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';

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
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: <Widget>[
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
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Diagnostic',
                        style: Bc.base.copyWith(
                          fontSize: 22,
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
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 28),
                  children: <Widget>[
                    // Carte de statut
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Bc.surface,
                        border: Border.all(color: Bc.line),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: <Widget>[
                          Container(
                            width: 10,
                            height: 10,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Color(0xFF35C37A),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  facts.allGood ? 'Tout va bien' : 'Quelque chose bloque',
                                  style: Bc.base.copyWith(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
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
                    Text(
                      'APPAREILS À PORTÉE (${devices.length})',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.88,
                        color: Bc.muted,
                      ),
                    ),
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
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () async {
                          if (devices.isEmpty) {
                            _say('Aucun appareil à portée.');
                            return;
                          }
                          await _sendTest(devices.first);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Bc.blue,
                          foregroundColor: Colors.white,
                          side: BorderSide.none,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          elevation: 2,
                        ),
                        child: const Text(
                          'Envoyer un message de test',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: _copyReport,
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Bc.surface,
                          side: BorderSide(color: Bc.line),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: Text(
                          'Copier le rapport',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Bc.blue.withValues(alpha: 0.7),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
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
                    const SizedBox(height: 4),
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
                          label: 'Autorisation de proximité',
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
        padding: const EdgeInsets.fromLTRB(14, 12, 18, 12),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    endpoint.contactName ?? endpoint.name,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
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
              endpoint.connected
                  ? 'connecté'
                  : endpoint.connecting
                  ? 'connexion'
                  : 'pas connecté',
              style: TextStyle(
                fontSize: 11.5,
                color: endpoint.connected ? Bc.blueSoft : Bc.muted,
              ),
            ),
            const SizedBox(width: 6),
            BcIcon(name: BcIconName.more, size: 14, color: Bc.muted),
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
