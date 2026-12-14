import 'package:flutter/material.dart';

import '../data/format.dart';
import '../data/models.dart';
import '../nearby/mesh.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';
import '../widgets/bc_avatar.dart';
import 'chat_screen.dart';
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
    _state.addListener(_onMesh);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (_started) return;
      _started = true;
      await _state.startNearby();
    });
  }

  @override
  void dispose() {
    _mesh.removeListener(_onMesh);
    _state.removeListener(_onMesh);
    super.dispose();
  }

  void _onMesh() {
    if (mounted) setState(() {});
  }

  Future<void> _rename(NearbyContact contact) async {
    final TextEditingController controller = TextEditingController(
      text: _state.contactName(contact.id) ?? contact.name,
    );
    final String? value = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Renommer ce contact'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 24,
          decoration: InputDecoration(
            hintText: 'Nom local',
            helperText: contact.name,
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null) return;
    await _state.renameContact(contact.id, value);
  }

  Future<void> _profile(NearbyContact contact) async {
    final bool blocked = _state.isBlocked(contact.id);
    await showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (BuildContext sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  BcAvatar(
                    pseudo: _state.contactName(contact.id) ?? contact.name,
                    photoPath: contact.photoPath,
                    size: 56,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          _state.contactName(contact.id) ?? contact.name,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          contact.bio.isEmpty
                              ? 'Pas de bio partagée.'
                              : contact.bio,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Bc.muted,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _Line('Nom diffusé', contact.name),
              _Line('Code du téléphone', contact.fingerprint),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Un code court qui identifie le téléphone de ton contact. S\'il est identique des deux côtés, c\'est bien lui.',
                  style: TextStyle(fontSize: 11, color: Bc.muted, height: 1.45),
                ),
              ),
              _Line('Identifiant', contact.id.toUpperCase()),
              _Line('Vu', BcFormat.relative(contact.lastSeen)),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: BcGhost(
                      label: 'Écrire',
                      icon: BcIconName.send,
                      expand: true,
                      onPressed: () {
                        Navigator.of(sheet).pop();
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (BuildContext context) => ChatScreen(
                              state: _state,
                              contactId: contact.id,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: BcGhost(
                      label: blocked ? 'Débloquer' : 'Bloquer',
                      icon: BcIconName.userX,
                      danger: !blocked,
                      expand: true,
                      onPressed: () async {
                        await _state.setBlocked(contact.id, !blocked);
                        if (sheet.mounted) Navigator.of(sheet).pop();
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final List<MeshEndpoint> found = _mesh.endpoints.values.toList()
      ..sort((MeshEndpoint a, MeshEndpoint b) => a.name.compareTo(b.name));
    final List<MeshEndpoint> connected = found
        .where((MeshEndpoint e) => e.connected)
        .toList();
    final List<MeshEndpoint> atRange = found
        .where((MeshEndpoint e) => !e.connected)
        .toList();
    final List<NearbyContact> known = _state.contacts.values.toList()
      ..sort(
        (NearbyContact a, NearbyContact b) =>
            (_state.contactName(a.id) ?? a.name).compareTo(
              _state.contactName(b.id) ?? b.name,
            ),
      );

    return Scaffold(
      body: GridBackground(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              BcHeader(
                title: 'Contacts',
                onBack: () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
                  children: <Widget>[
                    BcCard(
                      child: Row(
                        children: <Widget>[
                          BcIcon(
                            name: BcIconName.bluetooth,
                            size: 20,
                            color: _mesh.advertising ? Bc.blueSoft : Bc.muted,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  _mesh.status.label,
                                  style: const TextStyle(fontSize: 13.5),
                                ),
                                Text(
                                  _mesh.advertisingName.isEmpty
                                      ? 'Diffusion arrêtée'
                                      : 'Tu diffuses « ${_mesh.advertisingName} »',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: Bc.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          BcPill(
                            label: '${_mesh.endpoints.length} À PORTÉE',
                            active: _mesh.endpoints.isNotEmpty,
                          ),
                        ],
                      ),
                    ),
                    if (!_mesh.permissions.usable) ...<Widget>[
                      const SizedBox(height: 10),
                      BcCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Il manque des autorisations : ${_mesh.permissions.missing.join(', ')}',
                              style: TextStyle(
                                fontSize: 12,
                                color: Bc.red,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: BcBar(
                                    label: 'Autoriser',
                                    onPressed: () => _mesh.requestAccess(),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                BcGhost(
                                  label: 'Réglages',
                                  onPressed: () => _mesh.openSettings(),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    const BcSectionTitle('Appairage à confirmer'),
                    const SizedBox(height: 10),
                    if (_mesh.pending.isEmpty)
                      Text(
                        'Rien à confirmer.',
                        style: TextStyle(fontSize: 12, color: Bc.muted),
                      )
                    else
                      for (final IncomingRequest request in _mesh.pending)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: BcCard(
                            child: Row(
                              children: <Widget>[
                                Expanded(
                                  child: Text(
                                    request.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 13.5),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => _mesh.accept(request.id),
                                  child: const Text(
                                    'Accepter',
                                    style: TextStyle(fontSize: 12.5),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => _mesh.reject(request.id),
                                  child: Text(
                                    'Refuser',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: Bc.red,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    const SizedBox(height: 20),
                    const BcSectionTitle('À portée'),
                    const SizedBox(height: 10),
                    if (atRange.isEmpty)
                      BcCard(
                        child: Column(
                          children: <Widget>[
                            BcIcon(
                              name: BcIconName.bluetooth,
                              size: 20,
                              color: Bc.muted,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Aucun appareil pour l\'instant. Laisse les deux téléphones ouverts et proches.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                color: Bc.muted,
                                height: 1.5,
                              ),
                            ),
                            const SizedBox(height: 10),
                            BcGhost(
                              label: 'Relancer la recherche',
                              icon: BcIconName.refresh,
                              expand: true,
                              onPressed: () => _mesh.refresh(),
                            ),
                          ],
                        ),
                      )
                    else
                      for (final MeshEndpoint endpoint in atRange)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: BcCard(
                            child: Row(
                              children: <Widget>[
                                BcAvatar(
                                  pseudo:
                                      endpoint.contactName ?? endpoint.name,
                                  photoPath: _state.contactPhotoFor(
                                    endpoint.contactId,
                                  ),
                                  size: 34,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        endpoint.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 13.5),
                                      ),
                                      Text(
                                        endpoint.contactId == null
                                            ? 'Pas encore appairé'
                                            : 'Appairé',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Bc.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                TextButton(
                                  onPressed: endpoint.connecting
                                      ? null
                                      : () => _mesh.connect(endpoint.id),
                                  child: Text(
                                    endpoint.connecting
                                        ? 'Connexion…'
                                        : 'Connecter',
                                    style: const TextStyle(fontSize: 12.5),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    if (connected.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 20),
                      const BcSectionTitle('Connecté'),
                      const SizedBox(height: 10),
                      for (final MeshEndpoint endpoint in connected)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: BcCard(
                            child: Row(
                              children: <Widget>[
                                BcAvatar(
                                  pseudo:
                                      endpoint.contactName ?? endpoint.name,
                                  photoPath: _state.contactPhotoFor(
                                    endpoint.contactId,
                                  ),
                                  size: 34,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    endpoint.contactName ?? endpoint.name,
                                    style: const TextStyle(fontSize: 13.5),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () =>
                                      _mesh.disconnect(endpoint.id),
                                  child: Text(
                                    'Déconnecter',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: Bc.red,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                    const SizedBox(height: 20),
                    BcSectionTitle('Contacts enregistrés (${known.length})'),
                    const SizedBox(height: 10),
                    if (known.isEmpty)
                      BcCard(
                        child: Column(
                          children: <Widget>[
                            BcIcon(
                              name: BcIconName.userX,
                              size: 20,
                              color: Bc.muted,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Aucun contact enregistré. Appaire un appareil pour échanger les clés.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                color: Bc.muted,
                                height: 1.5,
                              ),
                            ),
                            const SizedBox(height: 10),
                            BcGhost(
                              label: 'Chercher un appareil',
                              icon: BcIconName.search,
                              expand: true,
                              onPressed: () => _mesh.refresh(),
                            ),
                          ],
                        ),
                      )
                    else
                      for (final NearbyContact contact in known)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: BcCard(
                            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                            child: Row(
                              children: <Widget>[
                                GestureDetector(
                                  onTap: () => _profile(contact),
                                  child: BcAvatar(
                                    pseudo:
                                        _state.contactName(contact.id) ??
                                        contact.name,
                                    photoPath: contact.photoPath,
                                    size: 38,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () => _profile(contact),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Row(
                                          children: <Widget>[
                                            Flexible(
                                              child: Text(
                                                _state.contactName(
                                                      contact.id,
                                                    ) ??
                                                    contact.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                            if (_state.isBlocked(
                                              contact.id,
                                            )) ...<Widget>[
                                              const SizedBox(width: 6),
                                              BcPill(label: 'BLOQUÉ'),
                                            ],
                                          ],
                                        ),
                                        Text(
                                          'Vu ${BcFormat.relative(contact.lastSeen)}',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: Bc.muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                IconButton(
                                  onPressed: () => _rename(contact),
                                  tooltip: 'Renommer',
                                  icon: BcIcon(
                                    name: BcIconName.edit,
                                    size: 17,
                                    color: Bc.muted,
                                  ),
                                ),
                                IconButton(
                                  onPressed: () => _profile(contact),
                                  tooltip: 'Profil',
                                  icon: BcIcon(
                                    name: BcIconName.info,
                                    size: 17,
                                    color: Bc.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    const SizedBox(height: 16),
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
            ],
          ),
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: TextStyle(fontSize: 11.5, color: Bc.muted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 11.5, fontFamily: 'monospace'),
            ),
          ),
        ],
      ),
    );
  }
}
