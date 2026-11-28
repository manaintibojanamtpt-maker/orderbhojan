import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orderbhojan/features/assistant/domain/models/assistant_intent.dart';
import 'package:orderbhojan/features/assistant/presentation/widgets/assistant_cart_confirmation_card.dart';
import 'package:orderbhojan/features/assistant/presentation/widgets/assistant_language_selector.dart';

void main() {
  group('Assistant Widgets Tests (Milestone 6.6)', () {
    testWidgets('1. AssistantLanguageSelector displays chips and triggers callback', (tester) async {
      String selected = 'unknown';

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AssistantLanguageSelector(
              selectedLanguage: selected,
              onLanguageSelected: (lang) => selected = lang,
            ),
          ),
        ),
      );

      expect(find.text('Auto'), findsOneWidget);
      expect(find.text('తెలుగు'), findsOneWidget);
      expect(find.text('हिंदी'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);

      await tester.tap(find.text('తెలుగు'));
      await tester.pumpAndSettle();
      expect(selected, 'te-IN');

      await tester.tap(find.text('हिंदी'));
      await tester.pumpAndSettle();
      expect(selected, 'hi-IN');
    });

    testWidgets('2. AssistantCartConfirmationCard for BhojanOS Direct shows details and triggers buttons', (tester) async {
      bool confirmed = false;
      bool cancelled = false;

      const directProposal = AssistantCartProposal(
        id: 'prop_direct_1',
        provider: 'direct',
        restaurantId: '18auJPPpmHM5ise0IlRU',
        restaurantName: 'Mana Inti Bojanam',
        dishId: 'dish_dosa_1',
        dishName: 'Masala Dosa',
        quantity: 2,
        unitPrice: 70,
        isVeg: true,
        isSimulated: false,
        status: CartProposalStatus.pending,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AssistantCartConfirmationCard(
              proposal: directProposal,
              onConfirm: () => confirmed = true,
              onCancel: () => cancelled = true,
            ),
          ),
        ),
      );

      expect(find.text('BHOJANOS DIRECT'), findsOneWidget);
      expect(find.text('Mana Inti Bojanam'), findsOneWidget);
      expect(find.text('2x Masala Dosa'), findsOneWidget);
      expect(find.text('₹140'), findsOneWidget);
      expect(find.text('Confirm & Add'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);

      await tester.tap(find.text('Confirm & Add'));
      await tester.pumpAndSettle();
      expect(confirmed, isTrue);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(cancelled, isTrue);
    });
  });
}
