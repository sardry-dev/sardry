// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'whip_providers.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$WhipRuntimeState {


/// Create a copy of WhipRuntimeState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WhipRuntimeStateCopyWith<WhipRuntimeState> get copyWith => _$WhipRuntimeStateCopyWithImpl<WhipRuntimeState>(this as WhipRuntimeState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as WhipRuntimeState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is WhipRuntimeState&&(identical(other.server, _this.server) || other.server == _this.server)&&(identical(other.session, _this.session) || other.session == _this.session)&&(identical(other.previewSource, _this.previewSource) || other.previewSource == _this.previewSource)&&(identical(other.shareActive, _this.shareActive) || other.shareActive == _this.shareActive)&&(identical(other.endedSeq, _this.endedSeq) || other.endedSeq == _this.endedSeq)&&(identical(other.endedReason, _this.endedReason) || other.endedReason == _this.endedReason));
}


@override
int get hashCode {
  final _this = this as WhipRuntimeState;
  return Object.hash(runtimeType,_this.server,_this.session,_this.previewSource,_this.shareActive,_this.endedSeq,_this.endedReason);
}

@override
String toString() {
  final _this = this as WhipRuntimeState;
  return 'WhipRuntimeState(server: ${_this.server}, session: ${_this.session}, previewSource: ${_this.previewSource}, shareActive: ${_this.shareActive}, endedSeq: ${_this.endedSeq}, endedReason: ${_this.endedReason})';
}


}

/// @nodoc
abstract mixin class $WhipRuntimeStateCopyWith<$Res>  {
  factory $WhipRuntimeStateCopyWith(WhipRuntimeState value, $Res Function(WhipRuntimeState) _then) = _$WhipRuntimeStateCopyWithImpl;
@useResult
$Res call({
 WhipServerState server, WhipState? session, WhipPreviewSource? previewSource, bool shareActive, int endedSeq, WhipEndReason? endedReason
});


$WhipServerStateCopyWith<$Res> get server;$WhipStateCopyWith<$Res>? get session;

}
/// @nodoc
class _$WhipRuntimeStateCopyWithImpl<$Res>
    implements $WhipRuntimeStateCopyWith<$Res> {
  _$WhipRuntimeStateCopyWithImpl(this._self, this._then);

  final WhipRuntimeState _self;
  final $Res Function(WhipRuntimeState) _then;

/// Create a copy of WhipRuntimeState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? server = null,Object? session = freezed,Object? previewSource = freezed,Object? shareActive = null,Object? endedSeq = null,Object? endedReason = freezed,}) {
  return _then(WhipRuntimeState(
server: null == server ? _self.server : server // ignore: cast_nullable_to_non_nullable
as WhipServerState,session: freezed == session ? _self.session : session // ignore: cast_nullable_to_non_nullable
as WhipState?,previewSource: freezed == previewSource ? _self.previewSource : previewSource // ignore: cast_nullable_to_non_nullable
as WhipPreviewSource?,shareActive: null == shareActive ? _self.shareActive : shareActive // ignore: cast_nullable_to_non_nullable
as bool,endedSeq: null == endedSeq ? _self.endedSeq : endedSeq // ignore: cast_nullable_to_non_nullable
as int,endedReason: freezed == endedReason ? _self.endedReason : endedReason // ignore: cast_nullable_to_non_nullable
as WhipEndReason?,
  ));
}
/// Create a copy of WhipRuntimeState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$WhipServerStateCopyWith<$Res> get server {
  
  return $WhipServerStateCopyWith<$Res>(_self.server, (value) {
    return _then(_self.copyWith(server: value));
  });
}/// Create a copy of WhipRuntimeState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$WhipStateCopyWith<$Res>? get session {
    if (_self.session == null) {
    return null;
  }

  return $WhipStateCopyWith<$Res>(_self.session!, (value) {
    return _then(_self.copyWith(session: value));
  });
}
}


/// Adds pattern-matching-related methods to [WhipRuntimeState].
extension WhipRuntimeStatePatterns on WhipRuntimeState {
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
