// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'whip_models.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$WhipConfig {


/// Create a copy of WhipConfig
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WhipConfigCopyWith<WhipConfig> get copyWith => _$WhipConfigCopyWithImpl<WhipConfig>(this as WhipConfig, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as WhipConfig;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is WhipConfig&&(identical(other.port, _this.port) || other.port == _this.port)&&(identical(other.token, _this.token) || other.token == _this.token));
}


@override
int get hashCode {
  final _this = this as WhipConfig;
  return Object.hash(runtimeType,_this.port,_this.token);
}



}

/// @nodoc
abstract mixin class $WhipConfigCopyWith<$Res>  {
  factory $WhipConfigCopyWith(WhipConfig value, $Res Function(WhipConfig) _then) = _$WhipConfigCopyWithImpl;
@useResult
$Res call({
 int port, String token
});




}
/// @nodoc
class _$WhipConfigCopyWithImpl<$Res>
    implements $WhipConfigCopyWith<$Res> {
  _$WhipConfigCopyWithImpl(this._self, this._then);

  final WhipConfig _self;
  final $Res Function(WhipConfig) _then;

/// Create a copy of WhipConfig
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? port = null,Object? token = null,}) {
  return _then(WhipConfig(
port: null == port ? _self.port : port // ignore: cast_nullable_to_non_nullable
as int,token: null == token ? _self.token : token // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [WhipConfig].
extension WhipConfigPatterns on WhipConfig {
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

/// @nodoc
mixin _$WhipState {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is WhipState);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'WhipState()';
}


}

/// @nodoc
class $WhipStateCopyWith<$Res>  {
$WhipStateCopyWith(WhipState _, $Res Function(WhipState) __);
}


/// Adds pattern-matching-related methods to [WhipState].
extension WhipStatePatterns on WhipState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( WhipStateIdle value)?  idle,TResult Function( WhipStateConnecting value)?  connecting,TResult Function( WhipStateConnected value)?  connected,TResult Function( WhipStateStreaming value)?  streaming,TResult Function( WhipStateEnded value)?  ended,required TResult orElse(),}){
final _that = this;
switch (_that) {
case WhipStateIdle() when idle != null:
return idle(_that);case WhipStateConnecting() when connecting != null:
return connecting(_that);case WhipStateConnected() when connected != null:
return connected(_that);case WhipStateStreaming() when streaming != null:
return streaming(_that);case WhipStateEnded() when ended != null:
return ended(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( WhipStateIdle value)  idle,required TResult Function( WhipStateConnecting value)  connecting,required TResult Function( WhipStateConnected value)  connected,required TResult Function( WhipStateStreaming value)  streaming,required TResult Function( WhipStateEnded value)  ended,}){
final _that = this;
switch (_that) {
case WhipStateIdle():
return idle(_that);case WhipStateConnecting():
return connecting(_that);case WhipStateConnected():
return connected(_that);case WhipStateStreaming():
return streaming(_that);case WhipStateEnded():
return ended(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( WhipStateIdle value)?  idle,TResult? Function( WhipStateConnecting value)?  connecting,TResult? Function( WhipStateConnected value)?  connected,TResult? Function( WhipStateStreaming value)?  streaming,TResult? Function( WhipStateEnded value)?  ended,}){
final _that = this;
switch (_that) {
case WhipStateIdle() when idle != null:
return idle(_that);case WhipStateConnecting() when connecting != null:
return connecting(_that);case WhipStateConnected() when connected != null:
return connected(_that);case WhipStateStreaming() when streaming != null:
return streaming(_that);case WhipStateEnded() when ended != null:
return ended(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  idle,TResult Function()?  connecting,TResult Function()?  connected,TResult Function( int width,  int height,  WhipVideoCodec codec,  bool hasAudio,  bool audioRelayEnabled)?  streaming,TResult Function( WhipEndReason reason,  Object? error)?  ended,required TResult orElse(),}) {final _that = this;
switch (_that) {
case WhipStateIdle() when idle != null:
return idle();case WhipStateConnecting() when connecting != null:
return connecting();case WhipStateConnected() when connected != null:
return connected();case WhipStateStreaming() when streaming != null:
return streaming(_that.width,_that.height,_that.codec,_that.hasAudio,_that.audioRelayEnabled);case WhipStateEnded() when ended != null:
return ended(_that.reason,_that.error);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  idle,required TResult Function()  connecting,required TResult Function()  connected,required TResult Function( int width,  int height,  WhipVideoCodec codec,  bool hasAudio,  bool audioRelayEnabled)  streaming,required TResult Function( WhipEndReason reason,  Object? error)  ended,}) {final _that = this;
switch (_that) {
case WhipStateIdle():
return idle();case WhipStateConnecting():
return connecting();case WhipStateConnected():
return connected();case WhipStateStreaming():
return streaming(_that.width,_that.height,_that.codec,_that.hasAudio,_that.audioRelayEnabled);case WhipStateEnded():
return ended(_that.reason,_that.error);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  idle,TResult? Function()?  connecting,TResult? Function()?  connected,TResult? Function( int width,  int height,  WhipVideoCodec codec,  bool hasAudio,  bool audioRelayEnabled)?  streaming,TResult? Function( WhipEndReason reason,  Object? error)?  ended,}) {final _that = this;
switch (_that) {
case WhipStateIdle() when idle != null:
return idle();case WhipStateConnecting() when connecting != null:
return connecting();case WhipStateConnected() when connected != null:
return connected();case WhipStateStreaming() when streaming != null:
return streaming(_that.width,_that.height,_that.codec,_that.hasAudio,_that.audioRelayEnabled);case WhipStateEnded() when ended != null:
return ended(_that.reason,_that.error);case _:
  return null;

}
}

}

/// @nodoc


class WhipStateIdle implements WhipState {
  const WhipStateIdle();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is WhipStateIdle);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'WhipState.idle()';
}


}




