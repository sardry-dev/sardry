// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'background_fetch_models.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$BackgroundFetchStatus {

 bool get enabled; int get intervalMinutes; int get nextScheduledAtMs; int get lastSyncAtMs; int get consecutiveFailures; bool get loggedIn; bool get notificationsEnabled; bool get ignoringBatteryOptimizations; bool get notificationsPermissionGranted;
/// Create a copy of BackgroundFetchStatus
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BackgroundFetchStatusCopyWith<BackgroundFetchStatus> get copyWith => _$BackgroundFetchStatusCopyWithImpl<BackgroundFetchStatus>(this as BackgroundFetchStatus, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as BackgroundFetchStatus;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is BackgroundFetchStatus&&(identical(other.enabled, _this.enabled) || other.enabled == _this.enabled)&&(identical(other.intervalMinutes, _this.intervalMinutes) || other.intervalMinutes == _this.intervalMinutes)&&(identical(other.nextScheduledAtMs, _this.nextScheduledAtMs) || other.nextScheduledAtMs == _this.nextScheduledAtMs)&&(identical(other.lastSyncAtMs, _this.lastSyncAtMs) || other.lastSyncAtMs == _this.lastSyncAtMs)&&(identical(other.consecutiveFailures, _this.consecutiveFailures) || other.consecutiveFailures == _this.consecutiveFailures)&&(identical(other.loggedIn, _this.loggedIn) || other.loggedIn == _this.loggedIn)&&(identical(other.notificationsEnabled, _this.notificationsEnabled) || other.notificationsEnabled == _this.notificationsEnabled)&&(identical(other.ignoringBatteryOptimizations, _this.ignoringBatteryOptimizations) || other.ignoringBatteryOptimizations == _this.ignoringBatteryOptimizations)&&(identical(other.notificationsPermissionGranted, _this.notificationsPermissionGranted) || other.notificationsPermissionGranted == _this.notificationsPermissionGranted));
}


@override
int get hashCode {
  final _this = this as BackgroundFetchStatus;
  return Object.hash(runtimeType,_this.enabled,_this.intervalMinutes,_this.nextScheduledAtMs,_this.lastSyncAtMs,_this.consecutiveFailures,_this.loggedIn,_this.notificationsEnabled,_this.ignoringBatteryOptimizations,_this.notificationsPermissionGranted);
}

@override
String toString() {
  final _this = this as BackgroundFetchStatus;
  return 'BackgroundFetchStatus(enabled: ${_this.enabled}, intervalMinutes: ${_this.intervalMinutes}, nextScheduledAtMs: ${_this.nextScheduledAtMs}, lastSyncAtMs: ${_this.lastSyncAtMs}, consecutiveFailures: ${_this.consecutiveFailures}, loggedIn: ${_this.loggedIn}, notificationsEnabled: ${_this.notificationsEnabled}, ignoringBatteryOptimizations: ${_this.ignoringBatteryOptimizations}, notificationsPermissionGranted: ${_this.notificationsPermissionGranted})';
}


}

