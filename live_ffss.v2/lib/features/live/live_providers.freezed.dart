// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'live_providers.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$LiveView {

 List<Meeting> get meetings; List<LiveEntry> get running; List<LiveEntry> get recent;/// Par id de place. Une valeur nulle est une place vide ; une clé absente,
/// une place jamais lue.
 Map<int, LaneAssignment?> get lanes;/// Les résultats de chaque série (`serie/:id`), par id de course puis
/// d'engagement : une saisie faite depuis l'app (chronos, DQ, forfait) se
/// montre à tout le monde avant que le juge publie son temps.
 Map<int, Map<int, RaceResult>> get heatResults;/// Quand chaque série de [heatResults] a été lue (départ de la requête),
/// par id de course : une saisie envoyée après n'y est pas encore.
 Map<int, DateTime> get resultsReadAt;/// Les saisies de ce téléphone pour la compétition, montrées avant que
/// le site les publie.
 List<OutboxOperation> get localOps;/// Les séries « En attente » qui se courent déjà (`hasStartEvidence`).
 Set<int> get started;/// La dernière lecture réussie, affichée dans l'en-tête.
 DateTime? get updatedAt;
/// Create a copy of LiveView
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$LiveViewCopyWith<LiveView> get copyWith => _$LiveViewCopyWithImpl<LiveView>(this as LiveView, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as LiveView;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is LiveView&&const DeepCollectionEquality().equals(other.meetings, _this.meetings)&&const DeepCollectionEquality().equals(other.running, _this.running)&&const DeepCollectionEquality().equals(other.recent, _this.recent)&&const DeepCollectionEquality().equals(other.lanes, _this.lanes)&&const DeepCollectionEquality().equals(other.heatResults, _this.heatResults)&&const DeepCollectionEquality().equals(other.resultsReadAt, _this.resultsReadAt)&&const DeepCollectionEquality().equals(other.localOps, _this.localOps)&&const DeepCollectionEquality().equals(other.started, _this.started)&&(identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt));
}


@override
int get hashCode {
  final _this = this as LiveView;
  return Object.hash(runtimeType,const DeepCollectionEquality().hash(_this.meetings),const DeepCollectionEquality().hash(_this.running),const DeepCollectionEquality().hash(_this.recent),const DeepCollectionEquality().hash(_this.lanes),const DeepCollectionEquality().hash(_this.heatResults),const DeepCollectionEquality().hash(_this.resultsReadAt),const DeepCollectionEquality().hash(_this.localOps),const DeepCollectionEquality().hash(_this.started),_this.updatedAt);
}

@override
String toString() {
  final _this = this as LiveView;
  return 'LiveView(meetings: ${_this.meetings}, running: ${_this.running}, recent: ${_this.recent}, lanes: ${_this.lanes}, heatResults: ${_this.heatResults}, resultsReadAt: ${_this.resultsReadAt}, localOps: ${_this.localOps}, started: ${_this.started}, updatedAt: ${_this.updatedAt})';
}


}

