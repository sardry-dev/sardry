// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'whip_send_stats.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$WhipSendStats {


/// Create a copy of WhipSendStats
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WhipSendStatsCopyWith<WhipSendStats> get copyWith => _$WhipSendStatsCopyWithImpl<WhipSendStats>(this as WhipSendStats, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as WhipSendStats;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is WhipSendStats&&(identical(other.codecMime, _this.codecMime) || other.codecMime == _this.codecMime)&&(identical(other.encoderImplementation, _this.encoderImplementation) || other.encoderImplementation == _this.encoderImplementation)&&(identical(other.framesSent, _this.framesSent) || other.framesSent == _this.framesSent)&&(identical(other.framesPerSecond, _this.framesPerSecond) || other.framesPerSecond == _this.framesPerSecond)&&(identical(other.pliCount, _this.pliCount) || other.pliCount == _this.pliCount)&&(identical(other.firCount, _this.firCount) || other.firCount == _this.firCount)&&(identical(other.nackCount, _this.nackCount) || other.nackCount == _this.nackCount)&&(identical(other.retransmittedPacketsSent, _this.retransmittedPacketsSent) || other.retransmittedPacketsSent == _this.retransmittedPacketsSent)&&(identical(other.packetsSent, _this.packetsSent) || other.packetsSent == _this.packetsSent)&&(identical(other.bytesSent, _this.bytesSent) || other.bytesSent == _this.bytesSent)&&(identical(other.ssrc, _this.ssrc) || other.ssrc == _this.ssrc)&&(identical(other.active, _this.active) || other.active == _this.active)&&(identical(other.hugeFramesSent, _this.hugeFramesSent) || other.hugeFramesSent == _this.hugeFramesSent)&&(identical(other.targetBitrate, _this.targetBitrate) || other.targetBitrate == _this.targetBitrate));
}


@override
int get hashCode {
  final _this = this as WhipSendStats;
  return Object.hash(runtimeType,_this.codecMime,_this.encoderImplementation,_this.framesSent,_this.framesPerSecond,_this.pliCount,_this.firCount,_this.nackCount,_this.retransmittedPacketsSent,_this.packetsSent,_this.bytesSent,_this.ssrc,_this.active,_this.hugeFramesSent,_this.targetBitrate);
}

@override
String toString() {
  final _this = this as WhipSendStats;
  return 'WhipSendStats(codecMime: ${_this.codecMime}, encoderImplementation: ${_this.encoderImplementation}, framesSent: ${_this.framesSent}, framesPerSecond: ${_this.framesPerSecond}, pliCount: ${_this.pliCount}, firCount: ${_this.firCount}, nackCount: ${_this.nackCount}, retransmittedPacketsSent: ${_this.retransmittedPacketsSent}, packetsSent: ${_this.packetsSent}, bytesSent: ${_this.bytesSent}, ssrc: ${_this.ssrc}, active: ${_this.active}, hugeFramesSent: ${_this.hugeFramesSent}, targetBitrate: ${_this.targetBitrate})';
}


}

/// @nodoc
abstract mixin class $WhipSendStatsCopyWith<$Res>  {
  factory $WhipSendStatsCopyWith(WhipSendStats value, $Res Function(WhipSendStats) _then) = _$WhipSendStatsCopyWithImpl;
@useResult
$Res call({
 String? codecMime, String? encoderImplementation, int framesSent, double framesPerSecond, int pliCount, int firCount, int nackCount, int retransmittedPacketsSent, int hugeFramesSent, int packetsSent, int bytesSent, String? ssrc, bool? active, int? targetBitrate
});




}
/// @nodoc
class _$WhipSendStatsCopyWithImpl<$Res>
    implements $WhipSendStatsCopyWith<$Res> {
  _$WhipSendStatsCopyWithImpl(this._self, this._then);

  final WhipSendStats _self;
  final $Res Function(WhipSendStats) _then;

/// Create a copy of WhipSendStats
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? codecMime = freezed,Object? encoderImplementation = freezed,Object? framesSent = null,Object? framesPerSecond = null,Object? pliCount = null,Object? firCount = null,Object? nackCount = null,Object? retransmittedPacketsSent = null,Object? hugeFramesSent = null,Object? packetsSent = null,Object? bytesSent = null,Object? ssrc = freezed,Object? active = freezed,Object? targetBitrate = freezed,}) {
  return _then(WhipSendStats(
codecMime: freezed == codecMime ? _self.codecMime : codecMime // ignore: cast_nullable_to_non_nullable
as String?,encoderImplementation: freezed == encoderImplementation ? _self.encoderImplementation : encoderImplementation // ignore: cast_nullable_to_non_nullable
as String?,framesSent: null == framesSent ? _self.framesSent : framesSent // ignore: cast_nullable_to_non_nullable
as int,framesPerSecond: null == framesPerSecond ? _self.framesPerSecond : framesPerSecond // ignore: cast_nullable_to_non_nullable
as double,pliCount: null == pliCount ? _self.pliCount : pliCount // ignore: cast_nullable_to_non_nullable
as int,firCount: null == firCount ? _self.firCount : firCount // ignore: cast_nullable_to_non_nullable
as int,nackCount: null == nackCount ? _self.nackCount : nackCount // ignore: cast_nullable_to_non_nullable
as int,retransmittedPacketsSent: null == retransmittedPacketsSent ? _self.retransmittedPacketsSent : retransmittedPacketsSent // ignore: cast_nullable_to_non_nullable
as int,hugeFramesSent: null == hugeFramesSent ? _self.hugeFramesSent : hugeFramesSent // ignore: cast_nullable_to_non_nullable
as int,packetsSent: null == packetsSent ? _self.packetsSent : packetsSent // ignore: cast_nullable_to_non_nullable
as int,bytesSent: null == bytesSent ? _self.bytesSent : bytesSent // ignore: cast_nullable_to_non_nullable
as int,ssrc: freezed == ssrc ? _self.ssrc : ssrc // ignore: cast_nullable_to_non_nullable
as String?,active: freezed == active ? _self.active : active // ignore: cast_nullable_to_non_nullable
as bool?,targetBitrate: freezed == targetBitrate ? _self.targetBitrate : targetBitrate // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}

}


/// Adds pattern-matching-related methods to [WhipSendStats].
extension WhipSendStatsPatterns on WhipSendStats {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({required TResult orElse(),}){
final _that = this;
switch (_that) {
case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(){
final _that = this;
switch (_that) {
case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(){
final _that = this;
switch (_that) {
case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({required TResult orElse(),}) {final _that = this;
switch (_that) {
case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>() {final _that = this;
switch (_that) {
case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>() {final _that = this;
switch (_that) {
case _:
  return null;

}
}

}

// dart format on
