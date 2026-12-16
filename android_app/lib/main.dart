import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'core/app_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Keep the semantics tree on so screen readers and automated
  // accessibility checks always see the real interface text.
  SemanticsBinding.instance.ensureSemantics();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final controller = AppController();
  runApp(AntApp(controller: controller));
  await controller.start();
}
