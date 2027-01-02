// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'camera_picker_state.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$CameraDevicesState {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is CameraDevicesState);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'CameraDevicesState()';
}


}

/// @nodoc
class $CameraDevicesStateCopyWith<$Res>  {
$CameraDevicesStateCopyWith(CameraDevicesState _, $Res Function(CameraDevicesState) __);
}


/// Adds pattern-matching-related methods to [CameraDevicesState].
extension CameraDevicesStatePatterns on CameraDevicesState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( CameraDevicesLoading value)?  loading,TResult Function( CameraDevicesReady value)?  ready,TResult Function( CameraDevicesFailed value)?  failed,required TResult orElse(),}){
final _that = this;
switch (_that) {
case CameraDevicesLoading() when loading != null:
return loading(_that);case CameraDevicesReady() when ready != null:
return ready(_that);case CameraDevicesFailed() when failed != null:
return failed(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( CameraDevicesLoading value)  loading,required TResult Function( CameraDevicesReady value)  ready,required TResult Function( CameraDevicesFailed value)  failed,}){
final _that = this;
switch (_that) {
case CameraDevicesLoading():
return loading(_that);case CameraDevicesReady():
return ready(_that);case CameraDevicesFailed():
return failed(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( CameraDevicesLoading value)?  loading,TResult? Function( CameraDevicesReady value)?  ready,TResult? Function( CameraDevicesFailed value)?  failed,}){
final _that = this;
switch (_that) {
case CameraDevicesLoading() when loading != null:
return loading(_that);case CameraDevicesReady() when ready != null:
return ready(_that);case CameraDevicesFailed() when failed != null:
return failed(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  loading,TResult Function( List<VoiceVideoDevice> videoDevices,  List<VoiceVideoDevice> audioDevices)?  ready,TResult Function( Object error)?  failed,required TResult orElse(),}) {final _that = this;
switch (_that) {
case CameraDevicesLoading() when loading != null:
return loading();case CameraDevicesReady() when ready != null:
return ready(_that.videoDevices,_that.audioDevices);case CameraDevicesFailed() when failed != null:
return failed(_that.error);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  loading,required TResult Function( List<VoiceVideoDevice> videoDevices,  List<VoiceVideoDevice> audioDevices)  ready,required TResult Function( Object error)  failed,}) {final _that = this;
switch (_that) {
case CameraDevicesLoading():
return loading();case CameraDevicesReady():
return ready(_that.videoDevices,_that.audioDevices);case CameraDevicesFailed():
return failed(_that.error);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  loading,TResult? Function( List<VoiceVideoDevice> videoDevices,  List<VoiceVideoDevice> audioDevices)?  ready,TResult? Function( Object error)?  failed,}) {final _that = this;
switch (_that) {
case CameraDevicesLoading() when loading != null:
return loading();case CameraDevicesReady() when ready != null:
return ready(_that.videoDevices,_that.audioDevices);case CameraDevicesFailed() when failed != null:
return failed(_that.error);case _:
  return null;

}
}

}

/// @nodoc


class CameraDevicesLoading implements CameraDevicesState {
  const CameraDevicesLoading();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is CameraDevicesLoading);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'CameraDevicesState.loading()';
}


}




/// @nodoc


class CameraDevicesReady implements CameraDevicesState {
  const CameraDevicesReady( List<VoiceVideoDevice> videoDevices,  List<VoiceVideoDevice> audioDevices): _videoDevices = videoDevices,_audioDevices = audioDevices;
  

 final  List<VoiceVideoDevice> _videoDevices;
 List<VoiceVideoDevice> get videoDevices {
  if (_videoDevices is EqualUnmodifiableListView) return _videoDevices;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_videoDevices);
}

 final  List<VoiceVideoDevice> _audioDevices;
 List<VoiceVideoDevice> get audioDevices {
  if (_audioDevices is EqualUnmodifiableListView) return _audioDevices;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_audioDevices);
}


