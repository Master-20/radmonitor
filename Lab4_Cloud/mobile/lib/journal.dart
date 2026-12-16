import 'package:material_ui/material_ui.dart';

import 'api.dart';

class Journal extends StatefulWidget {
  final Request get;
  final Uri url;
  final String period, place;
  final bool demo;
  const Journal({
    super.key,
    required this.get,
    required this.url,
    required this.period,
    required this.demo,
    required this.place,
  });
  @override
  State<Journal> createState() => _JournalState();
}

class _JournalState extends State<Journal> {
  late DateTime start, end;
  late Future<Json> page;
  final low = TextEditingController(), high = TextEditingController();
  String sort = 'time', order = 'desc';
  Map<String, String> limits = {};
  @override
  void initState() {
    super.initState();
    reset();
  }

  @override
  void dispose() {
    low.dispose();
    high.dispose();
    super.dispose();
  }

  DateTime get today =>
      widget.demo ? DateTime.utc(2026, 12, 15) : DateTime.now().toUtc();
  void reset() {
    end = today;
    start = end.subtract(
      Duration(days: {'day': 0, 'week': 6, 'month': 29}[widget.period]!),
    );
    low.clear();
    high.clear();
    limits = {};
    sort = 'time';
    order = 'desc';
    load();
  }

  void load([int number = 1]) {
    final uri = widget.url.replace(
      queryParameters: {
        ...widget.url.queryParameters,
        'start': day(start),
        'end': day(end),
        ...limits,
        'sort': sort,
        'order': order,
        'page': '$number',
        'page_size': '5',
      },
    );
    page = widget.get(uri);
  }

  void apply() {
    final fields = {'min_dose': low.text, 'max_dose': high.text};
    final params = <String, String>{};
    for (final entry in fields.entries) {
      final value = entry.value.trim().replaceAll(',', '.');
      if (value.isEmpty) continue;
      final n = double.tryParse(value);
      if (n == null || !n.isFinite || n < 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Введите неотрицательное число')),
        );
        return;
      }
      params[entry.key] = value;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      limits = params;
      load();
    });
  }

  Future<void> dates() async {
    final range = await showDateRangePicker(
      context: context,
      locale: const Locale('ru'),
      firstDate: widget.demo ? DateTime(2026, 11, 16) : DateTime(2011),
      lastDate: today,
      initialDateRange: DateTimeRange(start: start, end: end),
      helpText: 'Период до 31 дня',
    );
    if (range != null && mounted) {
      setState(() {
        start = range.start;
        end = range.end;
        load();
      });
    }
  }

  Widget input(TextEditingController c, String label) => Expanded(
    child: TextField(
      controller: c,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onSubmitted: (_) => apply(),
    ),
  );
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    children: [
      Text(
        "${widget.place} · ${widget.demo ? 'Архив' : 'Safecast'}",
        style: const TextStyle(color: Colors.white70),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: dates,
          icon: const Icon(Icons.calendar_today_outlined, size: 17),
          label: Text('${date(day(start))} — ${date(day(end))}'),
        ),
      ),
      const SizedBox(height: 6),
      Row(
        children: [
          input(low, 'От, мкЗв/ч'),
          const SizedBox(width: 8),
          input(high, 'До, мкЗв/ч'),
          IconButton.filled(
            tooltip: 'Применить',
            onPressed: apply,
            icon: const Icon(Icons.check),
          ),
          IconButton(
            tooltip: 'Сбросить',
            onPressed: () => setState(reset),
            icon: const Icon(Icons.restart_alt),
          ),
        ],
      ),
      Row(
        children: [
          Expanded(
            child: DropdownButton<String>(
              value: sort,
              isExpanded: true,
              items: const [
                DropdownMenuItem(value: 'time', child: Text('Дата и время')),
                DropdownMenuItem(
                  value: 'dose_rate',
                  child: Text('Мощность дозы'),
                ),
                DropdownMenuItem(
                  value: 'cpm',
                  child: Text('Импульсы в минуту'),
                ),
              ],
              onChanged: (s) => setState(() {
                sort = s!;
                load();
              }),
            ),
          ),
          IconButton(
            tooltip: 'Сменить порядок',
            onPressed: () => setState(() {
              order = order == 'desc' ? 'asc' : 'desc';
              load();
            }),
            icon: Icon(
              order == 'desc' ? Icons.arrow_downward : Icons.arrow_upward,
            ),
          ),
        ],
      ),
      FutureBuilder<Json>(
        future: page,
        builder: (_, s) {
          if (s.connectionState != ConnectionState.done) {
            return const LinearProgressIndicator();
          }
          if (s.hasError) {
            return Column(
              children: [
                Text(message(s.error!)),
                TextButton(
                  onPressed: () => setState(() => load()),
                  child: const Text('Повторить'),
                ),
              ],
            );
          }
          final data = s.requireData;
          final int n = data['page'], count = data['pages'];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                "Найдено ${data['total']} из ${data['before_filter']}",
                style: TextStyle(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (count == 0) const Text('Нет измерений. Измените фильтры.'),
              for (final row in data['items'])
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: Colors.white12)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "${date(row['time'])} · ${row['time'].substring(11, 19)}",
                              style: const TextStyle(fontSize: 13),
                            ),
                            Text(
                              "UTC   ·   ${(row['cpm'] as num).round()} CPM",
                              style: const TextStyle(
                                color: Colors.white60,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '${dose(row['dose_rate'])} мкЗв/ч',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              if (count > 0)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      tooltip: 'Назад',
                      onPressed: n > 1
                          ? () => setState(() => load(n - 1))
                          : null,
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Text('Страница $n из $count'),
                    IconButton(
                      tooltip: 'Далее',
                      onPressed: n < count
                          ? () => setState(() => load(n + 1))
                          : null,
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
            ],
          );
        },
      ),
    ],
  );
}
