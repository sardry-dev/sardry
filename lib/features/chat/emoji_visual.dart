// 絵文字の見た目（Unicode はテキスト、カスタムは画像）。

import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart' show ThumbnailMethod;

import '../../app/theme.dart';
import '../../app/widgets/mxc_image.dart';
import 'custom_emoji_cache.dart';
import 'custom_emoji_view.dart';
import 'emoji_item.dart';
import 'emoji_packs.dart';

class EmojiVisual extends StatelessWidget {
  const EmojiVisual({
    super.key,
    required this.item,
    required this.catalog,
    required this.size,
    this.imageBuilder,
  });

  final EmojiItem item;
  final EmojiCatalog catalog;
  final double size;
  final MxcImageBuilder? imageBuilder;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    switch (item) {
      case UnicodeEmojiItem(:final emoji):
        return Text(
          emoji,
          style: TextStyle(fontSize: size, height: 1.0, color: colors.text),
        );
      case CustomEmojiItem(:final mxc, :final shortcode):
        final uri = parseMxcUri(mxc);
        if (uri == null) return _fallback(colors, shortcode);
        final known = catalog.resolveByMxc(uri);
        if (known != null) {
          return CustomEmoteImage.of(
            known,
            size: size,
            tooltip: false,
            imageBuilder: imageBuilder,
          );
        }
        return SizedBox(
          width: size,
          height: size,
          child: MxcImage(
            uri: uri,
            size: size,
            fit: BoxFit.contain,
            thumbnailMethod: ThumbnailMethod.scale,
            useOriginal: true,
            cacheManager: CustomEmojiCache.instance.manager,
            placeholder: _fallback(colors, shortcode),
            // テストで画像リクエストを差し替えるためのフック。
            // ignore: invalid_use_of_visible_for_testing_member
            imageBuilder: imageBuilder,
          ),
        );
    }
  }

  Widget _fallback(AppPalette colors, String shortcode) => Center(
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        ':$shortcode:',
        style: TextStyle(fontSize: size * 0.45, color: colors.textMuted),
      ),
    ),
  );
}