/// @nodoc


class WhipStateConnecting implements WhipState {
  const WhipStateConnecting();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is WhipStateConnecting);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'WhipState.connecting()';
}


}




/// @nodoc


class WhipStateConnected implements WhipState {
  const WhipStateConnected();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is WhipStateConnected);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'WhipState.connected()';
}


}




/// @nodoc


class WhipStateStreaming implements WhipState {
  const WhipStateStreaming({required this.width, required this.height, required this.codec, required this.hasAudio, this.audioRelayEnabled = true});
  

 final  int width;
 final  int height;
 final  WhipVideoCodec codec;
 final  bool hasAudio;
@JsonKey() final  bool audioRelayEnabled;

/// Create a copy of WhipState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WhipStateStreamingCopyWith<WhipStateStreaming> get copyWith => _$WhipStateStreamingCopyWithImpl<WhipStateStreaming>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is WhipStateStreaming&&(identical(other.width, width) || other.width == width)&&(identical(other.height, height) || other.height == height)&&(identical(other.codec, codec) || other.codec == codec)&&(identical(other.hasAudio, hasAudio) || other.hasAudio == hasAudio)&&(identical(other.audioRelayEnabled, audioRelayEnabled) || other.audioRelayEnabled == audioRelayEnabled));
}


@override
int get hashCode {
    return Object.hash(runtimeType,width,height,codec,hasAudio,audioRelayEnabled);
}

@override
String toString() {
    return 'WhipState.streaming(width: $width, height: $height, codec: $codec, hasAudio: $hasAudio, audioRelayEnabled: $audioRelayEnabled)';
}


}

