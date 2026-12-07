import 'package:material_ui/material_ui.dart';

import 'data/database.dart';
import 'data/work_repository.dart';
import 'ui/home_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(KolkoYoshApp(repository: WorkRepository(AppDatabase())));
}

class KolkoYoshApp extends StatelessWidget {
  const KolkoYoshApp({super.key, required this.repository});

  final WorkRepository repository;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KolkoYosh',
      // The app's own text is Croatian, so Flutter's built-in widgets (time
      // picker, dates, OK/Cancel) are too.
      locale: const Locale('hr'),
      supportedLocales: const [Locale('hr')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(colorScheme: .fromSeed(seedColor: Colors.teal)),
      home: HomeScreen(repository: repository),
    );
  }
}
