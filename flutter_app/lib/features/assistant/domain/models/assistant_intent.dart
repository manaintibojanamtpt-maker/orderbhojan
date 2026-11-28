import 'package:equatable/equatable.dart';

enum AssistantIntentType {
  informational,
  search,
  cartProposal,
  orderStatus,
  navigation,
  checkoutHandoff,
  clarification,
}

enum CartProposalStatus {
  pending,
  confirmed,
  cancelled,
}

class AssistantCartProposal extends Equatable {
  final String id;
  final String provider; // 'direct'
  final String restaurantId;
  final String restaurantName;
  final String dishId;
  final String dishName;
  final int quantity;
  final int unitPrice;
  final bool isVeg;
  final bool isSimulated;
  final CartProposalStatus status;

  int get totalPrice => quantity * unitPrice;

  const AssistantCartProposal({
    required this.id,
    required this.provider,
    required this.restaurantId,
    required this.restaurantName,
    required this.dishId,
    required this.dishName,
    required this.quantity,
    required this.unitPrice,
    this.isVeg = true,
    this.isSimulated = false,
    this.status = CartProposalStatus.pending,
  });

  AssistantCartProposal copyWith({
    String? id,
    String? provider,
    String? restaurantId,
    String? restaurantName,
    String? dishId,
    String? dishName,
    int? quantity,
    int? unitPrice,
    bool? isVeg,
    bool? isSimulated,
    CartProposalStatus? status,
  }) {
    return AssistantCartProposal(
      id: id ?? this.id,
      provider: provider ?? this.provider,
      restaurantId: restaurantId ?? this.restaurantId,
      restaurantName: restaurantName ?? this.restaurantName,
      dishId: dishId ?? this.dishId,
      dishName: dishName ?? this.dishName,
      quantity: quantity ?? this.quantity,
      unitPrice: unitPrice ?? this.unitPrice,
      isVeg: isVeg ?? this.isVeg,
      isSimulated: isSimulated ?? this.isSimulated,
      status: status ?? this.status,
    );
  }

  @override
  List<Object?> get props => [
        id,
        provider,
        restaurantId,
        restaurantName,
        dishId,
        dishName,
        quantity,
        unitPrice,
        isVeg,
        isSimulated,
        status,
      ];
}

class AssistantOrderQuery extends Equatable {
  final String provider; // 'direct'
  final String queryType; // 'latest_order_status' or 'order_history'
  final String? orderId;

  const AssistantOrderQuery({
    required this.provider,
    required this.queryType,
    this.orderId,
  });

  @override
  List<Object?> get props => [provider, queryType, orderId];
}

class AssistantResponse extends Equatable {
  final String reply;
  final AssistantIntentType intentType;
  final String language; // 'te-IN', 'hi-IN', 'en-IN', 'unknown'
  final AssistantCartProposal? cartProposal;
  final AssistantOrderQuery? orderQuery;
  final String? searchQuery;
  final String? searchProvider; // 'direct', 'all'
  final String? dietaryFilter; // 'Veg', 'Non-veg'
  final int? maxPrice;
  final String? navigationRoute;
  final List<String> suggestions;
  final bool needsClarification;

  const AssistantResponse({
    required this.reply,
    required this.intentType,
    this.language = 'unknown',
    this.cartProposal,
    this.orderQuery,
    this.searchQuery,
    this.searchProvider,
    this.dietaryFilter,
    this.maxPrice,
    this.navigationRoute,
    this.suggestions = const [],
    this.needsClarification = false,
  });

  @override
  List<Object?> get props => [
        reply,
        intentType,
        language,
        cartProposal,
        orderQuery,
        searchQuery,
        searchProvider,
        dietaryFilter,
        maxPrice,
        navigationRoute,
        suggestions,
        needsClarification,
      ];
}