/// @nodoc
abstract mixin class $WhipStateStreamingCopyWith<$Res> implements $WhipStateCopyWith<$Res> {
  factory $WhipStateStreamingCopyWith(WhipStateStreaming value, $Res Function(WhipStateStreaming) _then) = _$WhipStateStreamingCopyWithImpl;
@useResult
$Res call({
 int width, int height, WhipVideoCodec codec, bool hasAudio, bool audioRelayEnabled
});




}
/// @nodoc
class _$WhipStateStreamingCopyWithImpl<$Res>
    implements $WhipStateStreamingCopyWith<$Res> {
  _$WhipStateStreamingCopyWithImpl(this._self, this._then);

  final WhipStateStreaming _self;
  final $Res Function(WhipStateStreaming) _then;

/// Create a copy of WhipState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? width = null,Object? height = null,Object? codec = null,Object? hasAudio = null,Object? audioRelayEnabled = null,}) {
  return _then(WhipStateStreaming(
width: null == width ? _self.width : width // ignore: cast_nullable_to_non_nullable
as int,height: null == height ? _self.height : height // ignore: cast_nullable_to_non_nullable
as int,codec: null == codec ? _self.codec : codec // ignore: cast_nullable_to_non_nullable
as WhipVideoCodec,hasAudio: null == hasAudio ? _self.hasAudio : hasAudio // ignore: cast_nullable_to_non_nullable
as bool,audioRelayEnabled: null == audioRelayEnabled ? _self.audioRelayEnabled : audioRelayEnabled // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

/// @nodoc


class WhipStateEnded implements WhipState {
  const WhipStateEnded(this.reason, {this.error});
  

 final  WhipEndReason reason;
 final  Object? error;

/// Create a copy of WhipState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WhipStateEndedCopyWith<WhipStateEnded> get copyWith => _$WhipStateEndedCopyWithImpl<WhipStateEnded>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is WhipStateEnded&&(identical(other.reason, reason) || other.reason == reason)&&const DeepCollectionEquality().equals(other.error, error));
}


@override
int get hashCode {
    return Object.hash(runtimeType,reason,const DeepCollectionEquality().hash(error));
}

@override
String toString() {
    return 'WhipState.ended(reason: $reason, error: $error)';
}


}

/// @nodoc
abstract mixin class $WhipStateEndedCopyWith<$Res> implements $WhipStateCopyWith<$Res> {
  factory $WhipStateEndedCopyWith(WhipStateEnded value, $Res Function(WhipStateEnded) _then) = _$WhipStateEndedCopyWithImpl;
@useResult
$Res call({
 WhipEndReason reason, Object? error
});




}
/// @nodoc
class _$WhipStateEndedCopyWithImpl<$Res>
    implements $WhipStateEndedCopyWith<$Res> {
  _$WhipStateEndedCopyWithImpl(this._self, this._then);

  final WhipStateEnded _self;
  final $Res Function(WhipStateEnded) _then;

/// Create a copy of WhipState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? reason = null,Object? error = freezed,}) {
  return _then(WhipStateEnded(
null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as WhipEndReason,error: freezed == error ? _self.error : error ,
  ));
}


}

/// @nodoc
mixin _$WhipServerState {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is WhipServerState);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'WhipServerState()';
}


}

/// @nodoc
class $WhipServerStateCopyWith<$Res>  {
$WhipServerStateCopyWith(WhipServerState _, $Res Function(WhipServerState) __);
}