/// Create a copy of CameraDevicesState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CameraDevicesReadyCopyWith<CameraDevicesReady> get copyWith => _$CameraDevicesReadyCopyWithImpl<CameraDevicesReady>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is CameraDevicesReady&&const DeepCollectionEquality().equals(other.videoDevices, _videoDevices)&&const DeepCollectionEquality().equals(other.audioDevices, _audioDevices));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_videoDevices),const DeepCollectionEquality().hash(_audioDevices));
}

@override
String toString() {
    return 'CameraDevicesState.ready(videoDevices: $videoDevices, audioDevices: $audioDevices)';
}


}

/// @nodoc
abstract mixin class $CameraDevicesReadyCopyWith<$Res> implements $CameraDevicesStateCopyWith<$Res> {
  factory $CameraDevicesReadyCopyWith(CameraDevicesReady value, $Res Function(CameraDevicesReady) _then) = _$CameraDevicesReadyCopyWithImpl;
@useResult
$Res call({
 List<VoiceVideoDevice> videoDevices, List<VoiceVideoDevice> audioDevices
});




}
/// @nodoc
class _$CameraDevicesReadyCopyWithImpl<$Res>
    implements $CameraDevicesReadyCopyWith<$Res> {
  _$CameraDevicesReadyCopyWithImpl(this._self, this._then);

  final CameraDevicesReady _self;
  final $Res Function(CameraDevicesReady) _then;

/// Create a copy of CameraDevicesState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? videoDevices = null,Object? audioDevices = null,}) {
  return _then(CameraDevicesReady(
null == videoDevices ? _self._videoDevices : videoDevices // ignore: cast_nullable_to_non_nullable
as List<VoiceVideoDevice>,null == audioDevices ? _self._audioDevices : audioDevices // ignore: cast_nullable_to_non_nullable
as List<VoiceVideoDevice>,
  ));
}


}

/// @nodoc


class CameraDevicesFailed implements CameraDevicesState {
  const CameraDevicesFailed(this.error);
  

 final  Object error;

/// Create a copy of CameraDevicesState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CameraDevicesFailedCopyWith<CameraDevicesFailed> get copyWith => _$CameraDevicesFailedCopyWithImpl<CameraDevicesFailed>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is CameraDevicesFailed&&const DeepCollectionEquality().equals(other.error, error));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(error));
}

@override
String toString() {
    return 'CameraDevicesState.failed(error: $error)';
}


}

/// @nodoc
abstract mixin class $CameraDevicesFailedCopyWith<$Res> implements $CameraDevicesStateCopyWith<$Res> {
  factory $CameraDevicesFailedCopyWith(CameraDevicesFailed value, $Res Function(CameraDevicesFailed) _then) = _$CameraDevicesFailedCopyWithImpl;
@useResult
$Res call({
 Object error
});




}
/// @nodoc
class _$CameraDevicesFailedCopyWithImpl<$Res>
    implements $CameraDevicesFailedCopyWith<$Res> {
  _$CameraDevicesFailedCopyWithImpl(this._self, this._then);

  final CameraDevicesFailed _self;
  final $Res Function(CameraDevicesFailed) _then;

/// Create a copy of CameraDevicesState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? error = null,}) {
  return _then(CameraDevicesFailed(
null == error ? _self.error : error ,
  ));
}


}

/// @nodoc
mixin _$CameraPreviewState {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is CameraPreviewState);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'CameraPreviewState()';
}


}

/// @nodoc
class $CameraPreviewStateCopyWith<$Res>  {
$CameraPreviewStateCopyWith(CameraPreviewState _, $Res Function(CameraPreviewState) __);
}


