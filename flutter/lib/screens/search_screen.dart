import 'package:flutter/material.dart';

import '../data/format.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';
import 'chat_screen.dart';
import 'room_screen.dart';
import '../widgets/bc_states.dart';

enum _Filter { all, messages, rooms }

String _plain(String value) {
  const Map<String, String> accents = <String, String>{
    'à': 'a', 'â': 'a', 'ä': 'a', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
    'î': 'i', 'ï': 'i', 'ô': 'o', 'ö': 'o', 'ù': 'u', 'û': 'u', 'ü': 'u',
    'ç': 'c',
  };
  String text = value.toLowerCase();
  for (final MapEntry<String, String> pair in accents.entries) {
    text = text.replaceAll(pair.key, pair.value);
  }
  return text;
}

/// Recherche locale dans les messages stockés. Rien ne part sur le réseau.
class SearchScreen extends StatefulWidget {
  const SearchScreen({required this.state, super.key});

  final AppState state;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _field = TextEditingController();
  _Filter _filter = _Filter.all;
  String _query = '';

  Color get _ink => Bc.white;
  Color get _quiet => Bc.muted;
  Color get _blue => Bc.blueSoft;
  Color get _line => Bc.line;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  List<ChatMessage> get _results {
    if (_query.trim().isEmpty) return <ChatMessage>[];
    final String needle = _plain(_query.trim());
    return widget.state.messages
        .where((ChatMessage item) {
          if (item.deleted) return false;
          if (_filter == _Filter.messages && item.roomId != null) return false;
          if (_filter == _Filter.rooms && item.roomId == null) return false;
          final String haystack = _plain('${item.text} ${item.fileName ?? ''}');
          return haystack.contains(needle);
        })
        .toList()
      ..sort((ChatMessage a, ChatMessage b) => b.at.compareTo(a.at));
  }

  String _conversationOf(ChatMessage message) {
    if (message.roomId != null) {
      return widget.state.roomById(message.roomId!)?.name ?? 'Salon';
    }
    return widget.state.contactName(message.contactId) ?? 'Discussion';
  }

  String _authorOf(ChatMessage message) => message.outgoing
      ? 'Moi'
      : (widget.state.contactName(message.contactId) ?? 'Membre');

  void _open(ChatMessage message) {
    if (message.roomId != null) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => RoomScreen(
            state: widget.state,
            roomId: message.roomId!,
            focusMessageId: message.id,
          ),
        ),
      );
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ChatScreen(
            state: widget.state,
            contactId: message.contactId!,
            focusMessageId: message.id,
          ),
        ),
      );
    }
  }

  Widget _snippet(ChatMessage message) {
    final String source = message.text.isNotEmpty
        ? message.text
        : (message.fileName ?? 'Pièce jointe');
    final String lower = _plain(source);
    final String needle = _plain(_query.trim());
    final int found = lower.indexOf(needle);
    final int start = found < 0 ? 0 : (found - 30).clamp(0, source.length);
    final int end = found < 0
        ? source.length
        : (found + needle.length + 40).clamp(0, source.length);
    final String before = source.substring(start, found < 0 ? end : found);
    final String hit = found < 0
        ? ''
        : source.substring(found, found + needle.length);
    final String after = found < 0
        ? ''
        : source.substring((found + needle.length).clamp(0, source.length), end);
    return RichText(
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(
        style: TextStyle(fontSize: 12.5, color: _quiet, height: 1.45),
        children: <TextSpan>[
          TextSpan(text: start > 0 ? '… $before' : before),
          if (hit.isNotEmpty)
            TextSpan(
              text: hit,
              style: TextStyle(
                color: _blue,
                fontWeight: FontWeight.w800,
                backgroundColor: Color(0xFFE8F0FF),
              ),
            ),
          TextSpan(text: '$after${end < source.length ? ' …' : ''}'),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<ChatMessage> results = _results;
    final bool emptyQuery = _query.trim().isEmpty;
    return Scaffold(
      backgroundColor: Bc.surface,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 10, 4),
              child: Row(
                children: <Widget>[
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'Retour',
                    icon: BcIcon(
                      name: BcIconName.back,
                      size: 20,
                      color: _quiet,
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _field,
                      autofocus: true,
                      onChanged: (String value) =>
                          setState(() => _query = value),
                      style: TextStyle(fontSize: 15, color: _ink),
                      decoration: InputDecoration(
                        isDense: true,
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        hintText: 'Chercher un mot',
                        hintStyle: TextStyle(color: _quiet),
                        prefixIcon: Padding(
                          padding: EdgeInsets.only(right: 8),
                          child: BcIcon(
                            name: BcIconName.search,
                            size: 18,
                            color: _quiet,
                          ),
                        ),
                        prefixIconConstraints: BoxConstraints(
                          minWidth: 26,
                          minHeight: 20,
                        ),
                      ),
                    ),
                  ),
                  if (_query.isNotEmpty)
                    IconButton(
                      onPressed: () {
                        _field.clear();
                        setState(() => _query = '');
                      },
                      tooltip: 'Effacer',
                      icon: BcIcon(
                        name: BcIconName.close,
                        size: 17,
                        color: _quiet,
                      ),
                    ),
                ],
              ),
            ),
            Container(
              height: 1,
              color: _line,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: Row(
                children: <Widget>[
                  _filterTab('Tout', _Filter.all),
                  _filterTab('Messages', _Filter.messages),
                  _filterTab('Salons', _Filter.rooms),
                ],
              ),
            ),
            Container(height: 1, color: _line),
            Expanded(
              child: emptyQuery
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          BcIcon(
                            name: BcIconName.search,
                            size: 26,
                            color: _quiet,
                          ),
                          SizedBox(height: 10),
                          Text(
                            'Cherche un mot dans tes messages',
                            style: TextStyle(fontSize: 13, color: _quiet),
                          ),
                        ],
                      ),
                    )
                  : results.isEmpty
                  ? BcEmptyState(
                      icon: BcIconName.search,
                      title: 'Aucun résultat pour « ${_query.trim()} »',
                      message: 'Essaie un autre mot, ou efface la recherche.',
                      actionLabel: 'Effacer la recherche',
                      actionIcon: BcIconName.close,
                      onAction: () {
                        _field.clear();
                        setState(() => _query = '');
                      },
                    )
                  : ListView.separated(
                      itemCount: results.length,
                      separatorBuilder: (_, _) =>
                          Divider(height: 1, color: _line),
                      itemBuilder: (BuildContext context, int index) {
                        final ChatMessage message = results[index];
                        return InkWell(
                          onTap: () => _open(message),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: Text(
                                        _conversationOf(message),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          color: _blue,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '${message.at.day}/${message.at.month} '
                                      '${BcFormat.time(message.at)}',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: _quiet,
                                      ),
                                    ),
                                  ],
                                ),
                                SizedBox(height: 2),
                                Text(
                                  _authorOf(message),
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: _quiet,
                                  ),
                                ),
                                SizedBox(height: 3),
                                _snippet(message),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterTab(String label, _Filter value) {
    final bool active = _filter == value;
    return TextButton(
      onPressed: () => setState(() => _filter = value),
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        minimumSize: const Size(0, 34),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: active ? FontWeight.w800 : FontWeight.w500,
          color: active ? _blue : _quiet,
          decoration: active ? TextDecoration.underline : null,
          decorationColor: _blue,
        ),
      ),
    );
  }
}