/// @nodoc
abstract mixin class $LiveViewCopyWith<$Res>  {
  factory $LiveViewCopyWith(LiveView value, $Res Function(LiveView) _then) = _$LiveViewCopyWithImpl;
@useResult
$Res call({
 List<Meeting> meetings, List<LiveEntry> running, List<LiveEntry> recent, Map<int, LaneAssignment?> lanes, Map<int, Map<int, RaceResult>> heatResults, Map<int, DateTime> resultsReadAt, List<OutboxOperation> localOps, Set<int> started, DateTime? updatedAt
});




}
/// @nodoc
class _$LiveViewCopyWithImpl<$Res>
    implements $LiveViewCopyWith<$Res> {
  _$LiveViewCopyWithImpl(this._self, this._then);

  final LiveView _self;
  final $Res Function(LiveView) _then;

/// Create a copy of LiveView
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? meetings = null,Object? running = null,Object? recent = null,Object? lanes = null,Object? heatResults = null,Object? resultsReadAt = null,Object? localOps = null,Object? started = null,Object? updatedAt = freezed,}) {
  return _then(LiveView(
meetings: null == meetings ? _self.meetings : meetings // ignore: cast_nullable_to_non_nullable
as List<Meeting>,running: null == running ? _self.running : running // ignore: cast_nullable_to_non_nullable
as List<LiveEntry>,recent: null == recent ? _self.recent : recent // ignore: cast_nullable_to_non_nullable
as List<LiveEntry>,lanes: null == lanes ? _self.lanes : lanes // ignore: cast_nullable_to_non_nullable
as Map<int, LaneAssignment?>,heatResults: null == heatResults ? _self.heatResults : heatResults // ignore: cast_nullable_to_non_nullable
as Map<int, Map<int, RaceResult>>,resultsReadAt: null == resultsReadAt ? _self.resultsReadAt : resultsReadAt // ignore: cast_nullable_to_non_nullable
as Map<int, DateTime>,localOps: null == localOps ? _self.localOps : localOps // ignore: cast_nullable_to_non_nullable
as List<OutboxOperation>,started: null == started ? _self.started : started // ignore: cast_nullable_to_non_nullable
as Set<int>,updatedAt: freezed == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}

}


/// Adds pattern-matching-related methods to [LiveView].
extension LiveViewPatterns on LiveView {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _LiveView value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _LiveView() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _LiveView value)  $default,){
final _that = this;
switch (_that) {
case _LiveView():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _LiveView value)?  $default,){
final _that = this;
switch (_that) {
case _LiveView() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( List<Meeting> meetings,  List<LiveEntry> running,  List<LiveEntry> recent,  Map<int, LaneAssignment?> lanes,  Map<int, Map<int, RaceResult>> heatResults,  Map<int, DateTime> resultsReadAt,  List<OutboxOperation> localOps,  Set<int> started,  DateTime? updatedAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _LiveView() when $default != null:
return $default(_that.meetings,_that.running,_that.recent,_that.lanes,_that.heatResults,_that.resultsReadAt,_that.localOps,_that.started,_that.updatedAt);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( List<Meeting> meetings,  List<LiveEntry> running,  List<LiveEntry> recent,  Map<int, LaneAssignment?> lanes,  Map<int, Map<int, RaceResult>> heatResults,  Map<int, DateTime> resultsReadAt,  List<OutboxOperation> localOps,  Set<int> started,  DateTime? updatedAt)  $default,) {final _that = this;
switch (_that) {
case _LiveView():
return $default(_that.meetings,_that.running,_that.recent,_that.lanes,_that.heatResults,_that.resultsReadAt,_that.localOps,_that.started,_that.updatedAt);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( List<Meeting> meetings,  List<LiveEntry> running,  List<LiveEntry> recent,  Map<int, LaneAssignment?> lanes,  Map<int, Map<int, RaceResult>> heatResults,  Map<int, DateTime> resultsReadAt,  List<OutboxOperation> localOps,  Set<int> started,  DateTime? updatedAt)?  $default,) {final _that = this;
switch (_that) {
case _LiveView() when $default != null:
return $default(_that.meetings,_that.running,_that.recent,_that.lanes,_that.heatResults,_that.resultsReadAt,_that.localOps,_that.started,_that.updatedAt);case _:
  return null;

}
}

}

/// @nodoc


class _LiveView extends LiveView {
  const _LiveView({required  List<Meeting> meetings, required  List<LiveEntry> running, required  List<LiveEntry> recent,  Map<int, LaneAssignment?> lanes = const <int, LaneAssignment?>{},  Map<int, Map<int, RaceResult>> heatResults = const <int, Map<int, RaceResult>>{},  Map<int, DateTime> resultsReadAt = const <int, DateTime>{},  List<OutboxOperation> localOps = const <OutboxOperation>[],  Set<int> started = const <int>{}, this.updatedAt}): _meetings = meetings,_running = running,_recent = recent,_lanes = lanes,_heatResults = heatResults,_resultsReadAt = resultsReadAt,_localOps = localOps,_started = started,super._();
  

 final  List<Meeting> _meetings;
@override List<Meeting> get meetings {
  if (_meetings is EqualUnmodifiableListView) return _meetings;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_meetings);
}

 final  List<LiveEntry> _running;
@override List<LiveEntry> get running {
  if (_running is EqualUnmodifiableListView) return _running;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_running);
}

 final  List<LiveEntry> _recent;
@override List<LiveEntry> get recent {
  if (_recent is EqualUnmodifiableListView) return _recent;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_recent);
}

/// Par id de place. Une valeur nulle est une place vide ; une clé absente,
/// une place jamais lue.
 final  Map<int, LaneAssignment?> _lanes;
/// Par id de place. Une valeur nulle est une place vide ; une clé absente,
/// une place jamais lue.
@override@JsonKey() Map<int, LaneAssignment?> get lanes {
  if (_lanes is EqualUnmodifiableMapView) return _lanes;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_lanes);
}

/// Les résultats de chaque série (`serie/:id`), par id de course puis
/// d'engagement : une saisie faite depuis l'app (chronos, DQ, forfait) se
/// montre à tout le monde avant que le juge publie son temps.
 final  Map<int, Map<int, RaceResult>> _heatResults;
/// Les résultats de chaque série (`serie/:id`), par id de course puis
/// d'engagement : une saisie faite depuis l'app (chronos, DQ, forfait) se
/// montre à tout le monde avant que le juge publie son temps.
@override@JsonKey() Map<int, Map<int, RaceResult>> get heatResults {
  if (_heatResults is EqualUnmodifiableMapView) return _heatResults;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_heatResults);
}

/// Quand chaque série de [heatResults] a été lue (départ de la requête),
/// par id de course : une saisie envoyée après n'y est pas encore.
 final  Map<int, DateTime> _resultsReadAt;