/// Adds pattern-matching-related methods to [WhipServerState].
extension WhipServerStatePatterns on WhipServerState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( WhipServerStopped value)?  stopped,TResult Function( WhipServerListening value)?  listening,TResult Function( WhipServerStartFailed value)?  startFailed,required TResult orElse(),}){
final _that = this;
switch (_that) {
case WhipServerStopped() when stopped != null:
return stopped(_that);case WhipServerListening() when listening != null:
return listening(_that);case WhipServerStartFailed() when startFailed != null:
return startFailed(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( WhipServerStopped value)  stopped,required TResult Function( WhipServerListening value)  listening,required TResult Function( WhipServerStartFailed value)  startFailed,}){
final _that = this;
switch (_that) {
case WhipServerStopped():
return stopped(_that);case WhipServerListening():
return listening(_that);case WhipServerStartFailed():
return startFailed(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( WhipServerStopped value)?  stopped,TResult? Function( WhipServerListening value)?  listening,TResult? Function( WhipServerStartFailed value)?  startFailed,}){
final _that = this;
switch (_that) {
case WhipServerStopped() when stopped != null:
return stopped(_that);case WhipServerListening() when listening != null:
return listening(_that);case WhipServerStartFailed() when startFailed != null:
return startFailed(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  stopped,TResult Function( int port)?  listening,TResult Function( Object error)?  startFailed,required TResult orElse(),}) {final _that = this;
switch (_that) {
case WhipServerStopped() when stopped != null:
return stopped();case WhipServerListening() when listening != null:
return listening(_that.port);case WhipServerStartFailed() when startFailed != null:
return startFailed(_that.error);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  stopped,required TResult Function( int port)  listening,required TResult Function( Object error)  startFailed,}) {final _that = this;
switch (_that) {
case WhipServerStopped():
return stopped();case WhipServerListening():
return listening(_that.port);case WhipServerStartFailed():
return startFailed(_that.error);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  stopped,TResult? Function( int port)?  listening,TResult? Function( Object error)?  startFailed,}) {final _that = this;
switch (_that) {
case WhipServerStopped() when stopped != null:
return stopped();case WhipServerListening() when listening != null:
return listening(_that.port);case WhipServerStartFailed() when startFailed != null:
return startFailed(_that.error);case _:
  return null;

}
}

}

/// @nodoc


class WhipServerStopped implements WhipServerState {
  const WhipServerStopped();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is WhipServerStopped);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'WhipServerState.stopped()';
}


}




/// @nodoc


class WhipServerListening implements WhipServerState {
  const WhipServerListening(this.port);
  

 final  int port;

/// Create a copy of WhipServerState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WhipServerListeningCopyWith<WhipServerListening> get copyWith => _$WhipServerListeningCopyWithImpl<WhipServerListening>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is WhipServerListening&&(identical(other.port, port) || other.port == port));
}


@override
int get hashCode {
    return Object.hash(runtimeType,port);
}

@override
String toString() {
    return 'WhipServerState.listening(port: $port)';
}


}

/// @nodoc
abstract mixin class $WhipServerListeningCopyWith<$Res> implements $WhipServerStateCopyWith<$Res> {
  factory $WhipServerListeningCopyWith(WhipServerListening value, $Res Function(WhipServerListening) _then) = _$WhipServerListeningCopyWithImpl;
@useResult
$Res call({
 int port
});




}
/// @nodoc
class _$WhipServerListeningCopyWithImpl<$Res>
    implements $WhipServerListeningCopyWith<$Res> {
  _$WhipServerListeningCopyWithImpl(this._self, this._then);

  final WhipServerListening _self;
  final $Res Function(WhipServerListening) _then;

/// Create a copy of WhipServerState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? port = null,}) {
  return _then(WhipServerListening(
null == port ? _self.port : port // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc


class WhipServerStartFailed implements WhipServerState {
  const WhipServerStartFailed(this.error);
  

 final  Object error;

/// Create a copy of WhipServerState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WhipServerStartFailedCopyWith<WhipServerStartFailed> get copyWith => _$WhipServerStartFailedCopyWithImpl<WhipServerStartFailed>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is WhipServerStartFailed&&const DeepCollectionEquality().equals(other.error, error));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(error));
}

@override
String toString() {
    return 'WhipServerState.startFailed(error: $error)';
}


}

/// @nodoc
abstract mixin class $WhipServerStartFailedCopyWith<$Res> implements $WhipServerStateCopyWith<$Res> {
  factory $WhipServerStartFailedCopyWith(WhipServerStartFailed value, $Res Function(WhipServerStartFailed) _then) = _$WhipServerStartFailedCopyWithImpl;
@useResult
$Res call({
 Object error
});




}
/// @nodoc
class _$WhipServerStartFailedCopyWithImpl<$Res>
    implements $WhipServerStartFailedCopyWith<$Res> {
  _$WhipServerStartFailedCopyWithImpl(this._self, this._then);

  final WhipServerStartFailed _self;
  final $Res Function(WhipServerStartFailed) _then;

/// Create a copy of WhipServerState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? error = null,}) {
  return _then(WhipServerStartFailed(
null == error ? _self.error : error ,
  ));
}


}

/// @nodoc
mixin _$WhipRelayEvent {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is WhipRelayEvent);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'WhipRelayEvent()';
}


}

