import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../nearby/mesh.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';

/// Ce que l'application voit réellement du Bluetooth. Sert à diagnostiquer
/// sans ordinateur ni console.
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
    _refresh();
  }

  @override
  void dispose() {
    _mesh.removeListener(_refresh);
    super.dispose();
  }

  Future<void> _refresh() async {
    final Map<String, dynamic> status = await _mesh.statusSnapshot();
    if (!mounted) return;
    setState(() => _status = status);
  }

  String _report() {
    final StringBuffer buffer = StringBuffer()
      ..writeln('Bluechat — diagnostic Bluetooth')
      ..writeln('Date : ${DateTime.now()}')
      ..writeln('Permissions : ${_mesh.permissions.label}')
      ..writeln('Permissions manquantes : ${_mesh.permissions.missing.join(', ')}')
      ..writeln('Bluetooth (Android) : ${_status['bluetooth'] == true ? 'allumé' : 'éteint'}')
      ..writeln('Localisation (Android) : ${_status['location'] == false ? 'désactivée' : 'active'}')
      ..writeln('Version Android (API) : ${_status['sdk'] ?? '?'}')
      ..writeln('Publicité : ${_mesh.advertising ? 'active' : 'inactive'}')
      ..writeln('Recherche : ${_mesh.discovering ? 'active' : 'inactive'}')
      ..writeln('Nom diffusé : ${_mesh.advertisingName.isEmpty ? '—' : _mesh.advertisingName}')
      ..writeln('Appareils vus : ${_mesh.endpoints.length}')
      ..writeln('Contacts enregistrés : ${_state.contacts.length}')
      ..writeln('Ma clé publique : ${_state.myFingerprint ?? 'non créée'}')
      ..writeln('Dernière erreur : ${_mesh.lastError ?? 'aucune'}')
      ..writeln('')
      ..writeln('Journal :');
    for (final String line in _mesh.events) {
      buffer.writeln(line);
    }
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    final bool bluetooth = _status['bluetooth'] == true;
    final bool location = _status['location'] != false;
    final int sdk = (_status['sdk'] as int?) ?? 0;

    return Scaffold(
      body: GridBackground(
        opacity: 0.04,
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 8, 14, 4),
                child: Row(
                  children: <Widget>[
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: 'Retour',
                      icon: const BcIcon(name: BcIconName.back, color: Bc.muted),
                    ),
                    const Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: BcTitle('Diagnostic', size: 24),
                      ),
                    ),
                    const Spacer(),
                    const BcPastille(),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                  children: <Widget>[
                    BcCard(
                      child: Column(
                        children: <Widget>[
                          _Line('Permissions', _mesh.permissions.label, _mesh.permissions.usable),
                          _Line('Bluetooth', bluetooth ? 'Allumé' : 'Éteint', bluetooth),
                          if (sdk > 0 && sdk < 31)
                            _Line(
                              'Localisation',
                              location ? 'Active' : 'Désactivée',
                              location,
                            ),
                          _Line('Publicité', _mesh.advertising ? 'Active' : 'Inactive', _mesh.advertising),
                          _Line('Recherche', _mesh.discovering ? 'Active' : 'Inactive', _mesh.discovering),
                          _Line(
                            'Appareils à portée',
                            '${_mesh.endpoints.length}',
                            _mesh.endpoints.isNotEmpty,
                          ),
                          _Line(
                            'Contacts',
                            '${_state.contacts.length}',
                            _state.contacts.isNotEmpty,
                          ),
                          _Line('Android (API)', sdk == 0 ? '—' : '$sdk', true),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    BcCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          const Text(
                            'CE QUE L\'APPAREIL DIFFUSE',
                            style: TextStyle(
                              fontSize: 10.5,
                              letterSpacing: 1.6,
                              fontWeight: FontWeight.w700,
                              color: Bc.muted,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _mesh.advertisingName.isEmpty
                                ? 'Aucun nom : la publicité est arrêtée.'
                                : '« ${_mesh.advertisingName} »',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Ma clé X25519 : ${_state.myFingerprint ?? 'pas encore créée'}',
                            style: const TextStyle(fontSize: 11.5, color: Bc.muted),
                          ),
                          if (_mesh.lastError != null) ...<Widget>[
                            const SizedBox(height: 8),
                            Text(
                              _mesh.lastError!,
                              style: const TextStyle(fontSize: 11.5, color: Bc.red, height: 1.45),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (_mesh.permissions.missing.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 14),
                      BcCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            const Text(
                              'PERMISSIONS MANQUANTES',
                              style: TextStyle(
                                fontSize: 10.5,
                                letterSpacing: 1.6,
                                fontWeight: FontWeight.w700,
                                color: Bc.muted,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _mesh.permissions.missing
                                  .map((String item) => item.split('.').last)
                                  .join('\n'),
                              style: const TextStyle(fontSize: 12.5, height: 1.6),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    const BcSectionTitle('Journal'),
                    const SizedBox(height: 10),
                    BcCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          if (_mesh.events.isEmpty)
                            const Text(
                              'Rien pour l\'instant. Lance une recherche pour remplir le journal.',
                              style: TextStyle(fontSize: 12, color: Bc.muted, height: 1.5),
                            )
                          else
                            for (final String line in _mesh.events.take(20))
                              Padding(
                                padding: const EdgeInsets.only(bottom: 5),
                                child: Text(
                                  line,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Bc.muted,
                                    height: 1.4,
                                    fontFamily: 'monospace',
                                  ),
                                ),
                              ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: BcGhost(
                            label: 'Relancer',
                            icon: BcIconName.bluetooth,
                            expand: true,
                            onPressed: () async {
                              await _mesh.stop();
                              await _state.startNearby();
                              await _refresh();
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: BcGhost(
                            label: 'Copier',
                            icon: BcIconName.save,
                            expand: true,
                            onPressed: () async {
                              await Clipboard.setData(ClipboardData(text: _report()));
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context)
                                ..clearSnackBars()
                                ..showSnackBar(
                                  const SnackBar(content: Text('Rapport copié.')),
                                );
                            },
                          ),
                        ),
                      ],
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

class _Line extends StatelessWidget {
  const _Line(this.label, this.value, this.ok);

  final String label;
  final String value;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 12.5, color: Bc.muted),
            ),
          ),
          const SizedBox(width: 10),
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: ok ? Bc.white : Bc.red,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
