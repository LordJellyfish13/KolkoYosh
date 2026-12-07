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
      theme: ThemeData(colorScheme: .fromSeed(seedColor: Colors.teal)),
      home: HomeScreen(repository: repository),
    );
  }
}
