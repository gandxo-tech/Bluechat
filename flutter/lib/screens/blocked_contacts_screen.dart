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
                      'Contacts bloqués',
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
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                children: <Widget>[
                  // Champ de recherche en haut
                  TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    style: const TextStyle(fontSize: 14),
                    decoration: InputDecoration(
                      hintText: 'Chercher un contact à bloquer',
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
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      'Un contact bloqué ne peut plus t\'envoyer de messages, de fichiers ni d\'autocollants. Tu peux le débloquer à tout moment.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: Bc.muted, height: 1.4),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (blocked.isEmpty)
                    SizedBox(
                      height: 260,
                      child: BcEmptyState(
                        icon: BcIconName.userX,
                        title: 'Aucun contact bloqué',
                        message:
                            'Un contact bloqué ne peut plus t\'écrire. Cherche un contact ci-dessus pour le bloquer.',
                        actionLabel: 'Voir les discussions',
                        actionIcon: BcIconName.send,
                        onAction: () => Navigator.of(
                          context,
                        ).popUntil((Route<dynamic> route) => route.isFirst),
                      ),
                    )
                  else if (blocked.isNotEmpty) ...<Widget>[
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
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
