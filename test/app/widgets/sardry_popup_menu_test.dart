// ポップアップメニュー共通コンポーネントのウィジェットテスト。

import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/app/widgets/sardry_popup_menu.dart';

class _MenuHarness extends StatelessWidget {
  const _MenuHarness({
    required this.palette,
    required this.items,
    this.onSelected,
  });

  final AppPalette palette;
  final List<PopupMenuEntry<Object?>> Function() items;
  final ValueChanged<Object?>? onSelected;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      key: ObjectKey(palette),
      theme: buildAppTheme(palette),
      home: Scaffold(
        body: Center(
          child: PopupMenuButton<Object?>(
            key: const Key('menuButton'),
            tooltip: 'menu',
            icon: const Icon(Icons.more_horiz),
            constraints: SardryPopupMenu.constraints,
            onSelected: onSelected,
            itemBuilder: (context) => items(),
          ),
        ),
      ),
    );
  }
}

void main() {
  Future<void> pumpMenu(
    WidgetTester tester, {
    required AppPalette palette,
    required List<PopupMenuEntry<Object?>> Function() items,
    ValueChanged<Object?>? onSelected,
  }) async {
    await tester.pumpWidget(
      _MenuHarness(palette: palette, items: items, onSelected: onSelected),
    );
    await tester.tap(find.byKey(const Key('menuButton')));
    await tester.pumpAndSettle();
  }

  Finder switchOf(Key itemKey) => find.descendant(
    of: find.byKey(itemKey),
    matching: find.byType(SardryMenuToggleSwitch),
  );

  testWidgets('トグル項目とアクション項目で左アイコンとラベルの開始位置が揃う', (tester) async {
    await pumpMenu(
      tester,
      palette: AppBuiltinThemes.purple.light,
      items: () => [
        SardryPopupMenuToggleItem<Object?>(
          key: const Key('toggle'),
          icon: Icons.shuffle,
          label: 'ランダムなファイル名で送信',
          value: false,
          onChanged: (_) => true,
        ),
        const SardryPopupMenuActionItem<Object?>(
          key: Key('crop'),
          value: 'crop',
          icon: Icons.crop,
          label: '切り抜き',
          active: true,
        ),
        const PopupMenuDivider(height: SardryPopupMenu.dividerHeight),
        const SardryPopupMenuActionItem<Object?>(
          key: Key('remove'),
          value: 'remove',
          icon: Icons.delete_outline,
          label: '削除',
          danger: true,
        ),
      ],
    );
    expect(tester.takeException(), isNull);

    final toggleIconLeft = tester.getTopLeft(find.byIcon(Icons.shuffle)).dx;
    final cropIconLeft = tester.getTopLeft(find.byIcon(Icons.crop)).dx;
    final removeIconLeft = tester
        .getTopLeft(find.byIcon(Icons.delete_outline))
        .dx;
    expect(cropIconLeft, toggleIconLeft);
    expect(removeIconLeft, toggleIconLeft);

    final toggleLabelLeft = tester.getTopLeft(find.text('ランダムなファイル名で送信')).dx;
    final cropLabelLeft = tester.getTopLeft(find.text('切り抜き')).dx;
    final removeLabelLeft = tester.getTopLeft(find.text('削除')).dx;
    expect(cropLabelLeft, toggleLabelLeft);
    expect(removeLabelLeft, toggleLabelLeft);

    // トグルスイッチはラベルの右側に配置される。
    final toggleSwitchLeft = tester
        .getTopLeft(switchOf(const Key('toggle')))
        .dx;
    expect(toggleSwitchLeft, greaterThan(toggleLabelLeft));
  });

  testWidgets('長い日本語ラベルがメニュー幅制約内で不要に省略されない', (tester) async {
    await pumpMenu(
      tester,
      palette: AppBuiltinThemes.purple.light,
      items: () => [
        SardryPopupMenuToggleItem<Object?>(
          key: const Key('threads'),
          icon: Icons.forum_outlined,
          label: 'スレッドの返信をタイムラインに表示',
          value: true,
          onChanged: (_) => true,
        ),
        SardryPopupMenuToggleItem<Object?>(
          key: const Key('randomName'),
          icon: Icons.shuffle,
          label: 'ランダムなファイル名で送信',
          value: false,
          onChanged: (_) => true,
        ),
      ],
    );
    expect(tester.takeException(), isNull);

    final menuWidth = tester.getSize(find.byKey(const Key('threads'))).width;
    expect(menuWidth, inInclusiveRange(240, 380));
    for (final label in ['スレッドの返信をタイムラインに表示', 'ランダムなファイル名で送信']) {
      final paragraph = tester.renderObject<RenderParagraph>(find.text(label));
      expect(paragraph.didExceedMaxLines, isFalse, reason: label);
    }
  });

  testWidgets('トグルはメニューを閉じずに ON/OFF を連続切替でき、アクション選択で閉じる', (tester) async {
    final changes = <bool>[];
    final selected = <Object?>[];
    await pumpMenu(
      tester,
      palette: AppBuiltinThemes.purple.light,
      onSelected: selected.add,
      items: () => [
        SardryPopupMenuToggleItem<Object?>(
          key: const Key('toggle'),
          icon: Icons.shuffle,
          label: 'トグル項目',
          value: false,
          onChanged: (next) {
            changes.add(next);
            return true;
          },
        ),
        const SardryPopupMenuActionItem<Object?>(
          key: Key('action'),
          value: 'action',
          icon: Icons.crop,
          label: 'アクション項目',
        ),
      ],
    );

    final toggle = find.byKey(const Key('toggle'));
    expect(
      tester
          .widget<SardryMenuToggleSwitch>(switchOf(const Key('toggle')))
          .value,
      isFalse,
    );

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(changes, [true]);
    expect(
      tester
          .widget<SardryMenuToggleSwitch>(switchOf(const Key('toggle')))
          .value,
      isTrue,
    );
    expect(find.text('トグル項目'), findsOneWidget);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(changes, [true, false]);
    expect(
      tester
          .widget<SardryMenuToggleSwitch>(switchOf(const Key('toggle')))
          .value,
      isFalse,
    );
    expect(find.text('トグル項目'), findsOneWidget);

    await tester.tap(find.byKey(const Key('action')));
    await tester.pumpAndSettle();
    expect(selected, ['action']);
    expect(find.text('トグル項目'), findsNothing);
  });

  testWidgets('トグル項目は単一の Semantics ノードで menuItem / toggled / tap を持つ', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final changes = <bool>[];
    await pumpMenu(
      tester,
      palette: AppBuiltinThemes.purple.light,
      items: () => [
        SardryPopupMenuToggleItem<Object?>(
          key: const Key('toggle'),
          icon: Icons.visibility_outlined,
          label: '表示設定',
          value: false,
          onChanged: (next) {
            changes.add(next);
            return true;
          },
        ),
      ],
    );

    final node = find.semantics.byLabel('表示設定').evaluate().single;
    final data = node.getSemanticsData();
    expect(data.hasAction(SemanticsAction.tap), isTrue);
    expect(data.role, SemanticsRole.menuItem);
    expect(data.flagsCollection.isButton, isTrue);
    expect(data.flagsCollection.isToggled, Tristate.isFalse);
    node.owner!.performAction(node.id, SemanticsAction.tap);
    await tester.pumpAndSettle();
    expect(changes, [true]);
    expect(find.text('表示設定'), findsOneWidget);

    final toggledNode = find.semantics.byLabel('表示設定').evaluate().single;
    expect(
      toggledNode.getSemanticsData().flagsCollection.isToggled,
      Tristate.isTrue,
    );
    handle.dispose();
  });

  testWidgets('トグルの onChanged が false を返すと表示・スイッチ・Semantics が反転しない', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final changes = <bool>[];
    await pumpMenu(
      tester,
      palette: AppBuiltinThemes.purple.light,
      items: () => [
        SardryPopupMenuToggleItem<Object?>(
          key: const Key('toggle'),
          icon: Icons.shuffle,
          label: '拒否トグル',
          value: false,
          onChanged: (next) {
            changes.add(next);
            return false;
          },
        ),
      ],
    );

    await tester.tap(find.byKey(const Key('toggle')));
    await tester.pumpAndSettle();
    expect(changes, [true]);
    expect(
      tester
          .widget<SardryMenuToggleSwitch>(switchOf(const Key('toggle')))
          .value,
      isFalse,
    );
    final node = find.semantics.byLabel('拒否トグル').evaluate().single;
    expect(node.getSemanticsData().flagsCollection.isToggled, Tristate.isFalse);
    handle.dispose();
  });

  testWidgets('無効なアクション・トグルはタップに反応せず Semantics も無効になる', (tester) async {
    final handle = tester.ensureSemantics();
    final changes = <bool>[];
    final selected = <Object?>[];
    await pumpMenu(
      tester,
      palette: AppBuiltinThemes.purple.light,
      onSelected: selected.add,
      items: () => [
        SardryPopupMenuToggleItem<Object?>(
          key: const Key('toggle'),
          icon: Icons.shuffle,
          label: '無効トグル',
          value: false,
          enabled: false,
          onChanged: (next) {
            changes.add(next);
            return true;
          },
        ),
        const SardryPopupMenuActionItem<Object?>(
          key: Key('action'),
          value: 'remove',
          icon: Icons.delete_outline,
          label: '無効削除',
          danger: true,
          enabled: false,
        ),
      ],
    );

    final node = find.semantics.byLabel('無効トグル').evaluate().single;
    final data = node.getSemanticsData();
    expect(data.hasAction(SemanticsAction.tap), isFalse);
    expect(data.flagsCollection.isEnabled, Tristate.isFalse);

    await tester.tap(find.byKey(const Key('toggle')), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(changes, isEmpty);
    expect(find.text('無効トグル'), findsOneWidget);

    await tester.tap(find.byKey(const Key('action')), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(selected, isEmpty);
    expect(find.text('無効削除'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('トグル項目は親の無関係な再ビルドでローカル状態を巻き戻さず、value 変化時だけ追従する', (tester) async {
    var value = false;
    var label = '初期ラベル';
    late StateSetter setState;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(AppBuiltinThemes.purple.light),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setStateFn) {
              setState = setStateFn;
              return Semantics(
                role: SemanticsRole.menu,
                child: SardryPopupMenuToggleItem<Object?>(
                  key: const Key('toggle'),
                  icon: Icons.shuffle,
                  label: label,
                  value: value,
                  onChanged: (_) => true,
                ),
              );
            },
          ),
        ),
      ),
    );

    // ユーザーがタップして ON にした後、親が value を変えずに再ビルドしても ON を維持する。
    await tester.tap(find.byKey(const Key('toggle')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<SardryMenuToggleSwitch>(switchOf(const Key('toggle')))
          .value,
      isTrue,
    );

    setState(() => label = '更新ラベル');
    await tester.pump();
    expect(
      tester
          .widget<SardryMenuToggleSwitch>(switchOf(const Key('toggle')))
          .value,
      isTrue,
    );

    // 親の value 自体が変わったときは追従する。
    setState(() => value = true);
    await tester.pump();
    setState(() => value = false);
    await tester.pump();
    expect(
      tester
          .widget<SardryMenuToggleSwitch>(switchOf(const Key('toggle')))
          .value,
      isFalse,
    );
  });

  testWidgets('ライト/ダーク両テーマで ON/OFF/無効トグルが例外なく描画される', (tester) async {
    for (final palette in [
      AppBuiltinThemes.purple.light,
      AppBuiltinThemes.purple.dark,
    ]) {
      await pumpMenu(
        tester,
        palette: palette,
        items: () => [
          SardryPopupMenuToggleItem<Object?>(
            key: const Key('off'),
            icon: Icons.shuffle,
            label: 'OFF',
            value: false,
            onChanged: (_) => true,
          ),
          SardryPopupMenuToggleItem<Object?>(
            key: const Key('on'),
            icon: Icons.visibility_outlined,
            label: 'ON',
            value: true,
            onChanged: (_) => true,
          ),
          SardryPopupMenuToggleItem<Object?>(
            key: const Key('disabled'),
            icon: Icons.shuffle,
            label: '無効',
            value: false,
            enabled: false,
            onChanged: (_) => true,
          ),
        ],
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('非同期の onChanged は完了まで表示を反転せず、失敗時は戻し成功時のみ反転する', (tester) async {
    var completer = Completer<bool>();
    final changes = <bool>[];
    await pumpMenu(
      tester,
      palette: AppBuiltinThemes.purple.light,
      items: () => [
        SardryPopupMenuToggleItem<Object?>(
          key: const Key('toggle'),
          icon: Icons.shuffle,
          label: '非同期トグル',
          value: false,
          onChanged: (next) {
            changes.add(next);
            return completer.future;
          },
        ),
      ],
    );
    final switchFinder = switchOf(const Key('toggle'));
    bool switchValue() =>
        tester.widget<SardryMenuToggleSwitch>(switchFinder).value;

    await tester.tap(find.byKey(const Key('toggle')));
    await tester.pump();
    expect(changes, [true]);
    expect(switchValue(), isFalse);

    // await 中の連打は無視される。
    await tester.tap(find.byKey(const Key('toggle')));
    await tester.pump();
    expect(changes, [true]);

    completer.complete(false);
    await tester.pumpAndSettle();
    expect(switchValue(), isFalse);

    completer = Completer<bool>();
    await tester.tap(find.byKey(const Key('toggle')));
    await tester.pump();
    expect(changes, [true, true]);
    expect(switchValue(), isFalse);
    completer.complete(true);
    await tester.pumpAndSettle();
    expect(switchValue(), isTrue);
  });

  testWidgets('SardryPopupMenuActionItem は trailingText を右端に表示する', (
    tester,
  ) async {
    await pumpMenu(
      tester,
      palette: AppBuiltinThemes.green.dark,
      items: () => const [
        SardryPopupMenuActionItem<String>(
          key: Key('action'),
          value: 'notify',
          icon: Icons.notifications_off_outlined,
          label: '通知設定',
          active: true,
          trailingText: 'ミュート',
        ),
      ],
    );
    expect(find.text('通知設定'), findsOneWidget);
    expect(find.text('ミュート'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('ミュート')).dx,
      greaterThan(tester.getTopRight(find.text('通知設定')).dx),
    );
  });
}
