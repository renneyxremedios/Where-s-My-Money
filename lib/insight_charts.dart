part of 'insights.dart';

class _FlowChart extends StatefulWidget {
  const _FlowChart({super.key, required this.flow, required this.period});
  final CashFlow flow;
  final FlowPeriod period;
  @override
  State<_FlowChart> createState() => _FlowChartState();
}

class _FlowChartState extends State<_FlowChart> {
  int? selected;
  int direction = 0;
  void selectInterval(int oldIndex, int nextIndex) => setState(() {
    direction = (nextIndex - oldIndex).sign;
    selected = nextIndex;
  });
  bool balance = false;
  @override
  Widget build(BuildContext context) {
    final p = widget.period;
    final flow = widget.flow;
    final colors = Theme.of(context).colorScheme;
    final buckets = <FlowPeriod>[];
    final monthly = p.days > 62;
    final step = math.max(
      1,
      ((p.end.year * 12 + p.end.month - p.start.year * 12 - p.start.month + 1) /
              12)
          .ceil(),
    );
    for (var d = p.start; !d.isAfter(p.end);) {
      var next = monthly
          ? DateTime(d.year, d.month + step)
          : shiftDays(d, p.days <= 14 ? 1 : 7);
      if (!d.isAfter(flow.today) && next.isAfter(flow.today)) {
        next = shiftDays(flow.today, 1);
      }
      buckets.add(
        FlowPeriod(
          d,
          next.isAfter(p.end) ? p.end : shiftDays(next, -1),
          p.events.where((e) => !e.forecast || e.date.isAfter(flow.today)),
        ),
      );
      d = next;
    }
    final values = [
      if (balance)
        for (final b in buckets)
          flow.closing(b.end, forecast: b.end.isAfter(flow.today)),
    ];
    final index =
        selected ??
        math.max(
          0,
          buckets.lastIndexWhere((b) => !b.start.isAfter(flow.today)),
        );
    final chosen = buckets[index];
    final money = flow.ledger.currency.format;
    final label = monthly ? DateFormat.yMMM() : DateFormat.MMMd();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading('Spending trend'),
        const SizedBox(height: 12),
        if (flow.available != null)
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: AnimatedAlign(
                      duration: _motion(context),
                      curve: Curves.easeOutCubic,
                      alignment: balance
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: .5,
                        heightFactor: 1,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: colors.surface,
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(color: colors.outlineVariant),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (final showBalance in [false, true])
                        Expanded(
                          child: Semantics(
                            selected: balance == showBalance,
                            child: TextButton(
                              style: TextButton.styleFrom(
                                foregroundColor: balance == showBalance
                                    ? colors.primary
                                    : colors.onSurfaceVariant,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 10,
                                ),
                              ),
                              onPressed: () => setState(() {
                                direction = showBalance ? 1 : -1;
                                balance = showBalance;
                              }),
                              child: Text(
                                showBalance ? 'Balance' : 'Cash flow',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 16),
        _reveal(
          context,
          balance,
          direction,
          LayoutBuilder(
            builder: (context, bounds) {
              void select(double x) => setState(
                () => selected = (x / bounds.maxWidth * buckets.length)
                    .floor()
                    .clamp(0, buckets.length - 1),
              );
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => select(d.localPosition.dx),
                onHorizontalDragUpdate: (d) => select(d.localPosition.dx),
                child: CustomPaint(
                  size: Size(bounds.maxWidth, 132),
                  painter: _Plot(
                    buckets,
                    balance ? values : null,
                    index,
                    flow.today,
                    colors,
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(child: Text(label.format(p.start))),
            Flexible(
              child: Text(label.format(p.end), textAlign: TextAlign.end),
            ),
          ],
        ),
        if (p.end.isAfter(flow.today))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              balance ? 'Dashed line · forecast' : 'Lighter bars · scheduled',
              style: lettering(12, color: colors.onSurfaceVariant),
            ),
          ),
        const Divider(height: 28),
        Row(
          children: [
            IconButton(
              tooltip: 'Earlier interval',
              onPressed: index == 0
                  ? null
                  : () => selectInterval(index, index - 1),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: _reveal(
                context,
                index,
                direction,
                Text(
                  chosen.days == 1
                      ? _date.format(chosen.start)
                      : _range(chosen),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Later interval',
              onPressed: index == buckets.length - 1
                  ? null
                  : () => selectInterval(index, index + 1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        _reveal(
          context,
          (balance, index),
          direction,
          Column(
            children: [
              if (balance)
                _row(
                  'Closing balance',
                  values[index] == null ? '—' : money(values[index]!),
                )
              else ...[
                _row('Money in', money(chosen.incoming), color: _green),
                _row('Money out', money(chosen.outgoing), color: _red),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Plot extends CustomPainter {
  _Plot(this.series, this.values, this.index, this.today, this.colors);
  final List<FlowPeriod> series;
  final List<int?>? values;
  final int index;
  final DateTime today;
  final ColorScheme colors;
  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width / series.length;
    final pen = Paint()..color = colors.primary.withValues(alpha: .09);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(index * width, 0, width, size.height),
        const Radius.circular(6),
      ),
      pen,
    );
    final data =
        values?.whereType<int>().toList() ??
        [
          for (final p in series) ...[p.incoming, p.outgoing],
        ];
    if (data.isEmpty) return;
    final low = math.min(0, data.reduce(math.min));
    final high = math.max(1, data.reduce(math.max));
    double y(int n) =>
        size.height - 6 - (size.height - 12) * (n - low) / (high - low);
    pen
      ..color = colors.outlineVariant
      ..strokeWidth = 1;
    for (final height in [6.0, y(0), size.height - 6]) {
      canvas.drawLine(Offset(0, height), Offset(size.width, height), pen);
    }
    Offset? last;
    for (final (i, p) in series.indexed) {
      final x = (i + .5) * width;
      final future = p.end.isAfter(today);
      if (values == null) {
        final bar = math.min(18.0, width * .34);
        for (final (n, dx, c) in [
          (p.incoming, -bar - 1, _green),
          (p.outgoing, 1.0, _red),
        ]) {
          if (n == 0) continue;
          pen.color = future ? c.withValues(alpha: .55) : c;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTRB(x + dx, y(n), x + dx + bar, y(0)),
              const Radius.circular(3),
            ),
            pen,
          );
        }
      } else if (values![i] case final n?) {
        final dot = Offset(x, y(n));
        pen
          ..color = colors.primary
          ..strokeWidth = 2.5;
        if (last != null) {
          if (future) {
            final length = (dot - last).distance;
            for (double k = 0; k < length; k += 8) {
              canvas.drawLine(
                Offset.lerp(last, dot, k / length)!,
                Offset.lerp(last, dot, math.min(1, (k + 4) / length))!,
                pen,
              );
            }
          } else {
            canvas.drawLine(last, dot, pen);
          }
        }
        canvas.drawCircle(dot, i == index ? 5 : 3, pen);
        last = dot;
      }
    }
  }

  @override
  bool shouldRepaint(_Plot old) => true;
}

typedef _Money = String Function(int);

class _Breakdown extends StatelessWidget {
  const _Breakdown({required this.events, required this.money});
  final List<CashEvent> events;
  final _Money money;
  @override
  Widget build(BuildContext context) {
    if (events.isEmpty) return const Text('No entries for these dates.');
    final groups = <String, int>{};
    final categories = <String, Category>{};
    for (final e in events) {
      final key = e.spent ? e.category!.label : e.name;
      groups[key] = (groups[key] ?? 0) + e.value.abs();
      if (e.spent) categories[key] = e.category!;
    }
    final sorted = groups.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final total = flowSum(events).abs();
    final colors = [
      for (final (i, e) in sorted.indexed)
        categories[e.key]?.accent ??
            HSVColor.fromAHSV(1, (215 + i * 137) % 360.0, .68, .85).toColor(),
    ];
    return Column(
      children: [
        if (total > 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: CustomPaint(
              size: const Size.square(126),
              painter: _Ring(sorted, colors, total),
            ),
          ),
        for (final (i, e) in sorted.indexed)
          Row(
            children: [
              if (categories[e.key] case final c?)
                CategoryIcon(c)
              else
                Icon(Icons.circle, size: 12, color: colors[i]),
              const SizedBox(width: 8),
              Expanded(
                child: _row(
                  '${e.key} · ${_rate(e.value, total)}',
                  money(e.value),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _Ring extends CustomPainter {
  _Ring(this.groups, this.colors, this.total);
  final List<MapEntry<String, int>> groups;
  final List<Color> colors;
  final int total;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..strokeWidth = 18
      ..style = PaintingStyle.stroke;
    var angle = -math.pi / 2;
    for (final (i, e) in groups.indexed) {
      final sweep = 2 * math.pi * e.value / total;
      canvas.drawArc(
        (Offset.zero & size).deflate(10),
        angle,
        sweep,
        false,
        paint..color = colors[i],
      );
      angle += sweep;
    }
  }

  @override
  bool shouldRepaint(_Ring old) => true;
}

class _Heatmap extends StatefulWidget {
  const _Heatmap({super.key, required this.period, required this.money});
  final FlowPeriod period;
  final _Money money;
  @override
  State<_Heatmap> createState() => _HeatmapState();
}

class _HeatmapState extends State<_Heatmap> {
  late DateTime month = DateTime(
    widget.period.end.year,
    widget.period.end.month,
  );
  DateTime? selected;
  @override
  Widget build(BuildContext context) {
    final p = widget.period;
    final totals = <DateTime, int>{};
    for (final e in p.events.where((e) => e.spent)) {
      totals[e.date] = (totals[e.date] ?? 0) - e.value;
    }
    if (totals.isEmpty) return const SizedBox.shrink();
    final peak = totals.entries.reduce((a, b) => a.value > b.value ? a : b);
    final colors = Theme.of(context).colorScheme;
    final next = shiftMonths(month, 1);
    final first = shiftDays(month, 1 - month.weekday);
    void move(int n) => setState(() {
      month = shiftMonths(month, n);
      selected = null;
    });
    return Column(
      children: [
        _row(
          'Highest day · ${_date.format(peak.key)}',
          widget.money(peak.value),
        ),
        Row(
          children: [
            IconButton(
              onPressed: month.isAfter(p.start) ? () => move(-1) : null,
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(
                DateFormat.yMMMM().format(month),
                textAlign: TextAlign.center,
              ),
            ),
            IconButton(
              onPressed: next.isAfter(p.end) ? null : () => move(1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        Row(
          children: [
            for (final d in 'MTWTFSS'.split(''))
              Expanded(child: Center(child: Text(d))),
          ],
        ),
        for (var row = 0; row < calendarDays(first, next); row += 7)
          Row(
            children: [
              for (var j = 0; j < 7; j++)
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final day = shiftDays(first, row + j);
                      if (day.month != month.month ||
                          day.isBefore(p.start) ||
                          day.isAfter(p.end)) {
                        return const SizedBox.shrink();
                      }
                      final amount = totals[day] ?? 0;
                      return Semantics(
                        label: '${_date.format(day)} ${widget.money(amount)}',
                        button: true,
                        child: GestureDetector(
                          onTap: () => setState(() => selected = day),
                          child: Container(
                            margin: const EdgeInsets.all(1),
                            alignment: Alignment.center,
                            height: 36,
                            decoration: BoxDecoration(
                              color: colors.primary.withValues(
                                alpha: .05 + .64 * amount / peak.value,
                              ),
                              borderRadius: BorderRadius.circular(6),
                              border: selected == day
                                  ? Border.all(color: colors.primary, width: 2)
                                  : null,
                            ),
                            child: Text(
                              '${day.day}',
                              style: lettering(
                                12,
                                color: amount / peak.value > .7
                                    ? colors.onPrimary
                                    : colors.onSurface,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        if (selected case final day?)
          _row(_date.format(day), widget.money(totals[day] ?? 0)),
      ],
    );
  }
}
