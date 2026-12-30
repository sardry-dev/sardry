// スペース・ルーム・DM 作成のダイアログ UI。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart' hide Visibility;
import 'package:matrix/matrix.dart' as mx show Visibility;

import '../../app/app.dart';
import '../../app/l10n.dart';
import '../../app/navigation.dart';
import '../../app/theme.dart';
import '../../core/client_manager.dart';
import 'join_error_format.dart';
import 'space_actions.dart';
import 'space_tree.dart';

void _toast(String text) =>
    rootMessengerKey.currentState?.showSnackBar(SnackBar(content: Text(text)));

Future<void> showCreateRoomDialog(
  BuildContext context,
  WidgetRef ref, {
  required Room parent,
  RoomKind kind = RoomKind.text,
}) async {
  final l10n = context.l10n;
  final name = TextEditingController();
  var selected = kind;
  var encrypted = true;
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(
          l10n.spacesCreateRoomTitle(parent.getLocalizedDisplayname()),
        ),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SegmentedButton<RoomKind>(
                segments: [
                  ButtonSegment(
                    value: RoomKind.text,
                    icon: const Icon(Icons.tag),
                    label: Text(l10n.spacesRoomKindText),
                  ),
                  ButtonSegment(
                    value: RoomKind.voice,
                    icon: const Icon(Icons.volume_up_outlined),
                    label: Text(l10n.spacesRoomKindVoice),
                  ),
                ],
                selected: {selected},
                onSelectionChanged: (s) => setState(() => selected = s.first),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: name,
                autofocus: true,
                decoration: InputDecoration(hintText: l10n.spacesRoomNameHint),
                onSubmitted: (_) => Navigator.pop(context, true),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: encrypted,
                onChanged: (v) => setState(() => encrypted = v),
                title: Text(
                  l10n.spacesRoomEncrypted,
                  style: const TextStyle(fontSize: 13),
                ),
                subtitle: Text(
                  l10n.spacesRoomEncryptionIrreversible,
                  style: context.appText.dim,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.spacesCreate),
          ),
        ],
      ),
    ),
  );
  final text = name.text.trim();
  name.dispose();
  if (ok != true || text.isEmpty) return;
  try {
    final client = ref.read(clientProvider);
    final id = await createRoom(
      client,
      parent: parent,
      name: text,
      kind: selected,
      encrypted: encrypted,
    );
    await waitForRoomJoinInSync(client, id);
    ref
        .read(navProvider.notifier)
        .openRoom(
          id,
          view: selected == RoomKind.voice ? MainView.voice : MainView.chat,
        );
  } catch (e) {
    _toast(l10n.spacesCreateRoomFailed('$e'));
  }
}

/// スペースの作成・参加ダイアログ。
///
/// 入力コントローラはダイアログのルートが破棄されるまで生かしておく。
class _AddSpaceDialog extends StatefulWidget {
  const _AddSpaceDialog();

  @override
  State<_AddSpaceDialog> createState() => _AddSpaceDialogState();
}

class _AddSpaceDialogState extends State<_AddSpaceDialog> {
  final _create = TextEditingController();
  final _join = TextEditingController();

  @override
  void dispose() {
    _create.dispose();
    _join.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return DefaultTabController(
      length: 2,
      child: AlertDialog(
        title: Text(l10n.spacesTitle),
        content: SizedBox(
          width: 420,
          height: 180,
          child: Column(
            children: [
              TabBar(
                tabs: [
                  Tab(text: l10n.spacesTabCreate),
                  Tab(text: l10n.spacesTabJoin),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(
                child: TabBarView(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: _create,
                          decoration: InputDecoration(
                            hintText: l10n.spacesNameHint,
                          ),
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () =>
                              Navigator.pop(context, (true, _create.text)),
                          child: Text(l10n.spacesCreate),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: _join,
                          decoration: InputDecoration(
                            hintText: l10n.spacesJoinHint,
                          ),
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () =>
                              Navigator.pop(context, (false, _join.text)),
                          child: Text(l10n.spacesJoin),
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

/// スペースの作成・参加。
Future<void> showAddSpaceDialog(BuildContext context, WidgetRef ref) async {
  final l10n = context.l10n;
  final result = await showDialog<(bool, String)>(
    context: context,
    builder: (context) => const _AddSpaceDialog(),
  );
  if (result == null || result.$2.trim().isEmpty) return;
  final client = ref.read(clientProvider);
  try {
    final RoomId id;
    if (result.$1) {
      id = await client.createSpace(
        name: result.$2.trim(),
        visibility: mx.Visibility.private,
        waitForSync: true,
      );
    } else {
      id = await joinByAddress(client, result.$2);
    }
    ref.read(navProvider.notifier).selectSpace(id);
  } catch (e) {
    _toast(
      result.$1 ? l10n.spacesActionFailed('$e') : formatJoinRoomError(e, l10n),
    );
  }
}

/// `#alias:server`、`!id:server`、matrix.to のリンクで参加する。
Future<RoomId> joinByAddress(Client client, String input) async {
  var s = input.trim();
  final via = <String>[];
  final link = Uri.tryParse(s);
  if (link != null && link.host == 'matrix.to') {
    final frag = Uri.parse(
      link.fragment.startsWith('/')
          ? link.fragment.substring(1)
          : link.fragment,
    );
    s = Uri.decodeComponent(frag.path);
    via.addAll(frag.queryParametersAll['via'] ?? const []);
  }
  return joinRoomAndWait(client, s, via: via.isEmpty ? null : via);
}

/// DM を開始する（既にあればそれを開く）。
Future<void> showStartDirectChatDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  final l10n = context.l10n;
  final c = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.spacesDmTitle),
      content: SizedBox(
        width: 380,
        child: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(hintText: '@user:matrix.org'),
          onSubmitted: (_) => Navigator.pop(context, true),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n.spacesDmStart),
        ),
      ],
    ),
  );
  final mxid = c.text.trim();
  c.dispose();
  if (ok != true || !mxid.isValidMatrixIdStrict() || !mxid.startsWith('@')) {
    if (ok == true) _toast(l10n.spacesDmInvalidUserId);
    return;
  }
  try {
    final client = ref.read(clientProvider);
    final id = await client.startDirectChat(
      UserId(mxid),
      enableEncryption: client.encryptionEnabled,
    );
    ref.read(navProvider.notifier)
      ..selectSpace(null)
      ..openRoom(id);
  } catch (e) {
    _toast(l10n.spacesDmStartFailed('$e'));
  }
}
