import 'package:flutter/material.dart';

import '../data/models.dart';
import '../nearby/mesh.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';
import 'room_screen.dart';

class RoomsScreen extends StatefulWidget {
  const RoomsScreen({required this.state, super.key, this.embedded = false});

  final AppState state;

  /// Vrai quand l'écran vit dans l'onglet Salons, sans bouton retour.
  final bool embedded;

  @override
  State<RoomsScreen> createState() => _RoomsScreenState();
}

class _RoomsScreenState extends State<RoomsScreen> {
  final TextEditingController _name = TextEditingController();
  final FocusNode _nameFocus = FocusNode();
  final Set<String> _invited = <String>{};

  AppState get _state => widget.state;

  @override
  void initState() {
    super.initState();
    _state.addListener(_onState);
    _state.mesh.addListener(_onState);
  }

  @override
  void dispose() {
    _state.removeListener(_onState);
    _state.mesh.removeListener(_onState);
    _name.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  void _onState() {
    if (mounted) setState(() {});
  }

  List<MeshEndpoint> get _reachable => _state.mesh.connectedEndpoints
      .where((MeshEndpoint endpoint) => endpoint.contactId != null)
      .toList();

  Future<void> _create() async {
    final String name = _name.text.trim();
    if (name.isEmpty) return;
    final Room room = await _state.createRoom(name, _invited.toList());
    _name.clear();
    _invited.clear();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => RoomScreen(state: _state, roomId: room.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<Room> active = _state.activeRooms;
    final List<Room> invites = _state.invitations;

    return Scaffold(
      backgroundColor: Bc.surface,
      body: SafeArea(
        bottom: false,
        child: Column(
            children: <Widget>[
              BcHeader(
                title: 'Salons',
                onBack: widget.embedded
                    ? null
                    : () => Navigator.of(context).pop(),
                actions: <BcHeaderAction>[
                  BcHeaderAction(
                    'Créer',
                    onPressed: () => _nameFocus.requestFocus(),
                  ),
                ],
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 28),
                  children: <Widget>[
                    if (invites.isNotEmpty) ...<Widget>[
                      const BcSectionTitle('Invitations'),
                      const SizedBox(height: 10),
                      for (final Room room in invites)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 0),
                          child: BcCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  room.name,
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Invité par ${room.memberNames[room.ownerId] ?? 'un contact'}',
                                  style: TextStyle(fontSize: 12, color: Bc.muted),
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: BcBar(
                                        label: 'Demander à entrer',
                                        icon: BcIconName.check,
                                        onPressed: () => _state.requestJoin(room.id),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    BcGhost(
                                      label: 'Ignorer',
                                      onPressed: () => _state.leaveRoom(room.id),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: 14),
                    ],
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: BcSectionTitle('Mes salons'),
                    ),
                    const SizedBox(height: 10),
                    if (active.isEmpty)
                      BcCard(
                        child: Column(
                          children: <Widget>[
                            BcIcon(
                              name: BcIconName.users,
                              size: 20,
                              color: Bc.muted,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Aucun salon. Crée le premier et invite un contact à portée.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: Bc.muted,
                                height: 1.5,
                              ),
                            ),
                            const SizedBox(height: 10),
                            BcGhost(
                              label: 'Créer un salon',
                              icon: BcIconName.plus,
                              expand: true,
                              onPressed: () =>
                                  _nameFocus.requestFocus(),
                            ),
                          ],
                        ),
                      )
                    else
                      for (final Room room in active)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _RoomRow(
                            room: room,
                            onOpen: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (BuildContext context) =>
                                    RoomScreen(state: _state, roomId: room.id),
                              ),
                            ),
                          ),
                        ),
                    const SizedBox(height: 22),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: BcSectionTitle('Créer un salon'),
                    ),
                    const SizedBox(height: 10),
                    BcCard(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          TextField(
                            controller: _name,
                            focusNode: _nameFocus,
                            maxLength: 28,
                            onChanged: (_) => setState(() {}),
                            style: const TextStyle(fontSize: 15),
                            decoration: const InputDecoration(
                              hintText: 'Nom du salon',
                              counterText: '',
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'INVITER UN CONTACT À PORTÉE',
                            style: TextStyle(
                              fontSize: 10.5,
                              letterSpacing: 1.6,
                              fontWeight: FontWeight.w700,
                              color: Bc.muted,
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (_reachable.isEmpty)
                            Text(
                              'Aucun contact à portée. Connecte un contact d\'abord.',
                              style: TextStyle(fontSize: 12, color: Bc.muted, height: 1.5),
                            )
                          else
                            for (final MeshEndpoint endpoint in _reachable)
                              CheckboxListTile(
                                value: _invited.contains(endpoint.contactId),
                                onChanged: (bool? value) {
                                  setState(() {
                                    final String id = endpoint.contactId!;
                                    if (value == true) {
                                      _invited.add(id);
                                    } else {
                                      _invited.remove(id);
                                    }
                                  });
                                },
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                activeColor: Bc.blue,
                                checkColor: Bc.outgoingText,
                                title: Text(
                                  endpoint.contactName ?? endpoint.name,
                                  style: const TextStyle(fontSize: 13.5),
                                ),
                                subtitle: Text(
                                  endpoint.contactId!.toUpperCase(),
                                  style: TextStyle(fontSize: 10.5, color: Bc.muted),
                                ),
                              ),
                          const SizedBox(height: 10),
                          BcBar(
                            label: 'Créer le salon',
                            icon: BcIconName.plus,
                            onPressed:
                                _name.text.trim().isEmpty ? null : _create,
                          ),
                        ],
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

class _RoomRow extends StatelessWidget {
  const _RoomRow({required this.room, required this.onOpen});

  final Room room;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final int pending = room.requests.length;
    return BcCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Row(
        children: <Widget>[
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Bc.surface,
              border: Border.all(color: Bc.line),
            ),
            alignment: Alignment.center,
            child: BcIcon(name: BcIconName.room, size: 20, color: Bc.blueSoft),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  room.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                Text(
                  '${room.members.length + 1} membre${room.members.isNotEmpty ? 's' : ''}'
                  '${room.isOwner ? ' · créé par toi' : ''}',
                  style: TextStyle(fontSize: 11.5, color: Bc.muted),
                ),
              ],
            ),
          ),
          if (pending > 0) ...<Widget>[
            BcPill(label: '$pending DEMANDE${pending > 1 ? 'S' : ''}', active: true),
            const SizedBox(width: 8),
          ],
          TextButton(
            onPressed: onOpen,
            child: const Text('Ouvrir', style: TextStyle(fontSize: 12.5)),
          ),
        ],
      ),
    );
  }
}
