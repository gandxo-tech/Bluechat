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
      body: GridBackground(
        child: SafeArea(
          bottom: false,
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
                          'Contacts bloqués',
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
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: <Widget>[
                    TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(fontSize: 13.5),
                      decoration: InputDecoration(
                        isDense: true,
                        filled: true,
                        fillColor: Bc.surface,
                        hintText: 'Chercher un contact à bloquer',
                        hintStyle: TextStyle(fontSize: 13.5, color: Bc.muted),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        prefixIcon: Padding(
                          padding: const EdgeInsets.only(left: 12, right: 8),
                          child: BcIcon(
                            name: BcIconName.search,
                            size: 17,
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
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(color: Bc.line),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(color: Bc.line),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(color: Bc.blue, width: 1.4),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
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
                    else
                      BcListBlock(
                        children: <Widget>[
                          for (final NearbyContact contact in blocked)
                            BcListRow(
                              height: 68,
                              leading: BcAvatar(
                                pseudo:
                                    state.contactName(contact.id) ??
                                    contact.name,
                                photoPath: contact.photoPath,
                                size: 38,
                              ),
                              title:
                                  state.contactName(contact.id) ?? contact.name,
                              subtitle: 'Tu ne reçois plus ses messages',
                              trailing: TextButton(
                                onPressed: () => _unblock(contact.id),
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(48, 40),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                  ),
                                ),
                                child: Text(
                                  'Débloquer',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: Bc.blue,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    if (needle.isNotEmpty && candidates.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Text(
                          'Aucun résultat pour « ${_search.text.trim()} ».',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: Bc.muted),
                        ),
                      ),
                    if (candidates.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 12),
                      BcListBlock(
                        children: <Widget>[
                          for (final NearbyContact contact in candidates)
                            BcListRow(
                              height: 64,
                              leading: BcAvatar(
                                pseudo:
                                    state.contactName(contact.id) ??
                                    contact.name,
                                photoPath: contact.photoPath,
                                size: 38,
                              ),
                              title:
                                  state.contactName(contact.id) ?? contact.name,
                              trailing: TextButton(
                                onPressed: () => _block(contact.id),
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(48, 40),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                  ),
                                ),
                                child: Text(
                                  'Bloquer',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: Bc.blue,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        'Un contact bloqué ne peut plus t\'envoyer de messages, de fichiers ni d\'autocollants. Tu peux le débloquer à tout moment.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: Bc.muted,
                          height: 1.55,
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