/// @nodoc
class $WhipRelayEventCopyWith<$Res>  {
$WhipRelayEventCopyWith(WhipRelayEvent _, $Res Function(WhipRelayEvent) __);
}


/// Adds pattern-matching-related methods to [WhipRelayEvent].
extension WhipRelayEventPatterns on WhipRelayEvent {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( WhipRelayFirstKeyFrame value)?  firstKeyFrame,TResult Function( WhipRelayResolutionChanged value)?  resolutionChanged,TResult Function( WhipRelayEnded value)?  ended,required TResult orElse(),}){
final _that = this;
switch (_that) {
case WhipRelayFirstKeyFrame() when firstKeyFrame != null:
return firstKeyFrame(_that);case WhipRelayResolutionChanged() when resolutionChanged != null:
return resolutionChanged(_that);case WhipRelayEnded() when ended != null:
return ended(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( WhipRelayFirstKeyFrame value)  firstKeyFrame,required TResult Function( WhipRelayResolutionChanged value)  resolutionChanged,required TResult Function( WhipRelayEnded value)  ended,}){
final _that = this;
switch (_that) {
case WhipRelayFirstKeyFrame():
return firstKeyFrame(_that);case WhipRelayResolutionChanged():
return resolutionChanged(_that);case WhipRelayEnded():
return ended(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( WhipRelayFirstKeyFrame value)?  firstKeyFrame,TResult? Function( WhipRelayResolutionChanged value)?  resolutionChanged,TResult? Function( WhipRelayEnded value)?  ended,}){
final _that = this;
switch (_that) {
case WhipRelayFirstKeyFrame() when firstKeyFrame != null:
return firstKeyFrame(_that);case WhipRelayResolutionChanged() when resolutionChanged != null:
return resolutionChanged(_that);case WhipRelayEnded() when ended != null:
return ended(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( WhipVideoCodec? codec,  String? reportedCodec)?  firstKeyFrame,TResult Function( int width,  int height)?  resolutionChanged,TResult Function()?  ended,required TResult orElse(),}) {final _that = this;
switch (_that) {
case WhipRelayFirstKeyFrame() when firstKeyFrame != null:
return firstKeyFrame(_that.codec,_that.reportedCodec);case WhipRelayResolutionChanged() when resolutionChanged != null:
return resolutionChanged(_that.width,_that.height);case WhipRelayEnded() when ended != null:
return ended();case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( WhipVideoCodec? codec,  String? reportedCodec)  firstKeyFrame,required TResult Function( int width,  int height)  resolutionChanged,required TResult Function()  ended,}) {final _that = this;
switch (_that) {
case WhipRelayFirstKeyFrame():
return firstKeyFrame(_that.codec,_that.reportedCodec);case WhipRelayResolutionChanged():
return resolutionChanged(_that.width,_that.height);case WhipRelayEnded():
return ended();}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( WhipVideoCodec? codec,  String? reportedCodec)?  firstKeyFrame,TResult? Function( int width,  int height)?  resolutionChanged,TResult? Function()?  ended,}) {final _that = this;
switch (_that) {
case WhipRelayFirstKeyFrame() when firstKeyFrame != null:
return firstKeyFrame(_that.codec,_that.reportedCodec);case WhipRelayResolutionChanged() when resolutionChanged != null:
return resolutionChanged(_that.width,_that.height);case WhipRelayEnded() when ended != null:
return ended();case _:
  return null;

}
}

}

/// @nodoc


class WhipRelayFirstKeyFrame implements WhipRelayEvent {
  const WhipRelayFirstKeyFrame({this.codec, this.reportedCodec});
  

/// リレーが転送している映像コーデック (まだ不明なら null)。
 final  WhipVideoCodec? codec;
/// リレーが報告した生のコーデック名。対応外コーデックの検出に使う。
 final  String? reportedCodec;

/// Create a copy of WhipRelayEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WhipRelayFirstKeyFrameCopyWith<WhipRelayFirstKeyFrame> get copyWith => _$WhipRelayFirstKeyFrameCopyWithImpl<WhipRelayFirstKeyFrame>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is WhipRelayFirstKeyFrame&&(identical(other.codec, codec) || other.codec == codec)&&(identical(other.reportedCodec, reportedCodec) || other.reportedCodec == reportedCodec));
}


@override
int get hashCode {
    return Object.hash(runtimeType,codec,reportedCodec);
}

@override
String toString() {
    return 'WhipRelayEvent.firstKeyFrame(codec: $codec, reportedCodec: $reportedCodec)';
}


}

