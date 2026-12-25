part of 'composer.dart';

/// メンション補完。
extension _ComposerMentions on _ComposerState {
  Future<void> _fetchParticipants() async {
    final roomId = widget.room.id;
    try {
      final fetched = await widget.room.requestParticipants(const [
        Membership.join,
      ], true);
      if (!mounted || widget.room.id != roomId) return;
      _fetchedParticipants = fetched;
      _updateMentions();
    } catch (e, s) {
      if (!mounted || widget.room.id != roomId) return;
      _requestedParticipants = false;
      log('chat').fine('メンション補完用のメンバー取得に失敗しました', e, s);
    }
  }

  Iterable<User> _joinedParticipants() {
    final byId = <String, User>{};
    for (final u in _fetchedParticipants ?? const <User>[]) {
      byId[u.id] = u;
    }
    for (final u in widget.room.getParticipants(const [Membership.join])) {
      byId[u.id] = u;
    }
    return byId.values;
  }

  void _updateMentions() {
    final sel = _controller.selection;
    final text = _controller.text;
    if (!sel.isValid ||
        !sel.isCollapsed ||
        sel.baseOffset < 0 ||
        sel.baseOffset > text.length) {
      _ui.clearMentionCandidates();
      return;
    }
    final before = text.substring(0, sel.baseOffset);
    final m = RegExp(r'(?:^|\s)@([^\s@]*)$').firstMatch(before);
    if (m == null) {
      _ui.clearMentionCandidates();
      return;
    }
    if (!_requestedParticipants) {
      _requestedParticipants = true;
      unawaited(_fetchParticipants());
    }
    final q = m.group(1)!.toLowerCase();
    final me = widget.room.client.userID;
    final canMentionRoom =
        me != null && widget.room.canSendNotification(UserId(me));
    final candidates = <MentionCandidate>[
      if (canMentionRoom && q.isNotEmpty && 'room'.startsWith(q))
        const RoomMentionCandidate(),
      ..._joinedParticipants()
          .where((u) => u.id != me)
          .where(
            (u) =>
                u.id.toLowerCase().contains(q) ||
                u.calcDisplayname().toLowerCase().contains(q),
          )
          .map(UserMentionCandidate.new),
    ].take(8).toList();
    _ui.setMentionCandidates(candidates);
  }

  void _insertMention(MentionCandidate candidate) {
    final inserted = insertMentionIntoController(_controller, candidate);
    _ui.clearMentionCandidates();
    if (inserted) _focus.requestFocus();
  }
}
