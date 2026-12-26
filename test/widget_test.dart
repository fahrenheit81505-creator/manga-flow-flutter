import 'package:flutter_test/flutter_test.dart';
import 'package:manga_flow/main.dart';
import 'package:manga_flow/state/app_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('renders 4 main navigation tabs and switches cleanly',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = AppController();
    await controller.init(seedDemo: false, checkStorage: false);

    await tester.pumpWidget(MangaFlowApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('漫流書架'), findsOneWidget);
    expect(find.text('書架'), findsOneWidget);
    expect(find.text('匯入網址'), findsWidgets);
    expect(find.text('紀錄'), findsOneWidget);
    expect(find.text('設定'), findsOneWidget);

    // Switch to Import tab
    await tester.tap(find.text('匯入網址').last);
    await tester.pumpAndSettle();
    expect(find.text('貼上網址抓內容'), findsOneWidget);
    expect(find.text('自動抓取內容'), findsOneWidget);

    // Trigger empty validation message
    await tester.tap(find.text('自動抓取內容'));
    await tester.pumpAndSettle();
    expect(find.text('請先貼上漫畫頁面或目錄網址'), findsOneWidget);

    // Switch to Settings tab
    await tester.tap(find.text('設定'));
    await tester.pumpAndSettle();
    expect(find.text('閱讀與抓取設定'), findsOneWidget);
    expect(find.text('防盜鏈與代理轉發'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('離線空間與快取管理'),
      300,
      scrollable: find.byWidgetPredicate(
        (w) =>
            w is Scrollable &&
            w.axisDirection == AxisDirection.down &&
            w.restorationId != 'editable',
      ),
    );
    expect(find.text('離線空間與快取管理'), findsOneWidget);

    // Switch to History tab
    await tester.tap(find.text('紀錄'));
    await tester.pumpAndSettle();
    expect(find.text('尚無閱讀紀錄'), findsOneWidget);
  });
}
