import 'package:flutter/widgets.dart';
import 'app.dart';

/// Starts the application and installs the root provider container.
void bootstrap() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const BaselineApp());
}
