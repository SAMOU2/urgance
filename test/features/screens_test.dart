import 'package:dzrescue_mesh/core/geo/gps_fix.dart';
import 'package:dzrescue_mesh/core/mesh/mesh_gateway.dart';
import 'package:dzrescue_mesh/core/theme/app_theme.dart';
import 'package:dzrescue_mesh/features/beacon/beacon_controller.dart';
import 'package:dzrescue_mesh/features/beacon/beacon_screen.dart';
import 'package:dzrescue_mesh/features/beacon/slide_to_cancel.dart';
import 'package:dzrescue_mesh/features/beacon/sos_button.dart';
import 'package:dzrescue_mesh/features/radar/radar_screen.dart';
import 'package:dzrescue_mesh/features/radar/radar_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_gateway.dart';

void main() {
  late FakeGateway gateway;

  setUp(
    () => gateway = FakeGateway(
      device: DeviceStatus(
        batteryPercent: 18,
        fix: fixAt(36.4581, 4.1294),
        headingDegrees: 0,
      ),
    ),
  );

  Future<void> pumpApp(
    WidgetTester tester,
    Widget screen, {
    Size size = const Size(411, 860),
    double textScale = 1,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: screen,
      ),
    );
  }

  /// Les minuteurs du contrôleur doivent s'arrêter avant la fin du test.
  Future<void> withBeacon(
    Future<void> Function(BeaconController beacon) body,
  ) async {
    final beacon = BeaconController(gateway: gateway, userId: 7);
    try {
      await body(beacon);
    } finally {
      beacon.dispose();
    }
  }

  Widget radarScreen({ValueChanged<GpsFix>? onOpenMap}) => RadarScreen(
    gateway: gateway,
    ownUserId: 7,
    now: () => t0,
    onOpenMap: onOpenMap ?? (_) {},
  );

  void receiveDirect(int rssi) {
    for (var i = 0; i < 5; i++) {
      gateway.receive(
        victim(fix: fixAt(36.4582, 4.1294)),
        at: t0,
        rssi: rssi,
      );
    }
  }

  testWidgets(
    'un appui active la balise, un glissé complet la coupe',
    (tester) => withBeacon((beacon) async {
      await pumpApp(tester, BeaconScreen(controller: beacon));
      expect(tester.getSize(find.byType(SosButton)), const Size(200, 200));
      expect(find.byType(SlideToCancel), findsNothing);

      await tester.tap(find.byType(SosButton));
      await tester.pump();
      expect(find.text('BALISE SOS\nACTIVE'), findsOneWidget);

      final slider = tester.getRect(find.byType(SlideToCancel));
      final thumb = Offset(slider.left + 32, slider.center.dy);

      // Un simple appui, un glissé incomplet ou parti du milieu ne coupent rien.
      await tester.tapAt(thumb);
      await tester.dragFrom(thumb, Offset(slider.width * 0.6, 0));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.dragFrom(slider.center, Offset(slider.width, 0));
      await tester.pump();
      expect(beacon.isActive, isTrue);

      await tester.dragFrom(thumb, Offset(slider.width, 0));
      await tester.pump();
      expect(beacon.isActive, isFalse);
      expect(gateway.stopCount, 1);
    }),
  );

  testWidgets(
    "l'état choisi est transmis",
    (tester) => withBeacon((beacon) async {
      await pumpApp(tester, BeaconScreen(controller: beacon));
      await beacon.start();
      await tester.tap(find.text('Critique'));
      await tester.pump();
      expect(gateway.sent.last.status.label, 'Critique');
    }),
  );

  testWidgets(
    "l'échec d'émission est affiché",
    (tester) => withBeacon((beacon) async {
      gateway.failure = const MeshException('Activez le Bluetooth.');
      await pumpApp(tester, BeaconScreen(controller: beacon));
      await tester.tap(find.byType(SosButton));
      await tester.pump();
      expect(find.text('Activez le Bluetooth.'), findsOneWidget);
      expect(find.text('BALISE SOS\nACTIVE'), findsNothing);
    }),
  );

  testWidgets('le radar affiche distance, zone et RSSI', (tester) async {
    GpsFix? opened;
    await pumpApp(tester, radarScreen(onOpenMap: (fix) => opened = fix));
    expect(find.text('Aucune victime captée'), findsOneWidget);

    receiveDirect(-86); // 10^(27/30) ≈ 7,9 m
    await tester.pump();
    expect(find.text('~ 8 mètres'), findsOneWidget);
    expect(find.text('TRÈS PROCHE (< 10 M)'), findsOneWidget);
    expect(find.text('-86 dBm'), findsOneWidget);

    await tester.tap(find.text('Ouvrir la carte topographique'));
    expect(opened!.latitude, closeTo(36.4582, 1e-6));
  });

  testWidgets('sur signal relayé, la distance vient du GPS', (tester) async {
    await pumpApp(tester, radarScreen());
    gateway.receive(
      victim(ttl: 6, fix: fixAt(36.4611, 4.1294)),
      at: t0,
      rssi: -45,
    );
    await tester.pump();
    expect(find.text('≈ 330 m (GPS)'), findsOneWidget);
  });

  testWidgets('les commandes du radar font au moins 56 px', (tester) async {
    await pumpApp(tester, radarScreen());
    gateway.receive(victim(userId: 1, fix: fixAt(36, 4)), at: t0);
    receiveDirect(-86);
    await tester.pump();
    final controls = [
      find.byTooltip('Copier les coordonnées'),
      find.bySubtype<FilledButton>(),
      find.ancestor(
        of: find.byIcon(Icons.skip_next_rounded),
        matching: find.byType(InkWell),
      ),
    ];
    for (final control in controls) {
      final size = tester.getSize(control);
      expect(size.width, greaterThanOrEqualTo(56));
      expect(size.height, greaterThanOrEqualTo(56));
    }
  });

  for (final (size, scale) in const [
    (Size(320, 568), 1.0),
    (Size(360, 640), 1.0),
    (Size(360, 640), 1.6),
    (Size(411, 860), 1.0),
  ]) {
    testWidgets('aucun débordement en $size, texte ×$scale', (tester) async {
      await withBeacon((beacon) async {
        await pumpApp(
          tester,
          BeaconScreen(controller: beacon),
          size: size,
          textScale: scale,
        );
        await beacon.start();
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
      await pumpApp(tester, radarScreen(), size: size, textScale: scale);
      receiveDirect(-86);
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }

  test('le radar place les distances proportionnellement aux anneaux', () {
    expect(RadarView.radiusFraction(0), 0);
    expect(RadarView.radiusFraction(10), closeTo(1 / 3, 1e-9));
    expect(RadarView.radiusFraction(15), closeTo(0.5, 1e-9));
    expect(RadarView.radiusFraction(40), closeTo(1, 1e-9));
    expect(RadarView.radiusFraction(500), 1);
  });
}
