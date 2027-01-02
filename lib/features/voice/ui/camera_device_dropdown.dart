// デスクトップカメラ配信の映像・配信音声デバイス選択ドロップダウン。
//
// カメラ配信ピッカーとデスクトップ用カメラ設定画面で共用する。

import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../controller/voice_capture.dart';

/// 映像入力デバイスを選ぶドロップダウン。
///
/// [includeDefaultOption] が true のときは先頭に null（OS 既定デバイス）を追加する。
/// [fallbackToFirstDevice] が true で [value] が一覧に無い場合は先頭デバイスを選択表示する。
class CameraVideoDeviceDropdown extends StatelessWidget {
  const CameraVideoDeviceDropdown({
    super.key,
    required this.title,
    required this.devices,
    required this.value,
    required this.onChanged,
    required this.fieldKey,
    this.includeDefaultOption = false,
    this.defaultOptionLabel,
    this.fallbackToFirstDevice = false,
  });

  final String title;
  final List<VoiceVideoDevice> devices;
  final String? value;
  final ValueChanged<String?>? onChanged;
  final Key fieldKey;
  final bool includeDefaultOption;
  final String? defaultOptionLabel;
  final bool fallbackToFirstDevice;

  @override
  Widget build(BuildContext context) {
    final text = context.appText;

    final inDevices = value != null && devices.any((d) => d.id == value);
    final String? effectiveValue;
    if (includeDefaultOption) {
      effectiveValue = inDevices ? value : null;
    } else if (inDevices) {
      effectiveValue = value;
    } else if (fallbackToFirstDevice && devices.isNotEmpty) {
      effectiveValue = devices.first.id;
    } else {
      effectiveValue = null;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: text.dim),
        const SizedBox(height: 6),
        _CameraDeviceDropdownField(
          fieldKey: fieldKey,
          effectiveValue: effectiveValue,
          items: [
            if (includeDefaultOption)
              DropdownMenuItem<String?>(
                value: null,
                child: Text(
                  defaultOptionLabel ?? '',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            for (final d in devices)
              DropdownMenuItem<String?>(
                value: d.id,
                child: Text(
                  d.label.isEmpty ? d.id : d.label,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: onChanged,
        ),
      ],
    );
  }
}

/// 配信音声デバイスを選ぶドロップダウン（先頭に「なし（映像のみ）」= null）。
class CameraAudioDeviceDropdown extends StatelessWidget {
  const CameraAudioDeviceDropdown({
    super.key,
    required this.title,
    required this.devices,
    required this.value,
    required this.onChanged,
    required this.fieldKey,
    required this.noneLabel,
  });

  final String title;
  final List<VoiceVideoDevice> devices;
  final String? value;
  final ValueChanged<String?>? onChanged;
  final Key fieldKey;
  final String noneLabel;

  @override
  Widget build(BuildContext context) {
    final text = context.appText;

    final effectiveValue = value != null && devices.any((d) => d.id == value)
        ? value
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: text.dim),
        const SizedBox(height: 6),
        _CameraDeviceDropdownField(
          fieldKey: fieldKey,
          effectiveValue: effectiveValue,
          items: [
            DropdownMenuItem<String?>(
              value: null,
              child: Text(noneLabel, overflow: TextOverflow.ellipsis),
            ),
            for (final d in devices)
              DropdownMenuItem<String?>(
                value: d.id,
                child: Text(
                  d.label.isEmpty ? d.id : d.label,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _CameraDeviceDropdownField extends StatelessWidget {
  const _CameraDeviceDropdownField({
    required this.fieldKey,
    required this.effectiveValue,
    required this.items,
    required this.onChanged,
  });

  final Key fieldKey;
  final String? effectiveValue;
  final List<DropdownMenuItem<String?>> items;
  final ValueChanged<String?>? onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    final ids = [for (final item in items) item.value ?? '<null>']..sort();
    // 一覧や選択値が変わったときに FormField の内部状態を作り直す。
    return KeyedSubtree(
      key: ValueKey('$effectiveValue:${ids.join('\u0000')}'),
      child: DropdownButtonFormField<String?>(
        key: fieldKey,
        initialValue: effectiveValue,
        isExpanded: true,
        dropdownColor: colors.cardRaised,
        items: items,
        onChanged: onChanged,
      ),
    );
  }
}