/// Quand chaque série de [heatResults] a été lue (départ de la requête),
/// par id de course : une saisie envoyée après n'y est pas encore.
@override@JsonKey() Map<int, DateTime> get resultsReadAt {
  if (_resultsReadAt is EqualUnmodifiableMapView) return _resultsReadAt;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_resultsReadAt);
}

/// Les saisies de ce téléphone pour la compétition, montrées avant que
/// le site les publie.
 final  List<OutboxOperation> _localOps;
/// Les saisies de ce téléphone pour la compétition, montrées avant que
/// le site les publie.
@override@JsonKey() List<OutboxOperation> get localOps {
  if (_localOps is EqualUnmodifiableListView) return _localOps;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_localOps);
}

/// Les séries « En attente » qui se courent déjà (`hasStartEvidence`).
 final  Set<int> _started;
/// Les séries « En attente » qui se courent déjà (`hasStartEvidence`).
@override@JsonKey() Set<int> get started {
  if (_started is EqualUnmodifiableSetView) return _started;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableSetView(_started);
}

/// La dernière lecture réussie, affichée dans l'en-tête.
@override final  DateTime? updatedAt;

/// Create a copy of LiveView
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$LiveViewCopyWith<_LiveView> get copyWith => __$LiveViewCopyWithImpl<_LiveView>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _LiveView&&const DeepCollectionEquality().equals(other.meetings, _meetings)&&const DeepCollectionEquality().equals(other.running, _running)&&const DeepCollectionEquality().equals(other.recent, _recent)&&const DeepCollectionEquality().equals(other.lanes, _lanes)&&const DeepCollectionEquality().equals(other.heatResults, _heatResults)&&const DeepCollectionEquality().equals(other.resultsReadAt, _resultsReadAt)&&const DeepCollectionEquality().equals(other.localOps, _localOps)&&const DeepCollectionEquality().equals(other.started, _started)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_meetings),const DeepCollectionEquality().hash(_running),const DeepCollectionEquality().hash(_recent),const DeepCollectionEquality().hash(_lanes),const DeepCollectionEquality().hash(_heatResults),const DeepCollectionEquality().hash(_resultsReadAt),const DeepCollectionEquality().hash(_localOps),const DeepCollectionEquality().hash(_started),updatedAt);
}

@override
String toString() {
    return 'LiveView(meetings: $meetings, running: $running, recent: $recent, lanes: $lanes, heatResults: $heatResults, resultsReadAt: $resultsReadAt, localOps: $localOps, started: $started, updatedAt: $updatedAt)';
}


}

/// @nodoc
abstract mixin class _$LiveViewCopyWith<$Res> implements $LiveViewCopyWith<$Res> {
  factory _$LiveViewCopyWith(_LiveView value, $Res Function(_LiveView) _then) = __$LiveViewCopyWithImpl;
@override @useResult
$Res call({
 List<Meeting> meetings, List<LiveEntry> running, List<LiveEntry> recent, Map<int, LaneAssignment?> lanes, Map<int, Map<int, RaceResult>> heatResults, Map<int, DateTime> resultsReadAt, List<OutboxOperation> localOps, Set<int> started, DateTime? updatedAt
});




}
/// @nodoc
class __$LiveViewCopyWithImpl<$Res>
    implements _$LiveViewCopyWith<$Res> {
  __$LiveViewCopyWithImpl(this._self, this._then);

  final _LiveView _self;
  final $Res Function(_LiveView) _then;

/// Create a copy of LiveView
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? meetings = null,Object? running = null,Object? recent = null,Object? lanes = null,Object? heatResults = null,Object? resultsReadAt = null,Object? localOps = null,Object? started = null,Object? updatedAt = freezed,}) {
  return _then(_LiveView(
meetings: null == meetings ? _self._meetings : meetings // ignore: cast_nullable_to_non_nullable
as List<Meeting>,running: null == running ? _self._running : running // ignore: cast_nullable_to_non_nullable
as List<LiveEntry>,recent: null == recent ? _self._recent : recent // ignore: cast_nullable_to_non_nullable
as List<LiveEntry>,lanes: null == lanes ? _self._lanes : lanes // ignore: cast_nullable_to_non_nullable
as Map<int, LaneAssignment?>,heatResults: null == heatResults ? _self._heatResults : heatResults // ignore: cast_nullable_to_non_nullable
as Map<int, Map<int, RaceResult>>,resultsReadAt: null == resultsReadAt ? _self._resultsReadAt : resultsReadAt // ignore: cast_nullable_to_non_nullable
as Map<int, DateTime>,localOps: null == localOps ? _self._localOps : localOps // ignore: cast_nullable_to_non_nullable
as List<OutboxOperation>,started: null == started ? _self._started : started // ignore: cast_nullable_to_non_nullable
as Set<int>,updatedAt: freezed == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}


}

// dart format on
