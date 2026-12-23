import 'dart:io';

import 'package:dzrescue_mesh/app.dart';
import 'package:dzrescue_mesh/core/mesh/mesh_gateway.dart';
import 'package:dzrescue_mesh/core/protocol/sos_packet.dart';
import 'package:dzrescue_mesh/core/theme/app_theme.dart';
import 'package:dzrescue_mesh/features/beacon/beacon_controller.dart';
import 'package:dzrescue_mesh/features/beacon/beacon_screen.dart';
import 'package:dzrescue_mesh/features/radar/radar_screen.dart';
import 'package:dzrescue_mesh/core/mesh/demo_mesh_gateway.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_gateway.dart';

void main() {
  setUpAll(() async {
    debugPrint(
      'ICONS ${Icons.radar_rounded.fontFamily} ${Icons.radar_rounded.fontPackage}',
    );
    final dir =
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    Future<ByteData> read(String f) async =>
        ByteData.sublistView(File('$dir/$f').readAsBytesSync());
    final r = FontLoader('Roboto');
    for (final f
        in Directory(dir)
            .listSync()
            .map((e) => e.path.split('/').last)
            .where((f) => f.toLowerCase().startsWith('roboto-'))) {
      r.addFont(read(f));
    }
    await r.load();
    final m =
        FontLoader(
          Icons.radar_rounded.fontPackage == null
              ? Icons.radar_rounded.fontFamily!
              : 'packages/${Icons.radar_rounded.fontPackage}/${Icons.radar_rounded.fontFamily}',
        )..addFont(
          read(
            Directory(dir)
                .listSync()
                .map((e) => e.path.split('/').last)
                .firstWhere((f) => f.endsWith('.otf')),
          ),
        );
    await m.load();
  });
  Future<void> shot(
    WidgetTester t,
    String name,
    Widget app,
    Future<void> Function() act, {
    Size size = const Size(390, 844),
  }) async {
    t.view
      ..physicalSize = size * 2
      ..devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(app);
    await act();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/$name.png'),
    );
    await t.pumpWidget(const SizedBox());
  }

  Widget wrap(Widget w) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildAppTheme(),
    home: Builder(builder: (_) => w),
  );
  final small = const Size(360, 640);
  for (final (suffix, size) in [
    ('', const Size(390, 844)),
    ('_small', small),
  ]) {
    testWidgets('beacon$suffix', (t) async {
      final g = FakeGateway(
        device: DeviceStatus(batteryPercent: 18, fix: fixAt(36.4581, 4.1294)),
      );
      final b = BeaconController(gateway: g, userId: 7);
      await shot(
        t,
        'beacon_idle$suffix',
        wrap(BeaconScreen(controller: b)),
        () async {},
        size: size,
      );
      await shot(
        t,
        'beacon_active$suffix',
        wrap(BeaconScreen(controller: b)),
        () async {
          await b.start();
          for (var i = 0; i < 4; i++) {
            g.receive(g.sent.first.relayed()!, at: DateTime.now(), from: '$i');
          }
          await t.pump();
          await t.pump(const Duration(milliseconds: 900));
        },
        size: size,
      );
      b.dispose();
    });
    for (final (name, own, heading, rssi, ttl) in [
      ('near', 36.45805, 0.0, -86, 10),
      ('mid', 36.4579, 320.0, -98, 10),
      ('relayed', 36.4551, 40.0, -70, 8),
    ]) {
      testWidgets('radar $name$suffix', (t) async {
        final g = FakeGateway(
          device: DeviceStatus(
            batteryPercent: 78,
            fix: fixAt(own, 4.1294),
            headingDegrees: heading,
          ),
        );
        var now = t0;
        await shot(
          t,
          'radar_$name$suffix',
          wrap(
            RadarScreen(
              gateway: g,
              ownUserId: 7,
              now: () => now,
              onOpenMap: (_) {},
            ),
          ),
          () async {
            for (var i = 0; i < 12; i++) {
              now = now.add(const Duration(seconds: 1));
              g.receive(
                victim(
                  ttl: ttl,
                  fix: fixAt(
                    36.4581,
                    4.1294,
                    at: t0.subtract(const Duration(minutes: 2)),
                  ),
                ),
                at: now,
                rssi: i < 6 ? rssi - 6 : rssi,
              );
            }
            if (name == 'mid') {
              g.receive(
                victim(userId: 9001, status: VictimStatus.critical),
                at: now,
              );
            }
            await t.pump(const Duration(milliseconds: 1));
            await t.pump(const Duration(milliseconds: 700));
          },
          size: size,
        );
      });
    }
  }
  testWidgets('home + démo de bout en bout', (t) async {
    final demo = DemoMeshGateway();
    await shot(t, 'home', DzRescueApp(gateway: demo, userId: 1001), () async {
      await t.pump();
      await t.tap(find.text("Je cherche quelqu'un"));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      for (var i = 0; i < 30; i++) {
        await t.pump(const Duration(seconds: 1));
      }
      expect(find.textContaining('mètres'), findsOneWidget);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('shots/demo_radar.png'),
      );
      await t.tap(find.byTooltip('Retour'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.text("J'ai besoin d'aide"));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.textContaining('ACTIVER'));
      await t.pump();
      for (var i = 0; i < 12; i++) {
        await t.pump(const Duration(seconds: 1));
      }
      expect(find.text('4 relais proches'), findsOneWidget);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('shots/demo_beacon.png'),
      );
      await t.tap(find.byTooltip('Retour'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
    });
    demo.dispose();
  });
}
