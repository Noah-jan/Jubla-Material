import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'data/storage/storage.dart';
import 'data/store.dart';
import 'ui/home_shell.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = Store(await createPlatformStorage());
  await store.load();
  runApp(JublaMaterialApp(store: store));
}

class JublaMaterialApp extends StatelessWidget {
  const JublaMaterialApp({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: store,
      child: MaterialApp(
        title: 'Jubla Material',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        locale: const Locale('de', 'CH'),
        supportedLocales: const [Locale('de', 'CH'), Locale('de')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const HomeShell(),
      ),
    );
  }
}
