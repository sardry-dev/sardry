// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'emoji_item.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$EmojiItem {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EmojiItem);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'EmojiItem()';
}


}

/// @nodoc
class $EmojiItemCopyWith<$Res>  {
$EmojiItemCopyWith(EmojiItem _, $Res Function(EmojiItem) __);
}


/// Adds pattern-matching-related methods to [EmojiItem].
extension EmojiItemPatterns on EmojiItem {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( UnicodeEmojiItem value)?  unicode,TResult Function( CustomEmojiItem value)?  custom,required TResult orElse(),}){
final _that = this;
switch (_that) {
case UnicodeEmojiItem() when unicode != null:
return unicode(_that);case CustomEmojiItem() when custom != null:
return custom(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( UnicodeEmojiItem value)  unicode,required TResult Function( CustomEmojiItem value)  custom,}){
final _that = this;
switch (_that) {
case UnicodeEmojiItem():
return unicode(_that);case CustomEmojiItem():
return custom(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( UnicodeEmojiItem value)?  unicode,TResult? Function( CustomEmojiItem value)?  custom,}){
final _that = this;
switch (_that) {
case UnicodeEmojiItem() when unicode != null:
return unicode(_that);case CustomEmojiItem() when custom != null:
return custom(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( String emoji)?  unicode,TResult Function( String mxc,  String shortcode,  String? packSlug)?  custom,required TResult orElse(),}) {final _that = this;
switch (_that) {
case UnicodeEmojiItem() when unicode != null:
return unicode(_that.emoji);case CustomEmojiItem() when custom != null:
return custom(_that.mxc,_that.shortcode,_that.packSlug);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( String emoji)  unicode,required TResult Function( String mxc,  String shortcode,  String? packSlug)  custom,}) {final _that = this;
switch (_that) {
case UnicodeEmojiItem():
return unicode(_that.emoji);case CustomEmojiItem():
return custom(_that.mxc,_that.shortcode,_that.packSlug);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( String emoji)?  unicode,TResult? Function( String mxc,  String shortcode,  String? packSlug)?  custom,}) {final _that = this;
switch (_that) {
case UnicodeEmojiItem() when unicode != null:
return unicode(_that.emoji);case CustomEmojiItem() when custom != null:
return custom(_that.mxc,_that.shortcode,_that.packSlug);case _:
  return null;

}
}

}

/// @nodoc


class UnicodeEmojiItem extends EmojiItem {
  const UnicodeEmojiItem({required this.emoji}): super._();
  

 final  String emoji;

/// Create a copy of EmojiItem
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$UnicodeEmojiItemCopyWith<UnicodeEmojiItem> get copyWith => _$UnicodeEmojiItemCopyWithImpl<UnicodeEmojiItem>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is UnicodeEmojiItem&&(identical(other.emoji, emoji) || other.emoji == emoji));
}


@override
int get hashCode {
    return Object.hash(runtimeType,emoji);
}

@override
String toString() {
    return 'EmojiItem.unicode(emoji: $emoji)';
}


}

/// @nodoc
abstract mixin class $UnicodeEmojiItemCopyWith<$Res> implements $EmojiItemCopyWith<$Res> {
  factory $UnicodeEmojiItemCopyWith(UnicodeEmojiItem value, $Res Function(UnicodeEmojiItem) _then) = _$UnicodeEmojiItemCopyWithImpl;
@useResult
$Res call({
 String emoji
});




}
/// @nodoc
class _$UnicodeEmojiItemCopyWithImpl<$Res>
    implements $UnicodeEmojiItemCopyWith<$Res> {
  _$UnicodeEmojiItemCopyWithImpl(this._self, this._then);

  final UnicodeEmojiItem _self;
  final $Res Function(UnicodeEmojiItem) _then;

/// Create a copy of EmojiItem
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? emoji = null,}) {
  return _then(UnicodeEmojiItem(
emoji: null == emoji ? _self.emoji : emoji // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class CustomEmojiItem extends EmojiItem {
  const CustomEmojiItem({required this.mxc, required this.shortcode, this.packSlug}): super._();
  

 final  String mxc;
 final  String shortcode;
 final  String? packSlug;

/// Create a copy of EmojiItem
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CustomEmojiItemCopyWith<CustomEmojiItem> get copyWith => _$CustomEmojiItemCopyWithImpl<CustomEmojiItem>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is CustomEmojiItem&&(identical(other.mxc, mxc) || other.mxc == mxc)&&(identical(other.shortcode, shortcode) || other.shortcode == shortcode)&&(identical(other.packSlug, packSlug) || other.packSlug == packSlug));
}


@override
int get hashCode {
    return Object.hash(runtimeType,mxc,shortcode,packSlug);
}

@override
String toString() {
    return 'EmojiItem.custom(mxc: $mxc, shortcode: $shortcode, packSlug: $packSlug)';
}


}

/// @nodoc
abstract mixin class $CustomEmojiItemCopyWith<$Res> implements $EmojiItemCopyWith<$Res> {
  factory $CustomEmojiItemCopyWith(CustomEmojiItem value, $Res Function(CustomEmojiItem) _then) = _$CustomEmojiItemCopyWithImpl;
@useResult
$Res call({
 String mxc, String shortcode, String? packSlug
});




}
/// @nodoc
class _$CustomEmojiItemCopyWithImpl<$Res>
    implements $CustomEmojiItemCopyWith<$Res> {
  _$CustomEmojiItemCopyWithImpl(this._self, this._then);

  final CustomEmojiItem _self;
  final $Res Function(CustomEmojiItem) _then;

/// Create a copy of EmojiItem
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? mxc = null,Object? shortcode = null,Object? packSlug = freezed,}) {
  return _then(CustomEmojiItem(
mxc: null == mxc ? _self.mxc : mxc // ignore: cast_nullable_to_non_nullable
as String,shortcode: null == shortcode ? _self.shortcode : shortcode // ignore: cast_nullable_to_non_nullable
as String,packSlug: freezed == packSlug ? _self.packSlug : packSlug // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

// dart format on
