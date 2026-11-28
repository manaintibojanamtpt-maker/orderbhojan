import '../models/assistant_intent.dart';

class AssistantIntentParser {
  static const String defaultKitchenId = '18auJPPpmHM5ise0IlRU';
  static const String defaultKitchenName = 'Mana Inti Bojanam';

  /// Detect language code: 'te-IN', 'hi-IN', 'en-IN'
  static String detectLanguage(String text, {String preferred = 'unknown'}) {
    if (preferred != 'unknown') return preferred;
    if (RegExp(r'[\u0C00-\u0C7F]').hasMatch(text)) {
      return 'te-IN';
    }
    if (RegExp(r'[\u0900-\u097F]').hasMatch(text)) {
      return 'hi-IN';
    }
    return 'en-IN';
  }

  /// Parse user speech or text input into structured AssistantResponse
  static AssistantResponse parse({
    required String message,
    String? preferredLanguage,
    String? currentKitchenId,
    String? currentKitchenName,
  }) {
    final trimmed = message.trim();
    final lang = detectLanguage(trimmed, preferred: preferredLanguage ?? 'unknown');
    final lower = trimmed.toLowerCase();

    if (trimmed.isEmpty) {
      return _buildClarificationResponse(
        lang,
        'Please say a dish name, restaurant, or ask for your order status.',
      );
    }

    // 0. Extremely brief or ambiguous utterances requiring clarification
    if (lower == 'umm' ||
        lower == 'uh' ||
        lower == 'hello' && trimmed.split(' ').length == 1 ||
        lower == 'kya' ||
        lower == 'emi' ||
        lower == 'something' ||
        lower == 'food') {
      return _buildClarificationResponse(
        lang,
        _getClarificationPrompt(lang),
      );
    }

    // 1. Order Status Queries
    if (_isOrderStatusQuery(lower)) {
      final isHistory = lower.contains('previous') ||
          lower.contains('past') ||
          lower.contains('history') ||
          lower.contains('old') ||
          lower.contains('మునుపటి') ||
          lower.contains('पिछले');

      const provider = 'direct';
      final queryType = isHistory ? 'order_history' : 'latest_order_status';

      final reply = lang == 'te-IN'
          ? 'మీ భోజన్ డైరెక్ట్ ఆర్డర్ స్టేటస్ తనిఖీ చేస్తున్నాను.'
          : (lang == 'hi-IN'
              ? 'आपके भोजन डायरेक्ट ऑर्डर का स्टेटस चेक कर रहे हैं।'
              : 'Checking the live status of your BhojanOS Direct order.');

      return AssistantResponse(
        reply: reply,
        intentType: AssistantIntentType.orderStatus,
        language: lang,
        orderQuery: AssistantOrderQuery(
          provider: provider,
          queryType: queryType,
        ),
        navigationRoute: '/orders',
        suggestions: [
          'Track live order',
          'Order again',
        ],
      );
    }

    // 2. Checkout & Order Placement Handoff
    if (_isCheckoutHandoff(lower)) {
      const route = '/checkout';

      final reply = lang == 'te-IN'
          ? 'ఖచ్చితంగా! మీ ఆర్డర్ సమీక్షించి చెల్లించడానికి చెక్‌అవుట్ పేజీకి తీసుకువెళుతున్నాను.'
          : (lang == 'hi-IN'
              ? 'ज़रूर! आपका ऑर्डर रिव्यू और पेमेंट करने के लिए चेकआउट स्क्रीन खोल रहे हैं।'
              : 'Taking you to checkout to review your bill and confirm your delivery details.');

      return AssistantResponse(
        reply: reply,
        intentType: AssistantIntentType.checkoutHandoff,
        language: lang,
        navigationRoute: route,
        suggestions: ['Review Cart', 'Back to Menu'],
      );
    }

    // 3. Navigation Intents (Evaluate before generic discovery or search)
    if (_isNavigationIntent(lower)) {
      if (lower.contains('kitchen') ||
          lower.contains('home') ||
          lower.contains('వంటిల్లు') ||
          lower.contains('హోమ్') ||
          lower.contains('घर') ||
          lower.contains('किचन')) {
        return AssistantResponse(
          reply: lang == 'te-IN'
              ? 'మీ సమీపంలో ఉన్న డైరెక్ట్ హోమ్ కిచెన్లను చూపిస్తున్నాను.'
              : (lang == 'hi-IN'
                  ? 'आपके नज़दीक के होम किचन दिखा रहे हैं।'
                  : 'Showing authenticated home kitchens near you.'),
          intentType: AssistantIntentType.navigation,
          language: lang,
          navigationRoute: '/kitchens',
          suggestions: ['Mana Inti Bojanam', 'Veg Thali Kitchens'],
        );
      }
    }

    // 4. Cart Addition Proposal (CRITICAL SAFETY: ALWAYS PENDING CONFIRMATION)
    if (_isCartAdditionIntent(lower)) {
      final proposal = _extractCartProposal(
        lower,
        currentKitchenId: currentKitchenId,
        currentKitchenName: currentKitchenName,
      );

      if (proposal != null) {
        final totalStr = '₹${proposal.totalPrice}';
        const providerLabel = 'BhojanOS Direct';

        final reply = lang == 'te-IN'
            ? '${proposal.restaurantName} ($providerLabel) నుండి ${proposal.quantity}x ${proposal.dishName} ($totalStr) మీ కార్ట్‌కు జోడించమంటారా? దయచేసి క్రింద నిర్ధారించండి.'
            : (lang == 'hi-IN'
                ? 'क्या आप ${proposal.restaurantName} ($providerLabel) से ${proposal.quantity}x ${proposal.dishName} ($totalStr) कार्ट में जोड़ना चाहते हैं? कृपया नीचे कन्फर्म करें।'
                : 'Would you like to add ${proposal.quantity}x ${proposal.dishName} ($totalStr) from ${proposal.restaurantName} ($providerLabel) to your cart? Please confirm below.');

        return AssistantResponse(
          reply: reply,
          intentType: AssistantIntentType.cartProposal,
          language: lang,
          cartProposal: proposal,
          suggestions: [
            'Confirm & Add',
            'Cancel',
            'Change quantity',
          ],
        );
      }
    }

    // 5. Discovery & Search Intents
    if (_isDiscoveryOrSearch(lower)) {
      const provider = 'all';
      final dietary = _extractDietaryFilter(lower);
      final maxPrice = _extractMaxPrice(lower);
      final cleanDishQuery = _extractDishSearchTerm(lower);

      final reply = lang == 'te-IN'
          ? 'మీ కోసం శోధిస్తున్నాను: ${cleanDishQuery.isNotEmpty ? cleanDishQuery : "తాజా వంటకాలు"}${dietary != null ? " ($dietary)" : ""}${maxPrice != null ? " (₹$maxPrice లోపు)" : ""}.'
          : (lang == 'hi-IN'
              ? 'आपके लिए ढूँढ रहे हैं: ${cleanDishQuery.isNotEmpty ? cleanDishQuery : "ताज़ा व्यंजन"}${dietary != null ? " ($dietary)" : ""}${maxPrice != null ? " (₹$maxPrice के अंदर)" : ""}.'
              : 'Searching for ${cleanDishQuery.isNotEmpty ? cleanDishQuery : "delicious food"}${dietary != null ? " ($dietary)" : ""}${maxPrice != null ? " under ₹$maxPrice" : ""}.');

      return AssistantResponse(
        reply: reply,
        intentType: AssistantIntentType.search,
        language: lang,
        searchQuery: cleanDishQuery,
        searchProvider: provider,
        dietaryFilter: dietary,
        maxPrice: maxPrice,
        navigationRoute: '/search',
        suggestions: [
          'Filter Pure Veg',
          'Under ₹200',
          'Home Kitchens',
        ],
      );
    }

    // 6. Informational / General Conversational Fallback
    final reply = lang == 'te-IN'
        ? 'నమస్తే! నేను అపర్ణని. మీరు బిర్యానీ, దోశ, థాలీ లేదా హోమ్ కిచెన్ల గురించి అడగవచ్చు. నేను మీ ఆర్డర్‌ను సిద్ధం చేయడానికి సహాయం చేస్తాను.'
        : (lang == 'hi-IN'
            ? 'नमस्ते! मैं अपर्णा हूँ। आप मुझसे बिरयानी, डोसा, थाली या होम किचन के बारे में पूछ सकते हैं।'
            : "Namaste! I'm Aparna. You can ask for dishes under a budget, explore home kitchens, and prepare your cart safely.");

    return AssistantResponse(
      reply: reply,
      intentType: AssistantIntentType.informational,
      language: lang,
      suggestions: [
        'Find biryani under 200',
        'Show pure veg nearby',
        'Show home kitchens near me',
        'What is my order status?',
      ],
    );
  }

