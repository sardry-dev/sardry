// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'emoji_deck_settings.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$EmojiDeckState {


/// Create a copy of EmojiDeckState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EmojiDeckStateCopyWith<EmojiDeckState> get copyWith => _$EmojiDeckStateCopyWithImpl<EmojiDeckState>(this as EmojiDeckState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as EmojiDeckState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is EmojiDeckState&&const DeepCollectionEquality().equals(other.deck, _this.deck)&&const DeepCollectionEquality().equals(other.recents, _this.recents));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as EmojiDeckState;
  return Object.hash(runtimeType,const DeepCollectionEquality().hash(_this.deck),const DeepCollectionEquality().hash(_this.recents));
}

@override
String toString() {
  final _this = this as EmojiDeckState;
  return 'EmojiDeckState(deck: ${_this.deck}, recents: ${_this.recents})';
}


}

/// @nodoc
abstract mixin class $EmojiDeckStateCopyWith<$Res>  {
  factory $EmojiDeckStateCopyWith(EmojiDeckState value, $Res Function(EmojiDeckState) _then) = _$EmojiDeckStateCopyWithImpl;
@useResult
$Res call({
 List<EmojiItem> deck, List<EmojiItem> recents
});




}
/// @nodoc
class _$EmojiDeckStateCopyWithImpl<$Res>
    implements $EmojiDeckStateCopyWith<$Res> {
  _$EmojiDeckStateCopyWithImpl(this._self, this._then);

  final EmojiDeckState _self;
  final $Res Function(EmojiDeckState) _then;

/// Create a copy of EmojiDeckState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? deck = null,Object? recents = null,}) {
  return _then(EmojiDeckState(
deck: null == deck ? _self.deck : deck // ignore: cast_nullable_to_non_nullable
as List<EmojiItem>,recents: null == recents ? _self.recents : recents // ignore: cast_nullable_to_non_nullable
as List<EmojiItem>,
  ));
}

}


/// Adds pattern-matching-related methods to [EmojiDeckState].
extension EmojiDeckStatePatterns on EmojiDeckState {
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
