import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'journal.dart';

const lime = Color(0xffc1f678),
    panel = Color(0xff1a2026),
    muted = Color(0xffaebac6);
void main() => runApp(const RadMonitor());

class RadMonitor extends StatelessWidget {
  final Request get;
  const RadMonitor({super.key, this.get = request});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'RadMonitor',
    locale: const Locale('ru'),
    supportedLocales: const [Locale('ru')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData.dark().copyWith(
      scaffoldBackgroundColor: const Color(0xff101418),
      colorScheme: const ColorScheme.dark(
        primary: lime,
        secondaryContainer: lime,
        onSecondaryContainer: Colors.black,
        onPrimary: Colors.black,
        surface: panel,
      ),
      navigationBarTheme: const NavigationBarThemeData(
        height: 68,
        backgroundColor: panel,
        indicatorColor: Color(0xff38532c),
      ),
    ),
    home: Home(get),
  );
}

class Home extends StatefulWidget {
  final Request get;
  const Home(this.get, {super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  String server = const String.fromEnvironment(
    'SERVER',
    defaultValue: 'https://d5dhf5hrksmescqu32gp.lievo6ut.apigw.yandexcloud.net',
  );
  int revision = 0;
  String station = 'pointcast:10022', period = 'week';
  bool demo = true;
  int tab = 0;
  Json stations = {};
  late Future<Json> current, history;
  @override
  void initState() {
    super.initState();
    load();
  }

  Uri url(String route, Map<String, String> params) =>
      Uri.parse('$server/stations/$station/$route')
          .replace(queryParameters: {'demo': '$demo', ...params});
  void load() {
    revision++;
    final base = server;
    widget
        .get(Uri.parse('$base/stations'))
        .then((value) {
          if (mounted && base == server) {
            setState(() => stations = value['stations']);
          }
        })
        .catchError((Object _) {});
    current = widget.get(url('current', {}));
    history = widget.get(url('history', {'period': period}));
  }

  Future<void> settings() async {
    String value = server;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final form = GlobalKey<FormState>();
        return AlertDialog(
          scrollable: true,
          title: const Text('Подключение'),
          content: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: value,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(labelText: 'Адрес сервера'),
                  onChanged: (s) => value = s.trim(),
                  validator: (_) {
                    final uri = Uri.tryParse(value);
                    if (uri == null ||
                        uri.host.isEmpty ||
                        uri.userInfo.isNotEmpty ||
                        uri.hasQuery ||
                        uri.hasFragment ||
                        !(uri.scheme == 'https' ||
                            uri.scheme == 'http' &&
                                [
                                  '127.0.0.1',
                                  'localhost',
                                  '10.0.2.2',
                                ].contains(uri.host))) {
                      return 'Укажите HTTPS или локальный HTTP';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                const Text(
                  'Укажите HTTPS-адрес API Gateway без пути и параметров. Для архива тоже нужен интернет.',
                  style: TextStyle(fontSize: 14),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () {
                if (form.currentState!.validate()) {
                  Navigator.pop(ctx, value.replaceFirst(RegExp(r'/+$'), ''));
                }
              },
              child: const Text('Подключить'),
            ),
          ],
        );
      },
    );
    if (result != null && mounted) {
      setState(() {
        server = result;
        stations = {};
        tab = 0;
        load();
      });
    }
  }

  Widget result(Future<Json> future, Widget Function(Json) draw) =>
      FutureBuilder<Json>(
        future: future,
        builder: (_, s) {
          if (s.connectionState != ConnectionState.done) {
            return const LinearProgressIndicator();
          }
          if (s.hasError) return Text(message(s.error!));
          return draw(s.requireData);
        },
      );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      backgroundColor: Colors.transparent,
      title: const Row(
        children: [
          Icon(Icons.sensors, color: lime, size: 30),
          SizedBox(width: 8),
          Text('RadMonitor', style: TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'Обновить',
          onPressed: () => setState(() {
            tab = 0;
            load();
          }),
          icon: const Icon(Icons.refresh),
        ),
        IconButton(
          tooltip: 'Сервер',
          onPressed: settings,
          icon: const Icon(Icons.settings_outlined),
        ),
      ],
    ),
    body: SafeArea(
      child: IndexedStack(
        index: tab,
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            children: [
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        isExpanded: true,
                        value: station,
                        items: {'pointcast:10022': 'Япония, Кюсю', ...stations}
                            .entries
                            .map(
                              (e) => DropdownMenuItem<String>(
                                value: e.key,
                                child: Text(
                                  e.value,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: demo
                            ? null
                            : (s) => setState(() {
                                station = s!;
                                load();
                              }),
                      ),
                    ),
                  ),
                  const Text('Архив'),
                  const SizedBox(width: 6),
                  Switch(
                    value: demo,
                    onChanged: (v) => setState(() {
                      demo = v;
                      if (v) station = 'pointcast:10022';
                      load();
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              result(
                current,
                (data) => Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: lime,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: DefaultTextStyle(
                    style: const TextStyle(
                      color: Color(0xff172510),
                      fontFamily: 'Roboto',
                      fontSize: 14,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Последний замер',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 17,
                                ),
                              ),
                            ),
                            Text(
                              {
                                'archive': 'Архив',
                                'fresh': 'Актуально',
                                'stale': 'Устарело',
                              }[data['status']]!,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: dose(data['dose_rate'], 3),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 48,
                                ),
                              ),
                              const TextSpan(
                                text: '  мкЗв/ч',
                                style: TextStyle(fontSize: 18),
                              ),
                            ],
                          ),
                        ),
                        const Divider(color: Colors.black26),
                        Wrap(
                          spacing: 18,
                          children: [
                            Text("${(data['cpm'] as num).round()} CPM"),
                            Text(
                              "${date(data['captured_at'])} · ${data['captured_at'].substring(11, 16)} UTC",
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Динамика фона',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
              ),
              const SizedBox(height: 10),
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'day', label: Text('Сутки')),
                  ButtonSegment(value: 'week', label: Text('Неделя')),
                  ButtonSegment(value: 'month', label: Text('Месяц')),
                ],
                selected: {period},
                onSelectionChanged: (v) => setState(() {
                  period = v.first;
                  history = widget.get(url('history', {'period': period}));
                }),
              ),
              const SizedBox(height: 12),
              result(history, (d) => Trend(d)),
              const SizedBox(height: 12),
              Text(
                'Safecast   ·   $station   ·   UTC',
                style: const TextStyle(color: muted),
              ),
            ],
          ),
          Journal(
            key: ValueKey('$revision/$server/$station/$demo/$period'),
            get: widget.get,
            url: url('measurements', {}),
            period: period,
            demo: demo,
            place: stations[station] ?? station,
          ),
        ],
      ),
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: tab,
      onDestinationSelected: (i) => setState(() => tab = i),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.insights), label: 'Обзор'),
        NavigationDestination(icon: Icon(Icons.list_alt), label: 'Журнал'),
      ],
    ),
  );
}