  // --- Helper parsers ---

  static bool _isOrderStatusQuery(String text) {
    final hasOrderWord = text.contains('order') ||
        text.contains('ఆర్డర్') ||
        text.contains('ऑर्डर');
    final hasStatusWord = text.contains('status') ||
        text.contains('track') ||
        text.contains('where is') ||
        text.contains('previous') ||
        text.contains('past') ||
        text.contains('history') ||
        text.contains('old') ||
        text.contains('స్టేటస్') ||
        text.contains('ఎక్కడ') ||
        text.contains('మునుపటి') ||
        text.contains('स्टेटस') ||
        text.contains('कहाँ') ||
        text.contains('पिछले');

    return (hasOrderWord && hasStatusWord) ||
        text.contains('order status') ||
        text.contains('status of my order') ||
        text.contains('track') ||
        text.contains('where is my food') ||
        text.contains('my orders') ||
        text.contains('ఆర్డర్ స్టేటస్') ||
        text.contains('ఎక్కడ ఉంది') ||
        text.contains('ऑर्डर स्टेटस') ||
        text.contains('कहाँ है');
  }

  static bool _isCheckoutHandoff(String text) {
    return text.contains('checkout') ||
        text.contains('place order') ||
        text.contains('pay now') ||
        text.contains('payment') ||
        text.contains('proceed to checkout') ||
        text.contains('बिल') ||
        text.contains('చెక్‌అవుట్') ||
        text.contains('చెల్లించు');
  }

