// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'chat_settings.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$ChatSettings {


/// Create a copy of ChatSettings
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ChatSettingsCopyWith<ChatSettings> get copyWith => _$ChatSettingsCopyWithImpl<ChatSettings>(this as ChatSettings, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ChatSettings;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ChatSettings&&(identical(other.sendKeyMode, _this.sendKeyMode) || other.sendKeyMode == _this.sendKeyMode)&&(identical(other.showThreadRepliesInTimeline, _this.showThreadRepliesInTimeline) || other.showThreadRepliesInTimeline == _this.showThreadRepliesInTimeline)&&(identical(other.showDetailedComposerPreview, _this.showDetailedComposerPreview) || other.showDetailedComposerPreview == _this.showDetailedComposerPreview));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ChatSettings;
  return Object.hash(runtimeType,_this.sendKeyMode,_this.showThreadRepliesInTimeline,_this.showDetailedComposerPreview);
}

@override
String toString() {
  final _this = this as ChatSettings;
  return 'ChatSettings(sendKeyMode: ${_this.sendKeyMode}, showThreadRepliesInTimeline: ${_this.showThreadRepliesInTimeline}, showDetailedComposerPreview: ${_this.showDetailedComposerPreview})';
}


}

/// @nodoc
abstract mixin class $ChatSettingsCopyWith<$Res>  {
  factory $ChatSettingsCopyWith(ChatSettings value, $Res Function(ChatSettings) _then) = _$ChatSettingsCopyWithImpl;
@useResult
$Res call({
 SendKeyMode sendKeyMode, bool showThreadRepliesInTimeline, bool showDetailedComposerPreview
});




}
/// @nodoc
class _$ChatSettingsCopyWithImpl<$Res>
    implements $ChatSettingsCopyWith<$Res> {
  _$ChatSettingsCopyWithImpl(this._self, this._then);

  final ChatSettings _self;
  final $Res Function(ChatSettings) _then;

/// Create a copy of ChatSettings
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? sendKeyMode = null,Object? showThreadRepliesInTimeline = null,Object? showDetailedComposerPreview = null,}) {
  return _then(ChatSettings(
sendKeyMode: null == sendKeyMode ? _self.sendKeyMode : sendKeyMode // ignore: cast_nullable_to_non_nullable
as SendKeyMode,showThreadRepliesInTimeline: null == showThreadRepliesInTimeline ? _self.showThreadRepliesInTimeline : showThreadRepliesInTimeline // ignore: cast_nullable_to_non_nullable
as bool,showDetailedComposerPreview: null == showDetailedComposerPreview ? _self.showDetailedComposerPreview : showDetailedComposerPreview // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [ChatSettings].
extension ChatSettingsPatterns on ChatSettings {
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
