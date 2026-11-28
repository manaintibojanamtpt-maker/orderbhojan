import 'package:flutter_test/flutter_test.dart';
import 'package:orderbhojan/features/assistant/domain/models/assistant_intent.dart';
import 'package:orderbhojan/features/assistant/domain/services/assistant_intent_parser.dart';

void main() {
  group('AssistantIntentParser Unit Tests (Milestone 6.6)', () {
    test('1. Multilingual language detection (Telugu, Hindi, English)', () {
      expect(AssistantIntentParser.detectLanguage('2 దోసెలు కావాలి'), 'te-IN');
      expect(AssistantIntentParser.detectLanguage('చికెన్ బిర్యానీ చూపించు'), 'te-IN');
      expect(AssistantIntentParser.detectLanguage('दो प्लेट इडली चाहिए'), 'hi-IN');
      expect(AssistantIntentParser.detectLanguage('बिरयानी दिखाओ'), 'hi-IN');
      expect(AssistantIntentParser.detectLanguage('Find biryani under 200 rupees'), 'en-IN');
      expect(AssistantIntentParser.detectLanguage('Show pure veg nearby'), 'en-IN');
    });

    test('2. Ambiguous and minimal request clarification', () {
      final resUmm = AssistantIntentParser.parse(message: 'umm');
      expect(resUmm.intentType, AssistantIntentType.clarification);
      expect(resUmm.needsClarification, isTrue);

      final resFood = AssistantIntentParser.parse(message: 'food');
      expect(resFood.intentType, AssistantIntentType.clarification);
      expect(resFood.needsClarification, isTrue);

      final resEmpty = AssistantIntentParser.parse(message: '   ');
      expect(resEmpty.intentType, AssistantIntentType.clarification);
      expect(resEmpty.needsClarification, isTrue);
    });

    test('3. Discovery with budget and dietary constraints', () {
      final resBudget = AssistantIntentParser.parse(message: 'Find biryani under 200 rupees');
      expect(resBudget.intentType, AssistantIntentType.search);
      expect(resBudget.searchQuery, 'Biryani');
      expect(resBudget.maxPrice, 200);

      final resVeg = AssistantIntentParser.parse(message: 'Show pure vegetarian restaurants nearby');
      expect(resVeg.intentType, AssistantIntentType.search);
      expect(resVeg.dietaryFilter, 'Veg');

      final resNonVeg = AssistantIntentParser.parse(message: 'నాన్ వెజ్ బిర్యానీ చూపించు');
      expect(resNonVeg.intentType, AssistantIntentType.search);
      expect(resNonVeg.dietaryFilter, 'Non-veg');
      expect(resNonVeg.language, 'te-IN');
    });

    test('4. Direct provider & home kitchen navigation', () {
      final resBiryani = AssistantIntentParser.parse(message: 'Find chicken dum biryani');
      expect(resBiryani.intentType, AssistantIntentType.search);
      expect(resBiryani.searchProvider, 'all');
      expect(resBiryani.searchQuery, 'Chicken Biryani');

      final resKitchens = AssistantIntentParser.parse(message: 'Show home kitchens near me');
      expect(resKitchens.intentType, AssistantIntentType.navigation);
      expect(resKitchens.navigationRoute, '/kitchens');
    });

    test('5. Order status queries for Direct', () {
      final resDirectOrder = AssistantIntentParser.parse(message: 'What is the status of my order?');
      expect(resDirectOrder.intentType, AssistantIntentType.orderStatus);
      expect(resDirectOrder.orderQuery?.provider, 'direct');
      expect(resDirectOrder.orderQuery?.queryType, 'latest_order_status');
      expect(resDirectOrder.navigationRoute, '/orders');

      final resDirectHistory = AssistantIntentParser.parse(message: 'Show my previous orders');
      expect(resDirectHistory.intentType, AssistantIntentType.orderStatus);
      expect(resDirectHistory.orderQuery?.provider, 'direct');
      expect(resDirectHistory.orderQuery?.queryType, 'order_history');
      expect(resDirectHistory.navigationRoute, '/orders');
    });

    test('6. Cart mutation proposal safety: always pending confirmation', () {
      final resDirectDosa = AssistantIntentParser.parse(message: 'Add two masala dosas');
      expect(resDirectDosa.intentType, AssistantIntentType.cartProposal);
      expect(resDirectDosa.cartProposal, isNotNull);
      final propDirect = resDirectDosa.cartProposal!;
      expect(propDirect.provider, 'direct');
      expect(propDirect.dishName, 'Masala Dosa');
      expect(propDirect.quantity, 2);
      expect(propDirect.unitPrice, 70);
      expect(propDirect.totalPrice, 140);
      expect(propDirect.isSimulated, isFalse);
      expect(propDirect.status, CartProposalStatus.pending);
    });

    test('7. Checkout handoff without automatic order placement', () {
      final resCheckout = AssistantIntentParser.parse(message: 'Proceed to checkout');
      expect(resCheckout.intentType, AssistantIntentType.checkoutHandoff);
      expect(resCheckout.navigationRoute, '/checkout');
    });
  });
}
