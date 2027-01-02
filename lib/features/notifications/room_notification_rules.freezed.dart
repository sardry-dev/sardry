// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'room_notification_rules.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$EffectiveRoomNotification {


/// Create a copy of EffectiveRoomNotification
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EffectiveRoomNotificationCopyWith<EffectiveRoomNotification> get copyWith => _$EffectiveRoomNotificationCopyWithImpl<EffectiveRoomNotification>(this as EffectiveRoomNotification, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as EffectiveRoomNotification;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is EffectiveRoomNotification&&(identical(other.roomLevel, _this.roomLevel) || other.roomLevel == _this.roomLevel)&&(identical(other.mutedBySpace, _this.mutedBySpace) || other.mutedBySpace == _this.mutedBySpace)&&(identical(other.mutedSpaceName, _this.mutedSpaceName) || other.mutedSpaceName == _this.mutedSpaceName));
}


@override
int get hashCode {
  final _this = this as EffectiveRoomNotification;
  return Object.hash(runtimeType,_this.roomLevel,_this.mutedBySpace,_this.mutedSpaceName);
}

@override
String toString() {
  final _this = this as EffectiveRoomNotification;
  return 'EffectiveRoomNotification(roomLevel: ${_this.roomLevel}, mutedBySpace: ${_this.mutedBySpace}, mutedSpaceName: ${_this.mutedSpaceName})';
}


}

/// @nodoc
abstract mixin class $EffectiveRoomNotificationCopyWith<$Res>  {
  factory $EffectiveRoomNotificationCopyWith(EffectiveRoomNotification value, $Res Function(EffectiveRoomNotification) _then) = _$EffectiveRoomNotificationCopyWithImpl;
@useResult
$Res call({
 RoomNotificationLevel roomLevel, bool mutedBySpace, String? mutedSpaceName
});




}
/// @nodoc
class _$EffectiveRoomNotificationCopyWithImpl<$Res>
    implements $EffectiveRoomNotificationCopyWith<$Res> {
  _$EffectiveRoomNotificationCopyWithImpl(this._self, this._then);

  final EffectiveRoomNotification _self;
  final $Res Function(EffectiveRoomNotification) _then;

/// Create a copy of EffectiveRoomNotification
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? roomLevel = null,Object? mutedBySpace = null,Object? mutedSpaceName = freezed,}) {
  return _then(EffectiveRoomNotification(
roomLevel: null == roomLevel ? _self.roomLevel : roomLevel // ignore: cast_nullable_to_non_nullable
as RoomNotificationLevel,mutedBySpace: null == mutedBySpace ? _self.mutedBySpace : mutedBySpace // ignore: cast_nullable_to_non_nullable
as bool,mutedSpaceName: freezed == mutedSpaceName ? _self.mutedSpaceName : mutedSpaceName // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [EffectiveRoomNotification].
extension EffectiveRoomNotificationPatterns on EffectiveRoomNotification {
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
