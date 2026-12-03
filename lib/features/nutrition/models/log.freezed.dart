// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'log.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$LogItem {


/// Create a copy of LogItem
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$LogItemCopyWith<LogItem> get copyWith => _$LogItemCopyWithImpl<LogItem>(this as LogItem, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as LogItem;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is LogItem&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.planId, _this.planId) || other.planId == _this.planId)&&(identical(other.mealId, _this.mealId) || other.mealId == _this.mealId)&&(identical(other.ingredientId, _this.ingredientId) || other.ingredientId == _this.ingredientId)&&(identical(other.weightUnitId, _this.weightUnitId) || other.weightUnitId == _this.weightUnitId)&&(identical(other.datetime, _this.datetime) || other.datetime == _this.datetime)&&(identical(other.amount, _this.amount) || other.amount == _this.amount)&&(identical(other.comment, _this.comment) || other.comment == _this.comment)&&(identical(other.ingredient, _this.ingredient) || other.ingredient == _this.ingredient)&&(identical(other.weightUnitObj, _this.weightUnitObj) || other.weightUnitObj == _this.weightUnitObj));
}


@override
int get hashCode {
  final _this = this as LogItem;
  return Object.hash(runtimeType,_this.id,_this.planId,_this.mealId,_this.ingredientId,_this.weightUnitId,_this.datetime,_this.amount,_this.comment,_this.ingredient,_this.weightUnitObj);
}

@override
String toString() {
  final _this = this as LogItem;
  return 'LogItem(id: ${_this.id}, planId: ${_this.planId}, mealId: ${_this.mealId}, ingredientId: ${_this.ingredientId}, weightUnitId: ${_this.weightUnitId}, datetime: ${_this.datetime}, amount: ${_this.amount}, comment: ${_this.comment}, ingredient: ${_this.ingredient}, weightUnitObj: ${_this.weightUnitObj})';
}


}

/// @nodoc
abstract mixin class $LogItemCopyWith<$Res>  {
  factory $LogItemCopyWith(LogItem value, $Res Function(LogItem) _then) = _$LogItemCopyWithImpl;
@useResult
$Res call({
 String? id, String? mealId, int ingredientId, int? weightUnitId, num amount, String planId, DateTime datetime, String? comment, Ingredient? ingredient, IngredientWeightUnit? weightUnitObj
});




}
/// @nodoc
class _$LogItemCopyWithImpl<$Res>
    implements $LogItemCopyWith<$Res> {
  _$LogItemCopyWithImpl(this._self, this._then);

  final LogItem _self;
  final $Res Function(LogItem) _then;

/// Create a copy of LogItem
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = freezed,Object? mealId = freezed,Object? ingredientId = null,Object? weightUnitId = freezed,Object? amount = null,Object? planId = null,Object? datetime = null,Object? comment = freezed,Object? ingredient = freezed,Object? weightUnitObj = freezed,}) {
  return _then(LogItem(
id: freezed == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String?,mealId: freezed == mealId ? _self.mealId : mealId // ignore: cast_nullable_to_non_nullable
as String?,ingredientId: null == ingredientId ? _self.ingredientId : ingredientId // ignore: cast_nullable_to_non_nullable
as int,weightUnitId: freezed == weightUnitId ? _self.weightUnitId : weightUnitId // ignore: cast_nullable_to_non_nullable
as int?,amount: null == amount ? _self.amount : amount // ignore: cast_nullable_to_non_nullable
as num,planId: null == planId ? _self.planId : planId // ignore: cast_nullable_to_non_nullable
as String,datetime: null == datetime ? _self.datetime : datetime // ignore: cast_nullable_to_non_nullable
as DateTime,comment: freezed == comment ? _self.comment : comment // ignore: cast_nullable_to_non_nullable
as String?,ingredient: freezed == ingredient ? _self.ingredient : ingredient // ignore: cast_nullable_to_non_nullable
as Ingredient?,weightUnitObj: freezed == weightUnitObj ? _self.weightUnitObj : weightUnitObj // ignore: cast_nullable_to_non_nullable
as IngredientWeightUnit?,
  ));
}

}


/// Adds pattern-matching-related methods to [LogItem].
extension LogItemPatterns on LogItem {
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