  static bool _isCartAdditionIntent(String text) {
    return text.contains('add') ||
        text.contains('put') ||
        text.contains('dalo') ||
        text.contains('de do') ||
        text.contains('కావాలి') ||
        text.contains('జోడించు') ||
        text.contains('యాడ్');
  }

  static bool _isDiscoveryOrSearch(String text) {
    return text.contains('find') ||
        text.contains('search') ||
        text.contains('show') ||
        text.contains('under ') ||
        text.contains('below ') ||
        text.contains('veg') ||
        text.contains('biryani') ||
        text.contains('dosa') ||
        text.contains('thali') ||
        text.contains('दिखाओ') ||
        text.contains('ढूँढो') ||
        text.contains('చూపించు') ||
        text.contains('వెతుకు');
  }

  static bool _isNavigationIntent(String text) {
    return text.contains('open ') ||
        text.contains('go to ') ||
        text.contains('show kitchens') ||
        text.contains('kitchens near me') ||
        text.contains('home kitchens') ||
        text.contains('హోమ్ కిచెన్') ||
        text.contains('వంటిల్లు') ||
        text.contains('होम किचन');
  }

  static String? _extractDietaryFilter(String text) {
    if (text.contains('non-veg') ||
        text.contains('non veg') ||
        text.contains('chicken') ||
        text.contains('mutton') ||
        text.contains('నాన్ వెజ్') ||
        text.contains('మాంసాహార') ||
        text.contains('मांसाहारी')) {
      return 'Non-veg';
    }
    if (text.contains('pure veg') ||
        text.contains('vegetarian') ||
        text.contains('veg only') ||
        text.contains('వెజ్') ||
        text.contains('శాకాహార') ||
        text.contains('शाकाहारी')) {
      return 'Veg';
    }
    return null;
  }

  static int? _extractMaxPrice(String text) {
    final match = RegExp(r'(?:under|below|less than|within|లోపు|అండర్|కే అందర్|తక్కువ)\s*(?:₹|rs\.?|rupees)?\s*(\d+)', caseSensitive: false).firstMatch(text);
    if (match != null) {
      return int.tryParse(match.group(1) ?? '');
    }
    final numMatch = RegExp(r'(\d+)\s*(?:rupees|rs|రూపాయలు|रुपये)', caseSensitive: false).firstMatch(text);
    if (numMatch != null) {
      return int.tryParse(numMatch.group(1) ?? '');
    }
    return null;
  }

  static String _extractDishSearchTerm(String text) {
    if (text.contains('biryani') || text.contains('బిర్యానీ') || text.contains('बिरयानी')) {
      return text.contains('chicken') ? 'Chicken Biryani' : 'Biryani';
    }
    if (text.contains('dosa') || text.contains('దోశ') || text.contains('దోసె') || text.contains('डोसा')) {
      return 'Masala Dosa';
    }
    if (text.contains('idli') || text.contains('ఇడ్లీ') || text.contains('इडली')) {
      return 'Idli';
    }
    if (text.contains('thali') || text.contains('భోజనం') || text.contains('थाली')) {
      return 'Thali';
    }
    if (text.contains('paneer') || text.contains('పన్నీర్') || text.contains('पनीर')) {
      return 'Paneer';
    }
    return '';
  }

