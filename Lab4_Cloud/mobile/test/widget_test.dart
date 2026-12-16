import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:radmonitor/main.dart';
import 'package:radmonitor/api.dart';

void main() {
  testWidgets('Обзор, месяц, фильтр, сортировка и вторая страница', (t) async {
    final data = jsonDecode(File('test/archive.json').readAsStringSync());
    final shots = Platform.environment['RAD_SHOTS'];
    final config = File('.dart_tool/package_config.json').absolute;
    final packages = jsonDecode(config.readAsStringSync())['packages'] as List;
    final sdk = packages.firstWhere((p) => p['name'] == 'flutter')['rootUri'];
    final fonts = Directory.fromUri(config.uri.resolve(sdk)).parent.parent.uri
        .resolve('bin/cache/artifacts/material_fonts/')
        .toFilePath();
    if (Directory(fonts).existsSync()) {
      for (final e in {
        'Roboto': 'roboto-regular.ttf',
        'MaterialIcons': 'materialicons-regular.otf',
      }.entries) {
        final font = FontLoader(e.key)
          ..addFont(
            Future.value(
              ByteData.sublistView(File('$fonts/${e.value}').readAsBytesSync()),
            ),
          );
        await t.runAsync(() async {
          await font.load();
          await Future<void>.delayed(Duration.zero);
        });
      }
    }
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final key = GlobalKey();
    Future<void> shot(String name) async {
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      if (shots == null) return;
      await t.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$shots/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    late Uri last;
    Future<Json> get(Uri u) async {
      final p = u.queryParameters;
      switch (u.pathSegments.last) {
        case 'history':
          return data[p['period']];
        case 'measurements':
          last = u;
          return data[p['page'] == '2'
              ? 'second'
              : p['sort'] == 'dose_rate'
              ? 'sorted'
              : p.containsKey('min_dose')
              ? 'filtered'
              : 'all'];
        default:
          return data[u.pathSegments.last];
      }
    }

    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: RadMonitor(get: get),
      ),
    );
    await shot('week');
    expect(
      last.origin,
      'https://d5dhf5hrksmescqu32gp.lievo6ut.apigw.yandexcloud.net',
    );
    expect(find.text('Измерений: 1995'), findsOneWidget);
    await t.tap(find.text('Месяц'));
    await shot('month');
    expect(find.text('Измерений: 8551'), findsOneWidget);
    await t.tap(find.text('Неделя'));
    await t.pumpAndSettle();
    await t.tap(find.text('Журнал'));
    await shot('all');
    await t.enterText(find.byType(TextField).first, '0,15');
    await t.enterText(find.byType(TextField).last, '0.17');
    await t.tap(find.byTooltip('Применить'));
    await t.pumpAndSettle();
    expect(last.queryParameters['min_dose'], '0.15');
    expect(last.queryParameters['max_dose'], '0.17');
    await t.tap(find.text('Дата и время').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Мощность дозы').last);
    await shot('first');
    expect(last.queryParameters['sort'], 'dose_rate');
    await t.tap(find.byTooltip('Далее'));
    await shot('second');
    expect(last.queryParameters['page'], '2');
    expect(find.text('Страница 2 из 8'), findsOneWidget);
    expect(find.text('10.12.2026 · 04:13:47'), findsOneWidget);
    await t.tap(find.byTooltip('Сервер'));
    await shot('settings');
    expect(find.text(last.origin), findsOneWidget);
    t.view.physicalSize = const Size(360, 720);
    t.view.viewInsets = const FakeViewPadding(bottom: 360);
    addTearDown(t.view.resetViewInsets);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('Подключить').hitTestable(), findsOneWidget);
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    await t.tap(find.text('Отмена'));
    await t.pumpAndSettle();
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
  });
}