/// Adds pattern-matching-related methods to [CameraPreviewState].
extension CameraPreviewStatePatterns on CameraPreviewState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( CameraPreviewLoading value)?  loading,TResult Function( CameraPreviewReady value)?  ready,TResult Function( CameraPreviewFailed value)?  failed,required TResult orElse(),}){
final _that = this;
switch (_that) {
case CameraPreviewLoading() when loading != null:
return loading(_that);case CameraPreviewReady() when ready != null:
return ready(_that);case CameraPreviewFailed() when failed != null:
return failed(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( CameraPreviewLoading value)  loading,required TResult Function( CameraPreviewReady value)  ready,required TResult Function( CameraPreviewFailed value)  failed,}){
final _that = this;
switch (_that) {
case CameraPreviewLoading():
return loading(_that);case CameraPreviewReady():
return ready(_that);case CameraPreviewFailed():
return failed(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( CameraPreviewLoading value)?  loading,TResult? Function( CameraPreviewReady value)?  ready,TResult? Function( CameraPreviewFailed value)?  failed,}){
final _that = this;
switch (_that) {
case CameraPreviewLoading() when loading != null:
return loading(_that);case CameraPreviewReady() when ready != null:
return ready(_that);case CameraPreviewFailed() when failed != null:
return failed(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  loading,TResult Function( lk.LocalVideoTrack track,  VoiceVideoDevice? device)?  ready,TResult Function( Object error)?  failed,required TResult orElse(),}) {final _that = this;
switch (_that) {
case CameraPreviewLoading() when loading != null:
return loading();case CameraPreviewReady() when ready != null:
return ready(_that.track,_that.device);case CameraPreviewFailed() when failed != null:
return failed(_that.error);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  loading,required TResult Function( lk.LocalVideoTrack track,  VoiceVideoDevice? device)  ready,required TResult Function( Object error)  failed,}) {final _that = this;
switch (_that) {
case CameraPreviewLoading():
return loading();case CameraPreviewReady():
return ready(_that.track,_that.device);case CameraPreviewFailed():
return failed(_that.error);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  loading,TResult? Function( lk.LocalVideoTrack track,  VoiceVideoDevice? device)?  ready,TResult? Function( Object error)?  failed,}) {final _that = this;
switch (_that) {
case CameraPreviewLoading() when loading != null:
return loading();case CameraPreviewReady() when ready != null:
return ready(_that.track,_that.device);case CameraPreviewFailed() when failed != null:
return failed(_that.error);case _:
  return null;

}
}

}

/// @nodoc


class CameraPreviewLoading implements CameraPreviewState {
  const CameraPreviewLoading();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is CameraPreviewLoading);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'CameraPreviewState.loading()';
}


}




/// @nodoc


class CameraPreviewReady implements CameraPreviewState {
  const CameraPreviewReady(this.track, {this.device});
  

 final  lk.LocalVideoTrack track;
 final  VoiceVideoDevice? device;

/// Create a copy of CameraPreviewState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CameraPreviewReadyCopyWith<CameraPreviewReady> get copyWith => _$CameraPreviewReadyCopyWithImpl<CameraPreviewReady>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is CameraPreviewReady&&(identical(other.track, track) || other.track == track)&&(identical(other.device, device) || other.device == device));
}


@override
int get hashCode {
    return Object.hash(runtimeType,track,device);
}

@override
String toString() {
    return 'CameraPreviewState.ready(track: $track, device: $device)';
}


}

/// @nodoc
abstract mixin class $CameraPreviewReadyCopyWith<$Res> implements $CameraPreviewStateCopyWith<$Res> {
  factory $CameraPreviewReadyCopyWith(CameraPreviewReady value, $Res Function(CameraPreviewReady) _then) = _$CameraPreviewReadyCopyWithImpl;
@useResult
$Res call({
 lk.LocalVideoTrack track, VoiceVideoDevice? device
});




}
/// @nodoc
class _$CameraPreviewReadyCopyWithImpl<$Res>
    implements $CameraPreviewReadyCopyWith<$Res> {
  _$CameraPreviewReadyCopyWithImpl(this._self, this._then);

  final CameraPreviewReady _self;
  final $Res Function(CameraPreviewReady) _then;

/// Create a copy of CameraPreviewState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? track = null,Object? device = freezed,}) {
  return _then(CameraPreviewReady(
null == track ? _self.track : track // ignore: cast_nullable_to_non_nullable
as lk.LocalVideoTrack,device: freezed == device ? _self.device : device // ignore: cast_nullable_to_non_nullable
as VoiceVideoDevice?,
  ));
}


}

/// @nodoc


