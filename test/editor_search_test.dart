import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kwil/models/models.dart';
import 'package:kwil/pages/editor_page.dart';
import 'package:kwil/services/settings_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('find cycles through matches and replace actions edit the buffer',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = SettingsService(prefs);
    final file = OpenFile(
      uri: 'content://test/document.txt',
      name: 'document.txt',
      text: 'cat cat',
    );
    String? changedText;

    await tester.pumpWidget(MaterialApp(
      home: EditorPage(
        settings: settings,
        tabs: [file],
        selectedIndex: 0,
        onSelectTab: (_) {},
        onAddTab: (_) {},
        onCloseTab: (_) async {},
        onTextChanged: (_, text) => changedText = text,
        onFileSaved: (_, __, ___, ____) {},
        onRenameTab: (_, name) async => name,
        onNewBlank: () {},
      ),
    ));

    await tester.tap(find.byTooltip('Find'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Find'), 'cat');
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down));
    await tester.pump();
    expect(find.text('1/2'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down));
    await tester.pump();
    expect(find.text('2/2'), findsOneWidget);

    await tester.enterText(
        find.widgetWithText(TextField, 'Replace with'), 'dog');
    await tester.tap(find.widgetWithText(TextButton, 'Replace'));
    await tester.pump();
    expect(changedText, 'cat dog');

    await tester.tap(find.widgetWithText(TextButton, 'Replace all'));
    await tester.pump();
    expect(changedText, 'dog dog');
  });
}