class Trend extends StatelessWidget {
  final Json data;
  const Trend(this.data, {super.key});
  @override
  Widget build(BuildContext context) {
    final series = data['series'] as List;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "${date(data['start'])} — ${date(data['as_of'])}",
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          Text(
            "Среднее по ${data['interval'] == 'hour' ? 'часам' : 'дням'} · мкЗв/ч",
            style: const TextStyle(color: muted),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 106,
            width: double.infinity,
            child: CustomPaint(painter: CurvePlot(series)),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 46),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final i in {0, series.length ~/ 2, series.length - 1})
                  Text(
                    data['interval'] == 'hour'
                        ? series[i]['start'].substring(11, 16)
                        : date(series[i]['start']).substring(0, 5),
                    style: const TextStyle(color: muted, fontSize: 12),
                  ),
              ],
            ),
          ),
          const Divider(height: 24),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              for (final e in {
                'minimum': 'Минимум',
                'average': 'Среднее',
                'maximum': 'Максимум',
              }.entries)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e.value,
                      style: const TextStyle(fontSize: 12, color: muted),
                    ),
                    Text(
                      dose(data[e.key]),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: e.key == 'average' ? lime : Colors.white,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            "Измерений: ${data['count']}",
            style: const TextStyle(color: muted),
          ),
        ],
      ),
    );
  }
}

class CurvePlot extends CustomPainter {
  final List series;
  CurvePlot(this.series);
  @override
  void paint(Canvas canvas, Size size) {
    final values = series.map<num?>((e) => e['average']).toList();
    final sorted = values.whereType<num>().toList()..sort();
    if (sorted.isEmpty) return;
    final span = sorted.last - sorted.first;
    final brush = Paint()..color = Colors.white12;
    for (int i = 0; i < 3; i++) {
      final y = 8 + (size.height - 16) * i / 2;
      canvas.drawLine(Offset(58, y), Offset(size.width, y), brush);
      if (span == 0 && i != 1) continue;
      final label = TextPainter(
        text: TextSpan(
          text: dose(sorted.last - span * i / 2),
          style: const TextStyle(
            color: muted,
            fontSize: 11,
            fontFamily: 'Roboto',
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(canvas, Offset(0, y - label.height / 2));
      label.dispose();
    }
    brush
      ..color = lime
      ..strokeWidth = 2;
    Offset? last;
    for (int i = 0; i < values.length; i++) {
      final v = values[i];
      if (v == null) {
        last = null;
        continue;
      }
      final point = Offset(
        values.length == 1
            ? (size.width + 58) / 2
            : 58 + (size.width - 62) * i / (values.length - 1),
        span == 0
            ? size.height / 2
            : 8 + (size.height - 16) * (sorted.last - v) / span,
      );
      if (last != null) canvas.drawLine(last, point, brush);
      canvas.drawCircle(point, 3, brush);
      last = point;
    }
  }

  @override
  bool shouldRepaint(CurvePlot old) => old.series != series;
}
