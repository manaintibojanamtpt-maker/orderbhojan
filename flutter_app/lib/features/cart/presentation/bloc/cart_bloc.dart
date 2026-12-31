import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/services/preferences_service.dart';
import '../../domain/entities/cart_item.dart';
import 'cart_event.dart';
import 'cart_state.dart';

class CartBloc extends Bloc<CartEvent, CartState> {
  CartBloc() : super(const CartState()) {
    on<AddToCartRequested>(_onAddToCartRequested);
    on<UpdateQuantityRequested>(_onUpdateQuantityRequested);
    on<RemoveFromCartRequested>(_onRemoveFromCartRequested);
    on<ClearCartRequested>(_onClearCartRequested);
    on<EnforcePureVegCartRequested>(_onEnforcePureVegCartRequested);
    on<ApplyCouponRequested>(_onApplyCouponRequested);
    on<RemoveCouponRequested>(_onRemoveCouponRequested);
    on<UpdateCartDistanceRequested>(_onUpdateCartDistanceRequested);
  }

  void _onAddToCartRequested(
    AddToCartRequested event,
    Emitter<CartState> emit,
  ) {
    final newItem = event.item;
    if (sl.isRegistered<PreferencesService>() &&
        sl<PreferencesService>().isPureVeg() &&
        !newItem.isVeg) {
      // Fail closed: block non-veg additions while Pure Veg Mode is active.
      return;
    }
    // If cart is from another kitchen, prompt/replace
    final isNewKitchen =
        state.kitchenId != null && state.kitchenId != newItem.kitchenId;
    final currentList =
        isNewKitchen ? <CartItem>[] : List<CartItem>.from(state.items);

    final existingIndex = currentList.indexWhere((i) =>
        i.dishId == newItem.dishId &&
        i.customizationSummary == newItem.customizationSummary);

    if (existingIndex >= 0) {
      final existing = currentList[existingIndex];
      currentList[existingIndex] = existing.copyWith(
        quantity: existing.quantity + newItem.quantity,
      );
    } else {
      currentList.add(newItem);
    }

    emit(state.copyWith(
      items: currentList,
      kitchenId: newItem.kitchenId,
      kitchenName: newItem.kitchenName,
      billingConfig: newItem.billingConfig,
      clearPromo: isNewKitchen,
      clearServerQuote: isNewKitchen,
    ));
  }

  void _onUpdateQuantityRequested(
    UpdateQuantityRequested event,
    Emitter<CartState> emit,
  ) {
    final currentList = List<CartItem>.from(state.items);
    final index = currentList.indexWhere((i) => i.id == event.cartItemId);
    if (index >= 0) {
      if (event.newQuantity <= 0) {
        currentList.removeAt(index);
      } else {
        currentList[index] =
            currentList[index].copyWith(quantity: event.newQuantity);
      }
    }

    if (currentList.isEmpty) {
      emit(const CartState());
    } else {
      emit(state.copyWith(
        items: currentList,
        clearServerQuote: true,
      ));
    }
  }

  void _onRemoveFromCartRequested(
    RemoveFromCartRequested event,
    Emitter<CartState> emit,
  ) {
    final currentList = List<CartItem>.from(state.items);
    currentList.removeWhere((i) => i.id == event.cartItemId);

    if (currentList.isEmpty) {
      emit(const CartState());
    } else {
      emit(state.copyWith(
        items: currentList,
        clearServerQuote: true,
      ));
    }
  }

  void _onClearCartRequested(
    ClearCartRequested event,
    Emitter<CartState> emit,
  ) {
    emit(const CartState());
  }

  void _onEnforcePureVegCartRequested(
    EnforcePureVegCartRequested event,
    Emitter<CartState> emit,
  ) {
    if (state.items.isEmpty) return;
    final vegOnlyItems = state.items.where((i) => i.isVeg).toList();
    if (vegOnlyItems.length == state.items.length) return;
    if (vegOnlyItems.isEmpty) {
      emit(const CartState());
    } else {
      emit(state.copyWith(
        items: vegOnlyItems,
        clearServerQuote: true,
      ));
    }
  }

  void _onApplyCouponRequested(
    ApplyCouponRequested event,
    Emitter<CartState> emit,
  ) {
    emit(state.copyWith(
      promoCode: event.promoCode,
      discountAmount: event.discountAmount,
    ));
  }

  void _onRemoveCouponRequested(
    RemoveCouponRequested event,
    Emitter<CartState> emit,
  ) {
    emit(state.copyWith(clearPromo: true));
  }

  void _onUpdateCartDistanceRequested(
    UpdateCartDistanceRequested event,
    Emitter<CartState> emit,
  ) {
    emit(state.copyWith(
      distanceKm: event.distanceKm,
      serverDeliveryFee: event.serverDeliveryFee,
      serverPackagingFee: event.serverPackagingFee,
      serverGstAmount: event.serverGstAmount,
      serverGrandTotal: event.serverGrandTotal,
      serverQuote: event.serverQuote,
    ));
  }
}
