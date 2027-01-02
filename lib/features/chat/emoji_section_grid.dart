// セクション見出し＋均等グリッド。列数は幅に応じて 6〜9 列。

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import 'emoji_item.dart';

class EmojiSectionGrid extends StatelessWidget {
  const EmojiSectionGrid({
    super.key,
    required this.items,
    required this.itemBuilder,
    this.title,
    this.count,
    this.trailing,
    this.empty,
    this.scrollable = true,
  });

  final List<EmojiItem> items;
  final Widget Function(BuildContext context, EmojiItem item) itemBuilder;
  final String? title;
  final int? count;
  final Widget? trailing;
  final Widget? empty;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final content = LayoutBuilder(
      builder: (context, constraints) {
        final columns = ((constraints.maxWidth - 24) / 44).floor().clamp(6, 9);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              title!,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: colors.textSoft,
                              ),
                            ),
                          ),
                          if (count != null)
                            Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: Text(
                                '($count)',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: colors.textDim,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    ?trailing,
                  ],
                ),
              ),
            if (items.isEmpty)
              if (empty != null)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 24,
                  ),
                  child: empty,
                )
              else
                const SizedBox.shrink()
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisExtent: 44,
                ),
                itemCount: items.length,
                itemBuilder: (context, index) =>
                    itemBuilder(context, items[index]),
              ),
          ],
        );
      },
    );
    if (!scrollable) return content;
    return SingleChildScrollView(child: content);
  }
}
