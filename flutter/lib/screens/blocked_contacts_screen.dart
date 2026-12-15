import 'package:flutter/material.dart';

import '../data/models.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';
import '../widgets/bc_avatar.dart';
import '../widgets/bc_states.dart';

/// Écran « Contacts bloqués » : voir, débloquer et bloquer.
class BlockedContactsScreen extends StatefulWidget {
  const BlockedContactsScreen({required this.state, super.key});

  final AppState state;

  @override
  State<BlockedContactsScreen> createState() => _BlockedContactsScreenState();
}

class _BlockedContactsScreenState extends State<BlockedContactsScreen> {
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _unblock(String id) async {
    await widget.state.setBlocked(id, false);
    if (mounted) setState(() {});
  }

  Future<void> _block(String id) async {
    await widget.state.setBlocked(id, true);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = widget.state;
    final List<NearbyContact> blocked = state.blockedContacts;
    final String needle = _search.text.trim().toLowerCase();
    final List<NearbyContact> candidates = state.contacts.values
        .where((NearbyContact contact) => !state.isBlocked(contact.id))
        .where((NearbyContact contact) {
          if (needle.isEmpty) return false;
          final String name = (state.contactName(contact.id) ?? contact.name)
              .toLowerCase();
          return name.contains(needle);
        })
        .toList();

    return Scaffold(
      backgroundColor: Bc.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            BcHeader(
              title: 'Contacts bloqués',
              subtitle: blocked.isEmpty
                  ? 'Bloque un contact pour ne plus recevoir ses messages'
                  : '${blocked.length} contact${blocked.length > 1 ? 's' : ''} bloqué${blocked.length > 1 ? 's' : ''}',
              onBack: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                children: <Widget>[
                  if (blocked.isEmpty)
                    SizedBox(
                      height: 360,
                      child: BcEmptyState(
                        icon: BcIconName.userX,
                        title: 'Aucun contact bloqué',
                        message:
                            'Un contact bloqué ne peut plus t\'écrire. Cherche un contact ci-dessous pour le bloquer.',
                        actionLabel: 'Voir les discussions',
                        actionIcon: BcIconName.send,
                        onAction: () => Navigator.of(
                          context,
                        ).popUntil((Route<dynamic> route) => route.isFirst),
                      ),
                    )
                  else ...<Widget>[
                    const BcSectionTitle('Bloqués'),
                    const SizedBox(height: 8),
                    BcListBlock(
                      children: <Widget>[
                        for (final NearbyContact contact in blocked)
                          SizedBox(
                            height: 72,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              child: Row(
                                children: <Widget>[
                                  BcAvatar(
                                    pseudo:
                                        state.contactName(contact.id) ??
                                        contact.name,
                                    photoPath: contact.photoPath,
                                    size: 48,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      state.contactName(contact.id) ??
                                          contact.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                        color: Bc.white,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () => _unblock(contact.id),
                                    style: TextButton.styleFrom(
                                      minimumSize: const Size(48, 48),
                                    ),
                                    child: Text(
                                      'Débloquer',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: Bc.blueSoft,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                  ],
                  const BcSectionTitle('Bloquer un contact'),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    style: const TextStyle(fontSize: 14),
                    decoration: InputDecoration(
                      hintText: 'Chercher dans les contacts',
                      prefixIcon: Padding(
                        padding: const EdgeInsets.all(12),
                        child: BcIcon(
                          name: BcIconName.search,
                          size: 18,
                          color: Bc.muted,
                        ),
                      ),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              onPressed: () => setState(_search.clear),
                              tooltip: 'Effacer la recherche',
                              icon: BcIcon(
                                name: BcIconName.close,
                                size: 17,
                                color: Bc.muted,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (needle.isNotEmpty && candidates.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        'Aucun résultat pour « ${_search.text.trim()} ».',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: Bc.muted),
                      ),
                    ),
                  if (candidates.isNotEmpty)
                    BcCard(
                      child: Column(
                        children: <Widget>[
                          for (final NearbyContact contact in candidates)
                            SizedBox(
                              height: 64,
                              child: Row(
                                children: <Widget>[
                                  BcAvatar(
                                    pseudo:
                                        state.contactName(contact.id) ??
                                        contact.name,
                                    photoPath: contact.photoPath,
                                    size: 40,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      state.contactName(contact.id) ??
                                          contact.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 14),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () => _block(contact.id),
                                    style: TextButton.styleFrom(
                                      minimumSize: const Size(48, 48),
                                    ),
                                    child: Text(
                                      'Bloquer',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: Bc.blueSoft,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (needle.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'Tape un nom pour trouver un contact à bloquer.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: Bc.muted),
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
