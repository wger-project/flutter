// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'nutritional_plan.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$NutritionalPlan {


/// Create a copy of NutritionalPlan
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$NutritionalPlanCopyWith<NutritionalPlan> get copyWith => _$NutritionalPlanCopyWithImpl<NutritionalPlan>(this as NutritionalPlan, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as NutritionalPlan;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is NutritionalPlan&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.description, _this.description) || other.description == _this.description)&&(identical(other.creationDate, _this.creationDate) || other.creationDate == _this.creationDate)&&(identical(other.startDate, _this.startDate) || other.startDate == _this.startDate)&&(identical(other.endDate, _this.endDate) || other.endDate == _this.endDate)&&(identical(other.onlyLogging, _this.onlyLogging) || other.onlyLogging == _this.onlyLogging)&&(identical(other.goalEnergy, _this.goalEnergy) || other.goalEnergy == _this.goalEnergy)&&(identical(other.goalProtein, _this.goalProtein) || other.goalProtein == _this.goalProtein)&&(identical(other.goalCarbohydrates, _this.goalCarbohydrates) || other.goalCarbohydrates == _this.goalCarbohydrates)&&(identical(other.goalFat, _this.goalFat) || other.goalFat == _this.goalFat)&&(identical(other.goalFiber, _this.goalFiber) || other.goalFiber == _this.goalFiber)&&(identical(other.hasGoalCalories, _this.hasGoalCalories) || other.hasGoalCalories == _this.hasGoalCalories)&&const DeepCollectionEquality().equals(other.meals, _this.meals)&&const DeepCollectionEquality().equals(other.diaryEntries, _this.diaryEntries));
}


@override
int get hashCode {
  final _this = this as NutritionalPlan;
  return Object.hash(runtimeType,_this.id,_this.description,_this.creationDate,_this.startDate,_this.endDate,_this.onlyLogging,_this.goalEnergy,_this.goalProtein,_this.goalCarbohydrates,_this.goalFat,_this.goalFiber,_this.hasGoalCalories,const DeepCollectionEquality().hash(_this.meals),const DeepCollectionEquality().hash(_this.diaryEntries));
}

@override
String toString() {
  final _this = this as NutritionalPlan;
  return 'NutritionalPlan(id: ${_this.id}, description: ${_this.description}, creationDate: ${_this.creationDate}, startDate: ${_this.startDate}, endDate: ${_this.endDate}, onlyLogging: ${_this.onlyLogging}, goalEnergy: ${_this.goalEnergy}, goalProtein: ${_this.goalProtein}, goalCarbohydrates: ${_this.goalCarbohydrates}, goalFat: ${_this.goalFat}, goalFiber: ${_this.goalFiber}, hasGoalCalories: ${_this.hasGoalCalories}, meals: ${_this.meals}, diaryEntries: ${_this.diaryEntries})';
}


}

/// @nodoc
abstract mixin class $NutritionalPlanCopyWith<$Res>  {
  factory $NutritionalPlanCopyWith(NutritionalPlan value, $Res Function(NutritionalPlan) _then) = _$NutritionalPlanCopyWithImpl;
@useResult
$Res call({
 String? id, String description, DateTime? creationDate, DateTime startDate, DateTime? endDate, bool onlyLogging, bool hasGoalCalories, num? goalEnergy, num? goalProtein, num? goalCarbohydrates, num? goalFat, num? goalFiber, List<Meal> meals, List<LogItem> diaryEntries
});




}
/// @nodoc
class _$NutritionalPlanCopyWithImpl<$Res>
    implements $NutritionalPlanCopyWith<$Res> {
  _$NutritionalPlanCopyWithImpl(this._self, this._then);

  final NutritionalPlan _self;
  final $Res Function(NutritionalPlan) _then;

/// Create a copy of NutritionalPlan
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = freezed,Object? description = null,Object? creationDate = freezed,Object? startDate = null,Object? endDate = freezed,Object? onlyLogging = null,Object? hasGoalCalories = null,Object? goalEnergy = freezed,Object? goalProtein = freezed,Object? goalCarbohydrates = freezed,Object? goalFat = freezed,Object? goalFiber = freezed,Object? meals = null,Object? diaryEntries = null,}) {
  return _then(NutritionalPlan(
id: freezed == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String?,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,creationDate: freezed == creationDate ? _self.creationDate! : creationDate // ignore: cast_nullable_to_non_nullable
as DateTime?,startDate: null == startDate ? _self.startDate : startDate // ignore: cast_nullable_to_non_nullable
as DateTime,endDate: freezed == endDate ? _self.endDate : endDate // ignore: cast_nullable_to_non_nullable
as DateTime?,onlyLogging: null == onlyLogging ? _self.onlyLogging : onlyLogging // ignore: cast_nullable_to_non_nullable
as bool,hasGoalCalories: null == hasGoalCalories ? _self.hasGoalCalories : hasGoalCalories // ignore: cast_nullable_to_non_nullable
as bool,goalEnergy: freezed == goalEnergy ? _self.goalEnergy : goalEnergy // ignore: cast_nullable_to_non_nullable
as num?,goalProtein: freezed == goalProtein ? _self.goalProtein : goalProtein // ignore: cast_nullable_to_non_nullable
as num?,goalCarbohydrates: freezed == goalCarbohydrates ? _self.goalCarbohydrates : goalCarbohydrates // ignore: cast_nullable_to_non_nullable
as num?,goalFat: freezed == goalFat ? _self.goalFat : goalFat // ignore: cast_nullable_to_non_nullable
as num?,goalFiber: freezed == goalFiber ? _self.goalFiber : goalFiber // ignore: cast_nullable_to_non_nullable
as num?,meals: null == meals ? _self.meals : meals // ignore: cast_nullable_to_non_nullable
as List<Meal>,diaryEntries: null == diaryEntries ? _self.diaryEntries : diaryEntries // ignore: cast_nullable_to_non_nullable
as List<LogItem>,
  ));
}

}


/// Adds pattern-matching-related methods to [NutritionalPlan].
extension NutritionalPlanPatterns on NutritionalPlan {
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
