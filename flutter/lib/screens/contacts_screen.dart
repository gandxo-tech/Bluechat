import 'package:flutter/material.dart';

import '../nearby/mesh.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';
import 'diagnostics_screen.dart';

class ContactsScreen extends StatefulWidget {
  const ContactsScreen({required this.state, super.key});

  final AppState state;

  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  bool _started = false;

  AppState get _state => widget.state;
  MeshController get _mesh => _state.mesh;

  @override
  void initState() {
    super.initState();
    _mesh.addListener(_onMesh);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (_started) return;
      _started = true;
      await _state.startNearby();
    });
  }

  @override
  void dispose() {
    _mesh.removeListener(_onMesh);
    super.dispose();
  }

  void _onMesh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final List<MeshEndpoint> found = _mesh.endpoints.values.toList()
      ..sort((MeshEndpoint a, MeshEndpoint b) => a.name.compareTo(b.name));
    final List<MeshEndpoint> connected = found.where((MeshEndpoint e) => e.connected).toList();
    final List<MeshEndpoint> atRange = found.where((MeshEndpoint e) => !e.connected).toList();
    final List<NearbyContact> known = _state.contacts.values.toList()
      ..sort((NearbyContact a, NearbyContact b) => b.lastSeen.compareTo(a.lastSeen));

    return Scaffold(
      body: GridBackground(
        opacity: 0.04,
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 8, 20, 4),
                child: Row(
                  children: <Widget>[
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: 'Retour',
                      icon: const BcIcon(name: BcIconName.back, color: Bc.muted),
                    ),
                    const BcTitle('Contacts', size: 24),
                    const Spacer(),
                    const BcPastille(),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                  children: <Widget>[
                    _StatusCard(mesh: _mesh),
                    if (!_mesh.permissions.usable) ...<Widget>[
                      const SizedBox(height: 12),
                      _PermissionCard(
                        mesh: _mesh,
                        onAuthorise: () => _mesh.requestAccess(),
                        onSettings: () => _mesh.openSettings(),
                      ),
                    ],
                    if (_mesh.pending.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 22),
                      const BcSectionTitle('Appairage à confirmer'),
                      const SizedBox(height: 10),
                      for (final IncomingRequest request in _mesh.pending)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _PairingCard(
                            request: request,
                            onAccept: () => _mesh.accept(request.id),
                            onReject: () => _mesh.reject(request.id),
                          ),
                        ),
                    ],
                    const SizedBox(height: 22),
                    const BcSectionTitle('À portée'),
                    const SizedBox(height: 10),
                    if (atRange.isEmpty)
                      const _EmptyLine(
                        'Aucun appareil pour l\'instant. Laisse les deux téléphones ouverts et proches.',
                      )
                    else
                      for (final MeshEndpoint endpoint in atRange)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _DeviceRow(
                            endpoint: endpoint,
                            onConnect: () => _mesh.connect(endpoint.id),
                          ),
                        ),
                    if (connected.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 22),
                      const BcSectionTitle('Connecté'),
                      const SizedBox(height: 10),
                      for (final MeshEndpoint endpoint in connected)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _ConnectedRow(
                            endpoint: endpoint,
                            onDisconnect: () => _mesh.disconnect(endpoint.id),
                          ),
                        ),
                    ],
                    if (known.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 22),
                      const BcSectionTitle('Contacts enregistrés'),
                      const SizedBox(height: 10),
                      BcCard(
                        child: Column(
                          children: <Widget>[
                            for (final NearbyContact contact in known)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: <Widget>[
                                          Text(
                                            contact.name,
                                            style: const TextStyle(fontSize: 13.5),
                                          ),
                                          Text(
                                            'clé ${contact.id.toUpperCase()}',
                                            style: const TextStyle(
                                              fontSize: 10.5,
                                              color: Bc.muted,
                                              letterSpacing: 0.6,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const BcIcon(
                                      name: BcIconName.key,
                                      size: 16,
                                      color: Bc.muted,
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 22),
                    BcGhost(
                      label: 'Diagnostic Bluetooth',
                      icon: BcIconName.bluetooth,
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
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.mesh});

  final MeshController mesh;

  @override
  Widget build(BuildContext context) {
    return BcCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              BcPastille(size: 7),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  mesh.status.label.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.4,
                  ),
                ),
              ),
              BcPill(
                label: '${mesh.endpoints.length} APPAREIL${mesh.endpoints.length > 1 ? 'S' : ''}',
                active: mesh.endpoints.isNotEmpty,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            mesh.notice ??
                (mesh.status == MeshStatus.looking
                    ? 'Bluechat cherche et se rend visible en Bluetooth, sans internet.'
                    : 'La recherche Bluetooth est arrêtée.'),
            style: const TextStyle(fontSize: 12.5, color: Bc.muted, height: 1.5),
          ),
          if (mesh.lastError != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              mesh.lastError!,
              style: const TextStyle(fontSize: 11.5, color: Bc.red, height: 1.4),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: BcGhost(
                  label: mesh.anyConnected ? 'Relancer' : 'Rechercher',
                  icon: BcIconName.bluetooth,
                  expand: true,
                  onPressed: () => mesh.start(),
                ),
              ),
              const SizedBox(width: 8),
              BcGhost(
                label: 'Arrêter',
                onPressed: () => mesh.stop(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({
    required this.mesh,
    required this.onAuthorise,
    required this.onSettings,
  });

  final MeshController mesh;
  final Future<void> Function() onAuthorise;
  final Future<void> Function() onSettings;

  @override
  Widget build(BuildContext context) {
    final bool denied = mesh.status == MeshStatus.permissionDenied;
    final bool bluetoothOff = mesh.status == MeshStatus.bluetoothOff;
    return BcCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const BcIcon(name: BcIconName.lock, size: 18, color: Bc.red),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  bluetoothOff ? 'Bluetooth éteint' : 'Permission nécessaire',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            bluetoothOff
                ? 'Allume le Bluetooth dans les réglages Android, puis reviens ici. Bluechat ne se connecte à aucun réseau.'
                : denied
                ? 'Tu as refusé l\'accès Bluetooth. Sans lui, aucun appareil ne peut être trouvé. Tu peux l\'autoriser dans les réglages Android de Bluechat, rubrique Autorisations.'
                : 'Bluechat a besoin du Bluetooth et de la découverte des appareils à portée. Aucune position n\'est demandée sur Android 12 et plus.',
            style: const TextStyle(fontSize: 12.5, color: Bc.muted, height: 1.55),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: BcBar(
                  label: 'Autoriser',
                  icon: BcIconName.check,
                  onPressed: () => onAuthorise(),
                ),
              ),
              const SizedBox(width: 8),
              BcGhost(
                label: 'Réglages',
                icon: BcIconName.gear,
                onPressed: () => onSettings(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PairingCard extends StatelessWidget {
  const _PairingCard({
    required this.request,
    required this.onAccept,
    required this.onReject,
  });

  final IncomingRequest request;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Bc.surface,
        borderRadius: BorderRadius.circular(Bc.radius),
        border: Border.all(color: Bc.blueSoft.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            request.name,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          const Text(
            'Vérifie que le même code s\'affiche sur l\'autre téléphone.',
            style: TextStyle(fontSize: 12, color: Bc.muted, height: 1.5),
          ),
          const SizedBox(height: 10),
          Text(
            request.codeLabel,
            style: const TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w800,
              letterSpacing: 8,
              color: Bc.blueSoft,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: BcBar(
                  label: 'Accepter',
                  icon: BcIconName.check,
                  onPressed: onAccept,
                ),
              ),
              const SizedBox(width: 8),
              BcGhost(label: 'Refuser', danger: true, onPressed: onReject),
            ],
          ),
        ],
      ),
    );
  }
}

class _DeviceRow extends StatelessWidget {
  const _DeviceRow({required this.endpoint, required this.onConnect});

  final MeshEndpoint endpoint;
  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context) {
    return BcCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      child: Row(
        children: <Widget>[
          const BcIcon(name: BcIconName.bluetooth, size: 18, color: Bc.blueSoft),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  endpoint.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                Text(
                  endpoint.connecting ? 'Connexion en cours…' : 'À portée',
                  style: const TextStyle(fontSize: 11.5, color: Bc.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          BcGhost(
            label: endpoint.connecting ? 'Patienter' : 'Se connecter',
            onPressed: endpoint.connecting ? null : onConnect,
          ),
        ],
      ),
    );
  }
}

class _ConnectedRow extends StatelessWidget {
  const _ConnectedRow({required this.endpoint, required this.onDisconnect});

  final MeshEndpoint endpoint;
  final VoidCallback onDisconnect;

  @override
  Widget build(BuildContext context) {
    return BcCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      child: Row(
        children: <Widget>[
          const BcPastille(size: 7),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  endpoint.contactName ?? endpoint.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                Text(
                  endpoint.contactId == null
                      ? 'Clé en cours d\'échange…'
                      : 'Chiffré de bout en bout',
                  style: const TextStyle(fontSize: 11.5, color: Bc.muted),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onDisconnect,
            child: const Text('Déconnecter', style: TextStyle(fontSize: 12.5)),
          ),
        ],
      ),
    );
  }
}

class _EmptyLine extends StatelessWidget {
  const _EmptyLine(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return BcCard(
      child: Text(
        text,
        style: const TextStyle(fontSize: 12.5, color: Bc.muted, height: 1.55),
      ),
    );
  }
}
