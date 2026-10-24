import 'package:kwil/models/models.dart';
import 'package:kwil/pages/editor_page.dart';
import 'package:kwil/services/settings_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('blank save requires a supported filename with an extension',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsService(await SharedPreferences.getInstance());
    final editorKey = GlobalKey<EditorPageState>();
    final file = OpenFile(uri: 'blank://new', name: '', text: 'draft');

    await tester.pumpWidget(MaterialApp(
      home: EditorPage(
        key: editorKey,
        settings: settings,
        tabs: [file],
        selectedIndex: 0,
        onSelectTab: (_) {},
        onAddTab: (_) {},
        onCloseTab: (_) async {},
        onTextChanged: (_, __) {},
        onFileSaved: (_, __, ___, ____) {},
        onRenameTab: (_, name) async => name,
        onNewBlank: () {},
      ),
    ));

    final save = editorKey.currentState!.saveTab(0);
    await tester.pumpAndSettle();
    expect(find.text('Name this file'), findsOneWidget);

    await tester.enterText(
        find.widgetWithText(TextField, 'File name'), 'draft');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.textContaining('supported file name with an extension'),
        findsOneWidget);

    await tester.enterText(
        find.widgetWithText(TextField, 'File name'), 'draft.unknown');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.textContaining('supported file name with an extension'),
        findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await save, isFalse);
    expect(find.text('Name this file'), findsNothing);
  });
}