/// @nodoc
abstract mixin class $WhipRelayFirstKeyFrameCopyWith<$Res> implements $WhipRelayEventCopyWith<$Res> {
  factory $WhipRelayFirstKeyFrameCopyWith(WhipRelayFirstKeyFrame value, $Res Function(WhipRelayFirstKeyFrame) _then) = _$WhipRelayFirstKeyFrameCopyWithImpl;
@useResult
$Res call({
 WhipVideoCodec? codec, String? reportedCodec
});




}
/// @nodoc
class _$WhipRelayFirstKeyFrameCopyWithImpl<$Res>
    implements $WhipRelayFirstKeyFrameCopyWith<$Res> {
  _$WhipRelayFirstKeyFrameCopyWithImpl(this._self, this._then);

  final WhipRelayFirstKeyFrame _self;
  final $Res Function(WhipRelayFirstKeyFrame) _then;

/// Create a copy of WhipRelayEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? codec = freezed,Object? reportedCodec = freezed,}) {
  return _then(WhipRelayFirstKeyFrame(
codec: freezed == codec ? _self.codec : codec // ignore: cast_nullable_to_non_nullable
as WhipVideoCodec?,reportedCodec: freezed == reportedCodec ? _self.reportedCodec : reportedCodec // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

/// @nodoc


class WhipRelayResolutionChanged implements WhipRelayEvent {
  const WhipRelayResolutionChanged(this.width, this.height);
  

 final  int width;
 final  int height;

/// Create a copy of WhipRelayEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WhipRelayResolutionChangedCopyWith<WhipRelayResolutionChanged> get copyWith => _$WhipRelayResolutionChangedCopyWithImpl<WhipRelayResolutionChanged>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is WhipRelayResolutionChanged&&(identical(other.width, width) || other.width == width)&&(identical(other.height, height) || other.height == height));
}


@override
int get hashCode {
    return Object.hash(runtimeType,width,height);
}

@override
String toString() {
    return 'WhipRelayEvent.resolutionChanged(width: $width, height: $height)';
}


}

/// @nodoc
abstract mixin class $WhipRelayResolutionChangedCopyWith<$Res> implements $WhipRelayEventCopyWith<$Res> {
  factory $WhipRelayResolutionChangedCopyWith(WhipRelayResolutionChanged value, $Res Function(WhipRelayResolutionChanged) _then) = _$WhipRelayResolutionChangedCopyWithImpl;
@useResult
$Res call({
 int width, int height
});




}
/// @nodoc
class _$WhipRelayResolutionChangedCopyWithImpl<$Res>
    implements $WhipRelayResolutionChangedCopyWith<$Res> {
  _$WhipRelayResolutionChangedCopyWithImpl(this._self, this._then);

  final WhipRelayResolutionChanged _self;
  final $Res Function(WhipRelayResolutionChanged) _then;

/// Create a copy of WhipRelayEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? width = null,Object? height = null,}) {
  return _then(WhipRelayResolutionChanged(
null == width ? _self.width : width // ignore: cast_nullable_to_non_nullable
as int,null == height ? _self.height : height // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc


class WhipRelayEnded implements WhipRelayEvent {
  const WhipRelayEnded();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is WhipRelayEnded);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'WhipRelayEvent.ended()';
}


}




/// @nodoc
mixin _$WhipRelayStats {


/// Create a copy of WhipRelayStats
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WhipRelayStatsCopyWith<WhipRelayStats> get copyWith => _$WhipRelayStatsCopyWithImpl<WhipRelayStats>(this as WhipRelayStats, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as WhipRelayStats;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is WhipRelayStats&&(identical(other.frames, _this.frames) || other.frames == _this.frames)&&(identical(other.keyFrames, _this.keyFrames) || other.keyFrames == _this.keyFrames)&&(identical(other.dropped, _this.dropped) || other.dropped == _this.dropped)&&(identical(other.width, _this.width) || other.width == _this.width)&&(identical(other.height, _this.height) || other.height == _this.height)&&(identical(other.codec, _this.codec) || other.codec == _this.codec)&&(identical(other.audioPackets, _this.audioPackets) || other.audioPackets == _this.audioPackets)&&(identical(other.audioDropped, _this.audioDropped) || other.audioDropped == _this.audioDropped));
}


@override
int get hashCode {
  final _this = this as WhipRelayStats;
  return Object.hash(runtimeType,_this.frames,_this.keyFrames,_this.dropped,_this.width,_this.height,_this.codec,_this.audioPackets,_this.audioDropped);
}

@override
String toString() {
  final _this = this as WhipRelayStats;
  return 'WhipRelayStats(frames: ${_this.frames}, keyFrames: ${_this.keyFrames}, dropped: ${_this.dropped}, width: ${_this.width}, height: ${_this.height}, codec: ${_this.codec}, audioPackets: ${_this.audioPackets}, audioDropped: ${_this.audioDropped})';
}


}

/// @nodoc
abstract mixin class $WhipRelayStatsCopyWith<$Res>  {
  factory $WhipRelayStatsCopyWith(WhipRelayStats value, $Res Function(WhipRelayStats) _then) = _$WhipRelayStatsCopyWithImpl;
@useResult
$Res call({
 int frames, int keyFrames, int dropped, int width, int height, WhipVideoCodec? codec, int audioPackets, int audioDropped
});




}
/// @nodoc
class _$WhipRelayStatsCopyWithImpl<$Res>
    implements $WhipRelayStatsCopyWith<$Res> {
  _$WhipRelayStatsCopyWithImpl(this._self, this._then);

  final WhipRelayStats _self;
  final $Res Function(WhipRelayStats) _then;

/// Create a copy of WhipRelayStats
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? frames = null,Object? keyFrames = null,Object? dropped = null,Object? width = null,Object? height = null,Object? codec = freezed,Object? audioPackets = null,Object? audioDropped = null,}) {
  return _then(WhipRelayStats(
frames: null == frames ? _self.frames : frames // ignore: cast_nullable_to_non_nullable
as int,keyFrames: null == keyFrames ? _self.keyFrames : keyFrames // ignore: cast_nullable_to_non_nullable
as int,dropped: null == dropped ? _self.dropped : dropped // ignore: cast_nullable_to_non_nullable
as int,width: null == width ? _self.width : width // ignore: cast_nullable_to_non_nullable
as int,height: null == height ? _self.height : height // ignore: cast_nullable_to_non_nullable
as int,codec: freezed == codec ? _self.codec : codec // ignore: cast_nullable_to_non_nullable
as WhipVideoCodec?,audioPackets: null == audioPackets ? _self.audioPackets : audioPackets // ignore: cast_nullable_to_non_nullable
as int,audioDropped: null == audioDropped ? _self.audioDropped : audioDropped // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [WhipRelayStats].
extension WhipRelayStatsPatterns on WhipRelayStats {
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