/// @nodoc
abstract mixin class $BackgroundFetchStatusCopyWith<$Res>  {
  factory $BackgroundFetchStatusCopyWith(BackgroundFetchStatus value, $Res Function(BackgroundFetchStatus) _then) = _$BackgroundFetchStatusCopyWithImpl;
@useResult
$Res call({
 bool enabled, int intervalMinutes, int nextScheduledAtMs, int lastSyncAtMs, int consecutiveFailures, bool loggedIn, bool notificationsEnabled, bool ignoringBatteryOptimizations, bool notificationsPermissionGranted
});




}
/// @nodoc
class _$BackgroundFetchStatusCopyWithImpl<$Res>
    implements $BackgroundFetchStatusCopyWith<$Res> {
  _$BackgroundFetchStatusCopyWithImpl(this._self, this._then);

  final BackgroundFetchStatus _self;
  final $Res Function(BackgroundFetchStatus) _then;

/// Create a copy of BackgroundFetchStatus
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? enabled = null,Object? intervalMinutes = null,Object? nextScheduledAtMs = null,Object? lastSyncAtMs = null,Object? consecutiveFailures = null,Object? loggedIn = null,Object? notificationsEnabled = null,Object? ignoringBatteryOptimizations = null,Object? notificationsPermissionGranted = null,}) {
  return _then(BackgroundFetchStatus(
enabled: null == enabled ? _self.enabled : enabled // ignore: cast_nullable_to_non_nullable
as bool,intervalMinutes: null == intervalMinutes ? _self.intervalMinutes : intervalMinutes // ignore: cast_nullable_to_non_nullable
as int,nextScheduledAtMs: null == nextScheduledAtMs ? _self.nextScheduledAtMs : nextScheduledAtMs // ignore: cast_nullable_to_non_nullable
as int,lastSyncAtMs: null == lastSyncAtMs ? _self.lastSyncAtMs : lastSyncAtMs // ignore: cast_nullable_to_non_nullable
as int,consecutiveFailures: null == consecutiveFailures ? _self.consecutiveFailures : consecutiveFailures // ignore: cast_nullable_to_non_nullable
as int,loggedIn: null == loggedIn ? _self.loggedIn : loggedIn // ignore: cast_nullable_to_non_nullable
as bool,notificationsEnabled: null == notificationsEnabled ? _self.notificationsEnabled : notificationsEnabled // ignore: cast_nullable_to_non_nullable
as bool,ignoringBatteryOptimizations: null == ignoringBatteryOptimizations ? _self.ignoringBatteryOptimizations : ignoringBatteryOptimizations // ignore: cast_nullable_to_non_nullable
as bool,notificationsPermissionGranted: null == notificationsPermissionGranted ? _self.notificationsPermissionGranted : notificationsPermissionGranted // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [BackgroundFetchStatus].
extension BackgroundFetchStatusPatterns on BackgroundFetchStatus {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _BackgroundFetchStatus value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _BackgroundFetchStatus() when $default != null:
return $default(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _BackgroundFetchStatus value)  $default,){
final _that = this;
switch (_that) {
case _BackgroundFetchStatus():
return $default(_that);case _:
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _BackgroundFetchStatus value)?  $default,){
final _that = this;
switch (_that) {
case _BackgroundFetchStatus() when $default != null:
return $default(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( bool enabled,  int intervalMinutes,  int nextScheduledAtMs,  int lastSyncAtMs,  int consecutiveFailures,  bool loggedIn,  bool notificationsEnabled,  bool ignoringBatteryOptimizations,  bool notificationsPermissionGranted)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _BackgroundFetchStatus() when $default != null:
return $default(_that.enabled,_that.intervalMinutes,_that.nextScheduledAtMs,_that.lastSyncAtMs,_that.consecutiveFailures,_that.loggedIn,_that.notificationsEnabled,_that.ignoringBatteryOptimizations,_that.notificationsPermissionGranted);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( bool enabled,  int intervalMinutes,  int nextScheduledAtMs,  int lastSyncAtMs,  int consecutiveFailures,  bool loggedIn,  bool notificationsEnabled,  bool ignoringBatteryOptimizations,  bool notificationsPermissionGranted)  $default,) {final _that = this;
switch (_that) {
case _BackgroundFetchStatus():
return $default(_that.enabled,_that.intervalMinutes,_that.nextScheduledAtMs,_that.lastSyncAtMs,_that.consecutiveFailures,_that.loggedIn,_that.notificationsEnabled,_that.ignoringBatteryOptimizations,_that.notificationsPermissionGranted);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( bool enabled,  int intervalMinutes,  int nextScheduledAtMs,  int lastSyncAtMs,  int consecutiveFailures,  bool loggedIn,  bool notificationsEnabled,  bool ignoringBatteryOptimizations,  bool notificationsPermissionGranted)?  $default,) {final _that = this;
switch (_that) {
case _BackgroundFetchStatus() when $default != null:
return $default(_that.enabled,_that.intervalMinutes,_that.nextScheduledAtMs,_that.lastSyncAtMs,_that.consecutiveFailures,_that.loggedIn,_that.notificationsEnabled,_that.ignoringBatteryOptimizations,_that.notificationsPermissionGranted);case _:
  return null;

}
}

}

/// @nodoc


class _BackgroundFetchStatus implements BackgroundFetchStatus {
  const _BackgroundFetchStatus({this.enabled = false, this.intervalMinutes = 30, this.nextScheduledAtMs = 0, this.lastSyncAtMs = 0, this.consecutiveFailures = 0, this.loggedIn = false, this.notificationsEnabled = true, this.ignoringBatteryOptimizations = false, this.notificationsPermissionGranted = true});
  

@override@JsonKey() final  bool enabled;
@override@JsonKey() final  int intervalMinutes;
@override@JsonKey() final  int nextScheduledAtMs;
@override@JsonKey() final  int lastSyncAtMs;
@override@JsonKey() final  int consecutiveFailures;
@override@JsonKey() final  bool loggedIn;
@override@JsonKey() final  bool notificationsEnabled;
@override@JsonKey() final  bool ignoringBatteryOptimizations;
@override@JsonKey() final  bool notificationsPermissionGranted;

/// Create a copy of BackgroundFetchStatus
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$BackgroundFetchStatusCopyWith<_BackgroundFetchStatus> get copyWith => __$BackgroundFetchStatusCopyWithImpl<_BackgroundFetchStatus>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _BackgroundFetchStatus&&(identical(other.enabled, enabled) || other.enabled == enabled)&&(identical(other.intervalMinutes, intervalMinutes) || other.intervalMinutes == intervalMinutes)&&(identical(other.nextScheduledAtMs, nextScheduledAtMs) || other.nextScheduledAtMs == nextScheduledAtMs)&&(identical(other.lastSyncAtMs, lastSyncAtMs) || other.lastSyncAtMs == lastSyncAtMs)&&(identical(other.consecutiveFailures, consecutiveFailures) || other.consecutiveFailures == consecutiveFailures)&&(identical(other.loggedIn, loggedIn) || other.loggedIn == loggedIn)&&(identical(other.notificationsEnabled, notificationsEnabled) || other.notificationsEnabled == notificationsEnabled)&&(identical(other.ignoringBatteryOptimizations, ignoringBatteryOptimizations) || other.ignoringBatteryOptimizations == ignoringBatteryOptimizations)&&(identical(other.notificationsPermissionGranted, notificationsPermissionGranted) || other.notificationsPermissionGranted == notificationsPermissionGranted));
}


@override
int get hashCode {
    return Object.hash(runtimeType,enabled,intervalMinutes,nextScheduledAtMs,lastSyncAtMs,consecutiveFailures,loggedIn,notificationsEnabled,ignoringBatteryOptimizations,notificationsPermissionGranted);
}

@override
String toString() {
    return 'BackgroundFetchStatus(enabled: $enabled, intervalMinutes: $intervalMinutes, nextScheduledAtMs: $nextScheduledAtMs, lastSyncAtMs: $lastSyncAtMs, consecutiveFailures: $consecutiveFailures, loggedIn: $loggedIn, notificationsEnabled: $notificationsEnabled, ignoringBatteryOptimizations: $ignoringBatteryOptimizations, notificationsPermissionGranted: $notificationsPermissionGranted)';
}


}

/// @nodoc
abstract mixin class _$BackgroundFetchStatusCopyWith<$Res> implements $BackgroundFetchStatusCopyWith<$Res> {
  factory _$BackgroundFetchStatusCopyWith(_BackgroundFetchStatus value, $Res Function(_BackgroundFetchStatus) _then) = __$BackgroundFetchStatusCopyWithImpl;
@override @useResult
$Res call({
 bool enabled, int intervalMinutes, int nextScheduledAtMs, int lastSyncAtMs, int consecutiveFailures, bool loggedIn, bool notificationsEnabled, bool ignoringBatteryOptimizations, bool notificationsPermissionGranted
});




}
/// @nodoc
class __$BackgroundFetchStatusCopyWithImpl<$Res>
    implements _$BackgroundFetchStatusCopyWith<$Res> {
  __$BackgroundFetchStatusCopyWithImpl(this._self, this._then);

  final _BackgroundFetchStatus _self;
  final $Res Function(_BackgroundFetchStatus) _then;

/// Create a copy of BackgroundFetchStatus
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? enabled = null,Object? intervalMinutes = null,Object? nextScheduledAtMs = null,Object? lastSyncAtMs = null,Object? consecutiveFailures = null,Object? loggedIn = null,Object? notificationsEnabled = null,Object? ignoringBatteryOptimizations = null,Object? notificationsPermissionGranted = null,}) {
  return _then(_BackgroundFetchStatus(
enabled: null == enabled ? _self.enabled : enabled // ignore: cast_nullable_to_non_nullable
as bool,intervalMinutes: null == intervalMinutes ? _self.intervalMinutes : intervalMinutes // ignore: cast_nullable_to_non_nullable
as int,nextScheduledAtMs: null == nextScheduledAtMs ? _self.nextScheduledAtMs : nextScheduledAtMs // ignore: cast_nullable_to_non_nullable
as int,lastSyncAtMs: null == lastSyncAtMs ? _self.lastSyncAtMs : lastSyncAtMs // ignore: cast_nullable_to_non_nullable
as int,consecutiveFailures: null == consecutiveFailures ? _self.consecutiveFailures : consecutiveFailures // ignore: cast_nullable_to_non_nullable
as int,loggedIn: null == loggedIn ? _self.loggedIn : loggedIn // ignore: cast_nullable_to_non_nullable
as bool,notificationsEnabled: null == notificationsEnabled ? _self.notificationsEnabled : notificationsEnabled // ignore: cast_nullable_to_non_nullable
as bool,ignoringBatteryOptimizations: null == ignoringBatteryOptimizations ? _self.ignoringBatteryOptimizations : ignoringBatteryOptimizations // ignore: cast_nullable_to_non_nullable
as bool,notificationsPermissionGranted: null == notificationsPermissionGranted ? _self.notificationsPermissionGranted : notificationsPermissionGranted // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

// dart format on
