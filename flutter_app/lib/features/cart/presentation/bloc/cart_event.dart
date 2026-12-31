import 'package:equatable/equatable.dart';
import '../../domain/entities/cart_item.dart';

abstract class CartEvent extends Equatable {
  const CartEvent();

  @override
  List<Object?> get props => [];
}

class AddToCartRequested extends CartEvent {
  final CartItem item;

  const AddToCartRequested(this.item);

  @override
  List<Object?> get props => [item];
}

class UpdateQuantityRequested extends CartEvent {
  final String cartItemId;
  final int newQuantity;

  const UpdateQuantityRequested(this.cartItemId, this.newQuantity);

  @override
  List<Object?> get props => [cartItemId, newQuantity];
}

class RemoveFromCartRequested extends CartEvent {
  final String cartItemId;

  const RemoveFromCartRequested(this.cartItemId);

  @override
  List<Object?> get props => [cartItemId];
}

class ClearCartRequested extends CartEvent {
  const ClearCartRequested();
}

/// Removes any non-vegetarian items from the cart when Pure Veg Mode is active.
class EnforcePureVegCartRequested extends CartEvent {
  const EnforcePureVegCartRequested();
}

class ApplyCouponRequested extends CartEvent {
  final String promoCode;
  final int discountAmount;

  const ApplyCouponRequested({
    required this.promoCode,
    required this.discountAmount,
  });

  @override
  List<Object?> get props => [promoCode, discountAmount];
}

class RemoveCouponRequested extends CartEvent {
  const RemoveCouponRequested();
}

class UpdateCartDistanceRequested extends CartEvent {
  final double? distanceKm;
  final int? serverDeliveryFee;
  final int? serverPackagingFee;
  final int? serverGstAmount;
  final int? serverGrandTotal;
  final Map<String, dynamic>? serverQuote;

  const UpdateCartDistanceRequested({
    this.distanceKm,
    this.serverDeliveryFee,
    this.serverPackagingFee,
    this.serverGstAmount,
    this.serverGrandTotal,
    this.serverQuote,
  });

  @override
  List<Object?> get props => [
        distanceKm,
        serverDeliveryFee,
        serverPackagingFee,
        serverGstAmount,
        serverGrandTotal,
        serverQuote,
      ];
}
