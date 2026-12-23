import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/mesh/demo_mesh_gateway.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // Radio simulée et identifiant fixe, en attendant les ponts natifs.
  runApp(DzRescueApp(gateway: DemoMeshGateway(), userId: 1001));
}