class CameraPreviewFailed implements CameraPreviewState {
  const CameraPreviewFailed(this.error);
  

 final  Object error;

/// Create a copy of CameraPreviewState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CameraPreviewFailedCopyWith<CameraPreviewFailed> get copyWith => _$CameraPreviewFailedCopyWithImpl<CameraPreviewFailed>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is CameraPreviewFailed&&const DeepCollectionEquality().equals(other.error, error));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(error));
}

@override
String toString() {
    return 'CameraPreviewState.failed(error: $error)';
}


}

/// @nodoc
abstract mixin class $CameraPreviewFailedCopyWith<$Res> implements $CameraPreviewStateCopyWith<$Res> {
  factory $CameraPreviewFailedCopyWith(CameraPreviewFailed value, $Res Function(CameraPreviewFailed) _then) = _$CameraPreviewFailedCopyWithImpl;
@useResult
$Res call({
 Object error
});




}
/// @nodoc
class _$CameraPreviewFailedCopyWithImpl<$Res>
    implements $CameraPreviewFailedCopyWith<$Res> {
  _$CameraPreviewFailedCopyWithImpl(this._self, this._then);

  final CameraPreviewFailed _self;
  final $Res Function(CameraPreviewFailed) _then;

/// Create a copy of CameraPreviewState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? error = null,}) {
  return _then(CameraPreviewFailed(
null == error ? _self.error : error ,
  ));
}


}

/// @nodoc
mixin _$CameraPickerState {


/// Create a copy of CameraPickerState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CameraPickerStateCopyWith<CameraPickerState> get copyWith => _$CameraPickerStateCopyWithImpl<CameraPickerState>(this as CameraPickerState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as CameraPickerState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CameraPickerState&&(identical(other.devicesState, _this.devicesState) || other.devicesState == _this.devicesState)&&(identical(other.previewState, _this.previewState) || other.previewState == _this.previewState));
}


@override
int get hashCode {
  final _this = this as CameraPickerState;
  return Object.hash(runtimeType,_this.devicesState,_this.previewState);
}

@override
String toString() {
  final _this = this as CameraPickerState;
  return 'CameraPickerState(devicesState: ${_this.devicesState}, previewState: ${_this.previewState})';
}


}

/// @nodoc
abstract mixin class $CameraPickerStateCopyWith<$Res>  {
  factory $CameraPickerStateCopyWith(CameraPickerState value, $Res Function(CameraPickerState) _then) = _$CameraPickerStateCopyWithImpl;
@useResult
$Res call({
 CameraDevicesState devicesState, CameraPreviewState previewState
});


$CameraDevicesStateCopyWith<$Res> get devicesState;$CameraPreviewStateCopyWith<$Res> get previewState;

}
/// @nodoc
class _$CameraPickerStateCopyWithImpl<$Res>
    implements $CameraPickerStateCopyWith<$Res> {
  _$CameraPickerStateCopyWithImpl(this._self, this._then);

  final CameraPickerState _self;
  final $Res Function(CameraPickerState) _then;

/// Create a copy of CameraPickerState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? devicesState = null,Object? previewState = null,}) {
  return _then(CameraPickerState(
devicesState: null == devicesState ? _self.devicesState : devicesState // ignore: cast_nullable_to_non_nullable
as CameraDevicesState,previewState: null == previewState ? _self.previewState : previewState // ignore: cast_nullable_to_non_nullable
as CameraPreviewState,
  ));
}
/// Create a copy of CameraPickerState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$CameraDevicesStateCopyWith<$Res> get devicesState {
  
  return $CameraDevicesStateCopyWith<$Res>(_self.devicesState, (value) {
    return _then(_self.copyWith(devicesState: value));
  });
}/// Create a copy of CameraPickerState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$CameraPreviewStateCopyWith<$Res> get previewState {
  
  return $CameraPreviewStateCopyWith<$Res>(_self.previewState, (value) {
    return _then(_self.copyWith(previewState: value));
  });
}
}


/// Adds pattern-matching-related methods to [CameraPickerState].
extension CameraPickerStatePatterns on CameraPickerState {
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
