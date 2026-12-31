// エコー除去（AEC）診断の状態整形の単体テスト。

// ignore_for_file: experimental_member_use

import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:sardry/features/voice/controller/voice_aec_diagnostics.dart';

lk.AudioProcessingComponentState _component({
  bool? requestedEnabled,
  lk.AudioProcessingMode? requestedMode,
  bool swResolved = false,
  bool swActive = false,
  bool hwAvailable = false,
  bool hwResolved = false,
  bool hwActive = false,
  lk.AudioProcessingImplementation effective =
      lk.AudioProcessingImplementation.disabled,
}) => lk.AudioProcessingComponentState(
  requested: requestedEnabled == null && requestedMode == null
      ? null
      : lk.AudioProcessingComponentRequest(
          enabled: requestedEnabled ?? false,
          mode: requestedMode ?? lk.AudioProcessingMode.automatic,
        ),
  isSoftwareResolved: swResolved,
  isSoftwareActive: swActive,
  isPlatformAvailable: hwAvailable,
  isPlatformResolved: hwResolved,
  isPlatformActive: hwActive,
  effective: effective,
);

lk.AudioProcessingState _state({
  bool hasAudioProcessingModule = true,
  lk.AudioProcessingComponentState? echoCancellation,
  lk.AudioProcessingComponentState? noiseSuppression,
  lk.AudioProcessingComponentState? autoGainControl,
}) => lk.AudioProcessingState(
  hasAudioProcessingModule: hasAudioProcessingModule,
  echoCancellation: echoCancellation ?? _component(),
  noiseSuppression: noiseSuppression ?? _component(),
  autoGainControl: autoGainControl ?? _component(),
  highPassFilter: _component(),
);

void main() {
  group('formatAudioProcessingState', () {
    test('platform の要求・解決・実効状態を 1 行で整形する', () {
      final line = formatAudioProcessingState(
        _state(
          echoCancellation: _component(
            requestedEnabled: true,
            requestedMode: lk.AudioProcessingMode.platform,
            hwAvailable: true,
            hwResolved: true,
            hwActive: true,
            effective: lk.AudioProcessingImplementation.platform,
          ),
        ),
      );
      expect(line, contains('hasAudioProcessingModule=true'));
      expect(
        line,
        contains(
          'echoCancellation(req=true/platform sw=false/false '
          'hw=true/true/true eff=platform)',
        ),
      );
      expect(line, contains('noiseSuppression(req=null'));
      expect(line, contains('autoGainControl(req=null'));
    });

    test('software の解決・実効状態を整形する', () {
      final line = formatAudioProcessingState(
        _state(
          echoCancellation: _component(
            requestedEnabled: true,
            requestedMode: lk.AudioProcessingMode.software,
            swResolved: true,
            swActive: true,
            effective: lk.AudioProcessingImplementation.software,
          ),
        ),
      );
      expect(
        line,
        contains(
          'echoCancellation(req=true/software sw=true/true '
          'hw=false/false/false eff=software)',
        ),
      );
    });

    test('softwareAndPlatform の実効状態を整形する', () {
      final line = formatAudioProcessingState(
        _state(
          echoCancellation: _component(
            requestedEnabled: true,
            requestedMode: lk.AudioProcessingMode.automatic,
            swResolved: true,
            swActive: true,
            hwAvailable: true,
            hwResolved: true,
            hwActive: true,
            effective: lk.AudioProcessingImplementation.softwareAndPlatform,
          ),
        ),
      );
      expect(line, contains('eff=softwareAndPlatform'));
    });

    test('disabled の状態を整形する', () {
      final line = formatAudioProcessingState(
        _state(
          echoCancellation: _component(
            requestedEnabled: false,
            requestedMode: lk.AudioProcessingMode.automatic,
            effective: lk.AudioProcessingImplementation.disabled,
          ),
        ),
      );
      expect(
        line,
        contains(
          'echoCancellation(req=false/automatic sw=false/false '
          'hw=false/false/false eff=disabled)',
        ),
      );
    });

    test('requested が null のコンポーネントを req=null と表示する', () {
      final line = formatAudioProcessingState(
        _state(
          noiseSuppression: _component(
            effective: lk.AudioProcessingImplementation.software,
          ),
        ),
      );
      expect(line, contains('noiseSuppression(req=null sw=false/false'));
    });

    test('hasAudioProcessingModule=false を表示する', () {
      final line = formatAudioProcessingState(
        _state(hasAudioProcessingModule: false),
      );
      expect(line, startsWith('hasAudioProcessingModule=false '));
    });
  });
}
