import 'package:material_ui/material_ui.dart';
import 'screens/home_shell.dart';
import 'state/app_controller.dart';
import 'theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = AppController();
  runApp(MangaFlowApp(controller: controller));
  await controller.init();
}

class MangaFlowApp extends StatelessWidget {
  final AppController controller;

  const MangaFlowApp({
    super.key,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return MaterialApp(
          title: '漫流 MangaFlow',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: controller.settings.themeMode,
          home: HomeShell(controller: controller),
        );
      },
    );
  }
}
