import 'package:digitask/main.dart';
import 'package:digitask/providers/app_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('app boots to orders list with credit footer', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: const DigiTaskApp(),
      ),
    );

    // Allow bootstrap + mock API latency.
    await tester.pumpAndSettle(const Duration(seconds: 2));

    expect(find.text('Orders'), findsOneWidget);
    expect(find.textContaining('Digital Heroes Training Task'), findsWidgets);
  });
}