  static AssistantCartProposal? _extractCartProposal(
    String lower, {
    String? currentKitchenId,
    String? currentKitchenName,
  }) {
    // Quantity extraction
    int quantity = 1;
    if (lower.contains('2') || lower.contains('two') || lower.contains('rendu') || lower.contains('do ')) {
      quantity = 2;
    } else if (lower.contains('3') || lower.contains('three') || lower.contains('moodu') || lower.contains('teen')) {
      quantity = 3;
    } else if (lower.contains('4') || lower.contains('four') || lower.contains('char')) {
      quantity = 4;
    }

    const provider = 'direct';
    const isSimulated = false;

    final restaurantId = currentKitchenId ?? defaultKitchenId;
    final restaurantName = currentKitchenName ?? defaultKitchenName;

    // Identify dish
    if (lower.contains('dosa') || lower.contains('దోశ') || lower.contains('దోసె') || lower.contains('डोसा')) {
      return AssistantCartProposal(
        id: 'prop_${DateTime.now().millisecondsSinceEpoch}_dosa',
        provider: provider,
        restaurantId: restaurantId,
        restaurantName: restaurantName,
        dishId: '18auJPPpmHM5ise0IlRU_dosa',
        dishName: 'Masala Dosa',
        quantity: quantity,
        unitPrice: 70,
        isVeg: true,
        isSimulated: isSimulated,
      );
    }

    if (lower.contains('biryani') || lower.contains('బిర్యానీ') || lower.contains('बिरयानी')) {
      final isVegBiryani = lower.contains('veg') || lower.contains('శాకాహార') || lower.contains('शाकाहारी');
      return AssistantCartProposal(
        id: 'prop_${DateTime.now().millisecondsSinceEpoch}_biryani',
        provider: provider,
        restaurantId: restaurantId,
        restaurantName: restaurantName,
        dishId: isVegBiryani ? 'dish_veg_biryani_01' : 'n9Hb7NcnEK8N2KXcpi01',
        dishName: isVegBiryani ? 'Veg Dum Biryani' : 'Chicken Dum Biryani',
        quantity: quantity,
        unitPrice: isVegBiryani ? 180 : 249,
        isVeg: isVegBiryani,
        isSimulated: isSimulated,
      );
    }

    if (lower.contains('idli') || lower.contains('ఇడ్లీ') || lower.contains('इडली')) {
      return AssistantCartProposal(
        id: 'prop_${DateTime.now().millisecondsSinceEpoch}_idli',
        provider: provider,
        restaurantId: restaurantId,
        restaurantName: restaurantName,
        dishId: 'lefRuMD7fpGsZ914cXvu',
        dishName: 'Steamed Idli (3 pcs)',
        quantity: quantity,
        unitPrice: 60,
        isVeg: true,
        isSimulated: isSimulated,
      );
    }

    if (lower.contains('paneer') || lower.contains('పన్నీర్') || lower.contains('पनीर')) {
      return AssistantCartProposal(
        id: 'prop_${DateTime.now().millisecondsSinceEpoch}_paneer',
        provider: provider,
        restaurantId: restaurantId,
        restaurantName: restaurantName,
        dishId: 'dish_paneer_masala_01',
        dishName: 'Paneer Butter Masala',
        quantity: quantity,
        unitPrice: 199,
        isVeg: true,
        isSimulated: isSimulated,
      );
    }

    if (lower.contains('thali') || lower.contains('భోజనం') || lower.contains('थाली') || lower.contains('meal')) {
      return AssistantCartProposal(
        id: 'prop_${DateTime.now().millisecondsSinceEpoch}_thali',
        provider: provider,
        restaurantId: restaurantId,
        restaurantName: restaurantName,
        dishId: 'obr_dish_thali_001',
        dishName: 'Andhra Veg Thali (Mini)',
        quantity: quantity,
        unitPrice: 149,
        isVeg: true,
        isSimulated: isSimulated,
      );
    }

    return null;
  }

  static AssistantResponse _buildClarificationResponse(String lang, String prompt) {
    return AssistantResponse(
      reply: prompt,
      intentType: AssistantIntentType.clarification,
      language: lang,
      needsClarification: true,
      suggestions: [
        'Masala Dosa',
        'Chicken Biryani under 200',
        'Pure Veg Thali',
      ],
    );
  }

  static String _getClarificationPrompt(String lang) {
    switch (lang) {
      case 'te-IN':
        return 'నమస్తే! మీరు ఏమి ఆర్డర్ చేయాలనుకుంటున్నారో లేదా ఏ వంటిల్లు శోధించాలో కొంచెం వివరంగా చెప్పండి.';
      case 'hi-IN':
        return 'नमस्ते! आप कौन सा व्यंजन या रेस्टोरेंट ढूँढ रहे हैं, कृपया स्पष्ट रूप से बताएं।';
      default:
        return 'Could you clarify what dish or restaurant you are looking for?';
    }
  }
}
