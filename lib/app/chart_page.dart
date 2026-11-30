import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';

import '../chart/chart_data.dart';
import '../chart/chart_range.dart';
import '../chart/chart_settings.dart';
import '../chart/indicators.dart';
import '../chart/price_history.dart';
import '../currency/currency.dart';
import '../format/quote_format.dart';
import '../quotes/providers.dart';
import '../watchlist/watchlist_entry.dart';
import 'entry_detail_page.dart';
import 'providers.dart';

const _toolColors = {
  ChartTool.ma20: Color(0xFFFF9800),
  ChartTool.ma50: Color(0xFF2196F3),
  ChartTool.ma200: Color(0xFF9C27B0),
  ChartTool.ema20: Color(0xFF009688),
  ChartTool.vwap: Color(0xFFD81B60),
};
const _highVolume = Color(0xFF3F51B5);
const _volumeTools = {ChartTool.volume, ChartTool.obv, ChartTool.vwap, ChartTool.volumeProfile};
const _priceChartHeight = 300.0;
const _bottomAxis = 22.0;
const _rightAxis = 56.0;
const _golden = Color(0xFF2E7D32);
const _death = Color(0xFFC62828);

/// Kursverlauf eines Werts mit wählbarem Zeitraum und einblendbaren Werkzeugen.
class ChartPage extends ConsumerStatefulWidget {
  const ChartPage({super.key, required this.entry});
  final WatchlistEntry entry;

  @override
  ConsumerState<ChartPage> createState() => _ChartPageState();
}

class _ChartPageState extends ConsumerState<ChartPage> {
  DateTimeRange? _custom;
  HistoryRequest? _request;
  Future<PriceHistory>? _history;

  void _load(ChartSettings chart) {
    final request = _custom == null
        ? HistoryRequest.forRange(chart.range, now: DateTime.now())
        : HistoryRequest.custom(_custom!.start, _custom!.end.add(const Duration(days: 1)));
    _request = request;
    _history = ref
        .read(priceHistoryProviderProvider)
        .fetchHistory(widget.entry.symbol, from: request.fetchFrom, to: request.to, interval: request.interval);
  }

  Future<void> _changeChart(ChartSettings Function(ChartSettings) change, {bool reload = false}) async {
    final current = ref.read(settingsProvider).value?.chart ?? const ChartSettings();
    final next = change(current);
    if (reload) setState(() => _load(next));
    await ref.read(settingsProvider.notifier).change((s) => s.copyWith(chart: next));
  }

  Future<void> _pickCustom() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1970),
      lastDate: now,
      initialDateRange: _custom ?? DateTimeRange(start: now.subtract(const Duration(days: 180)), end: now),
    );
    if (picked == null) return;
    setState(() {
      _custom = picked;
      _load(ref.read(settingsProvider).value?.chart ?? const ChartSettings());
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final chart = settings.value?.chart;
    if (chart == null) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.entry.displayName ?? widget.entry.name)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_history == null) _load(chart);
    final inWatchlist = ref.watch(watchlistProvider).value?.any((e) => e.symbol == widget.entry.symbol) ?? false;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.entry.displayName ?? widget.entry.name),
            Text(widget.entry.symbol, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
        actions: [
          if (inWatchlist)
            IconButton(
              tooltip: 'Eintrag bearbeiten',
              icon: const Icon(Icons.edit),
              onPressed: () =>
                  Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: (_) => EntryDetailPage(entry: widget.entry))),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final r in ChartRange.values)
                ChoiceChip(
                  label: Text(chartRangeLabel(r)),
                  selected: _custom == null && chart.range == r,
                  onSelected: (_) {
                    _custom = null;
                    _changeChart((c) => c.copyWith(range: r), reload: true);
                  },
                ),
              ChoiceChip(
                avatar: const Icon(Icons.date_range, size: 18),
                label: Text(
                  _custom == null
                      ? 'Eigener'
                      : '${DateFormat('dd.MM.yy').format(_custom!.start)}–${DateFormat('dd.MM.yy').format(_custom!.end)}',
                ),
                selected: _custom != null,
                onSelected: (_) => _pickCustom(),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FutureBuilder<PriceHistory>(
            future: _history,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const SizedBox(height: 320, child: Center(child: CircularProgressIndicator()));
              }
              if (snap.hasError) {
                return SizedBox(
                  height: 320,
                  child: Center(child: Text('Verlauf konnte nicht geladen werden:\n${snap.error}')),
                );
              }
              final data = ChartData.build(snap.data!, _request!, chart);
              if (data.points.length < 2) {
                return const SizedBox(height: 320, child: Center(child: Text('Keine Daten für diesen Zeitraum')));
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ChartView(data: data, interval: _request!.interval, settings: chart),
                  if (!data.hasVolume && chart.tools.any(_volumeTools.contains))
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        'Für diesen Wert liefert die Quelle kein Handelsvolumen (z. B. Devisen) – '
                        'Volumen-Werkzeuge bleiben leer.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          Text('Werkzeuge', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final t in ChartTool.values)
                FilterChip(
                  label: Text(chartToolLabel(t)),
                  avatar: _toolColors[t] == null ? null : CircleAvatar(backgroundColor: _toolColors[t], radius: 6),
                  selected: chart.tools.contains(t),
                  onSelected: (_) => _changeChart((c) => c.toggle(t)),
                ),
            ],
          ),
          if (chart.tools.contains(ChartTool.crosses)) ...[
            const SizedBox(height: 12),
            SegmentedButton<CrossPair>(
              segments: [for (final p in CrossPair.values) ButtonSegment(value: p, label: Text(crossPairLabel(p)))],
              selected: {chart.crossPair},
              onSelectionChanged: (v) => _changeChart((c) => c.copyWith(crossPair: v.single)),
            ),
            const SizedBox(height: 4),
            const Text('▲ grün: Golden Cross (kurzer Schnitt kreuzt nach oben) · ▼ rot: Death Cross'),
          ],
          if (chart.tools.any(_volumeTools.contains)) ...[
            const SizedBox(height: 12),
            Text(
              [
                if (chart.tools.contains(ChartTool.volume)) 'Volumen: Balken grün/rot nach Kursrichtung, Linie = Ø20; Punkte im Kurs = mindestens doppeltes Ø-Volumen.',
                if (chart.tools.contains(ChartTool.obv)) 'OBV: Volumen steigender Perioden addiert, fallender abgezogen – läuft er gegen den Kurs, ist der Trend schwach.',
                if (chart.tools.contains(ChartTool.vwap))
                  'VWAP: volumengewichteter Durchschnittspreis seit Beginn des Zeitraums.',
                if (chart.tools.contains(ChartTool.volumeProfile))
                  'Volume Profile: Volumen je Preisstufe (Näherung aus Hoch/Tief); dunkel = Point of Control, '
                      'getönt = Value Area mit 70 % des Volumens.',
              ].join('\n'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

class _ChartView extends StatelessWidget {
  const _ChartView({required this.data, required this.interval, required this.settings});
  final ChartData data;
  final HistoryInterval interval;
  final ChartSettings settings;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final change = data.changePercent ?? 0;
    final changeColor = change > 0 ? _golden : (change < 0 ? _death : scheme.onSurfaceVariant);
    final dateFormat = switch (interval) {
      HistoryInterval.hour => DateFormat('dd.MM. HH:mm'),
      HistoryInterval.day => DateFormat('dd.MM.yy'),
      HistoryInterval.week => DateFormat('MM/yyyy'),
    };
    final axisFormat = switch (interval) {
      HistoryInterval.hour => DateFormat('dd.MM.'),
      HistoryInterval.day => DateFormat('dd.MM.'),
      HistoryInterval.week => DateFormat('yyyy'),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              '${formatPrice(data.lastClose!)} ${currencySymbol(data.currency)}',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(width: 12),
            Text(formatPercent(change), style: Theme.of(context).textTheme.titleMedium?.copyWith(color: changeColor)),
            const SizedBox(width: 6),
            Text('im Zeitraum', style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
        if (data.volume != null) ...[
          const SizedBox(height: 8),
          _VolumeStatsRow(stats: data.volume!.stats, currency: data.currency, interval: interval),
        ],
        const SizedBox(height: 12),
        SizedBox(
          key: const Key('price-chart'),
          height: _priceChartHeight,
          child: Stack(
            children: [
              if (data.profile != null)
                Positioned.fill(
                  right: _rightAxis,
                  bottom: _bottomAxis,
                  child: IgnorePointer(
                    child: CustomPaint(
                      key: const Key('volume-profile'),
                      painter: _ProfilePainter(data.profile!, _priceRange(), scheme),
                    ),
                  ),
                ),
              Positioned.fill(child: LineChart(_priceChart(scheme, dateFormat, axisFormat))),
            ],
          ),
        ),
        if (data.overlays.isNotEmpty || data.bollinger != null || (data.volume?.highVolume.isNotEmpty ?? false))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 12,
              children: [
                for (final o in data.overlays) _Legend(color: _toolColors[o.tool]!, label: chartToolLabel(o.tool)),
                if (data.bollinger != null) _Legend(color: scheme.outline, label: 'Bollinger 20/2'),
                if (data.volume?.highVolume.isNotEmpty ?? false)
                  const _Legend(color: _highVolume, label: 'Volumen ≥ 2× Ø20'),
              ],
            ),
          ),
        if (data.rsi != null) ...[
          const SizedBox(height: 16),
          Text('RSI 14', style: Theme.of(context).textTheme.labelMedium),
          SizedBox(key: const Key('rsi-chart'), height: 110, child: LineChart(_rsiChart(scheme))),
        ],
        if (data.volume != null) ...[
          const SizedBox(height: 16),
          Row(
            children: [
              Text('Volumen', style: Theme.of(context).textTheme.labelMedium),
              const SizedBox(width: 12),
              _Legend(color: scheme.onSurfaceVariant, label: 'Ø20'),
            ],
          ),
          const SizedBox(height: 4),
          SizedBox(
            key: const Key('volume-chart'),
            height: 90,
            child: CustomPaint(
              painter: _VolumePainter(
                data.volume!,
                scheme,
                (Theme.of(context).textTheme.labelSmall ?? const TextStyle()).copyWith(
                  fontSize: 10,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              size: Size.infinite,
            ),
          ),
        ],
        if (data.obv != null) ...[
          const SizedBox(height: 16),
          Text('OBV (On-Balance-Volume)', style: Theme.of(context).textTheme.labelMedium),
          SizedBox(key: const Key('obv-chart'), height: 110, child: LineChart(_obvChart(scheme))),
        ],
      ],
    );
  }

  List<FlSpot> _spots(List<double?> values) => [
    for (var i = 0; i < values.length; i++) values[i] == null ? FlSpot.nullSpot : FlSpot(i.toDouble(), values[i]!),
  ];

  FlTitlesData _titles(DateFormat axisFormat, {bool showBottom = true}) {
    final n = data.points.length;
    final step = (n / 4).ceilToDouble().clamp(1, double.infinity);
    return FlTitlesData(
      topTitles: const AxisTitles(),
      leftTitles: const AxisTitles(),
      rightTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 56,
          getTitlesWidget: (v, meta) => v == meta.max || v == meta.min
              ? const SizedBox.shrink()
              : Text(formatPrice(v), style: const TextStyle(fontSize: 10)),
        ),
      ),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: showBottom,
          reservedSize: 22,
          interval: step.toDouble(),
          getTitlesWidget: (v, meta) {
            final i = v.round();
            if (i < 0 || i >= n || v != i.toDouble()) return const SizedBox.shrink();
            return Text(axisFormat.format(data.points[i].time.toLocal()), style: const TextStyle(fontSize: 10));
          },
        ),
      ),
    );
  }

  /// Wertebereich des Kurscharts; nur mit Volume Profile fest vorgegeben, damit Profil und Chart dieselbe Skala nutzen.
  (double, double) _priceRange() {
    final values = <double>[
      for (final p in data.points) p.close,
      for (final o in data.overlays) ...o.values.whereType<double>(),
      if (data.bollinger != null) ...[
        ...data.bollinger!.upper.whereType<double>(),
        ...data.bollinger!.lower.whereType<double>(),
      ],
      if (data.profile != null) ...[data.profile!.min, data.profile!.max],
    ];
    final lo = values.reduce(math.min), hi = values.reduce(math.max);
    final pad = hi == lo ? 1.0 : (hi - lo) * 0.02;
    return (lo - pad, hi + pad);
  }

  LineChartData _priceChart(ColorScheme scheme, DateFormat dateFormat, DateFormat axisFormat) {
    final closes = [for (final p in data.points) p.close];
    final up = (data.changePercent ?? 0) >= 0;
    final mainColor = up ? _golden : _death;
    final bars = <LineChartBarData>[
      LineChartBarData(
        spots: _spots(closes),
        color: mainColor,
        barWidth: 2,
        dotData: const FlDotData(show: false),
        belowBarData: BarAreaData(show: true, color: mainColor.withValues(alpha: 0.08)),
      ),
    ];
    final betweens = <BetweenBarsData>[];
    final b = data.bollinger;
    if (b != null) {
      for (final band in [b.upper, b.lower]) {
        bars.add(
          LineChartBarData(
            spots: _spots(band),
            color: scheme.outline,
            barWidth: 1,
            dashArray: [4, 3],
            dotData: const FlDotData(show: false),
          ),
        );
      }
      betweens.add(
        BetweenBarsData(
          fromIndex: bars.length - 2,
          toIndex: bars.length - 1,
          color: scheme.outline.withValues(alpha: 0.08),
        ),
      );
    }
    for (final o in data.overlays) {
      bars.add(
        LineChartBarData(
          spots: _spots(o.values),
          color: _toolColors[o.tool],
          barWidth: 1.5,
          dotData: const FlDotData(show: false),
        ),
      );
    }
    final highVolume = data.volume?.highVolume ?? const <int>[];
    if (highVolume.isNotEmpty) {
      bars.add(
        LineChartBarData(
          spots: [for (final i in highVolume) FlSpot(i.toDouble(), closes[i])],
          color: Colors.transparent,
          barWidth: 0,
          dotData: FlDotData(
            getDotPainter: (_, _, _, _) =>
                FlDotCirclePainter(radius: 3.5, color: _highVolume, strokeWidth: 1.5, strokeColor: scheme.surface),
          ),
        ),
      );
    }
    if (data.crosses.isNotEmpty) {
      final types = {for (final c in data.crosses) c.index: c.type};
      bars.add(
        LineChartBarData(
          spots: [for (final c in data.crosses) FlSpot(c.index.toDouble(), closes[c.index])],
          color: Colors.transparent,
          barWidth: 0,
          dotData: FlDotData(
            getDotPainter: (spot, _, _, _) => FlDotCirclePainter(
              radius: 5,
              color: types[spot.x.round()] == CrossType.golden ? _golden : _death,
              strokeWidth: 2,
              strokeColor: scheme.surface,
            ),
          ),
        ),
      );
    }

    final range = data.profile == null ? null : _priceRange();
    return LineChartData(
      minY: range?.$1,
      maxY: range?.$2,
      lineBarsData: bars,
      betweenBarsData: betweens,
      gridData: FlGridData(
        drawVerticalLine: false,
        getDrawingHorizontalLine: (_) => FlLine(color: scheme.outlineVariant.withValues(alpha: 0.4), strokeWidth: 1),
      ),
      borderData: FlBorderData(show: false),
      titlesData: _titles(axisFormat),
      lineTouchData: LineTouchData(
        touchTooltipData: LineTouchTooltipData(
          getTooltipColor: (_) => scheme.inverseSurface,
          getTooltipItems: (spots) => [
            for (final s in spots)
              s.barIndex == 0
                  ? LineTooltipItem(
                      '${dateFormat.format(data.points[s.x.round()].time.toLocal())}\n${formatPrice(s.y)}'
                      '${data.volume == null ? '' : '\nVol. ${formatCompact(data.volume!.volumes[s.x.round()])}'}',
                      TextStyle(color: scheme.onInverseSurface, fontSize: 12),
                    )
                  : null,
          ],
        ),
      ),
    );
  }

  LineChartData _rsiChart(ColorScheme scheme) => LineChartData(
    minY: 0,
    maxY: 100,
    lineBarsData: [
      LineChartBarData(
        spots: _spots(data.rsi!),
        color: scheme.primary,
        barWidth: 1.5,
        dotData: const FlDotData(show: false),
      ),
    ],
    extraLinesData: ExtraLinesData(
      horizontalLines: [
        for (final y in [30.0, 70.0])
          HorizontalLine(y: y, color: (y == 70 ? _death : _golden).withValues(alpha: 0.6), dashArray: [4, 3]),
      ],
    ),
    gridData: const FlGridData(show: false),
    borderData: FlBorderData(show: false),
    titlesData: FlTitlesData(
      topTitles: const AxisTitles(),
      leftTitles: const AxisTitles(),
      bottomTitles: const AxisTitles(),
      rightTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 56,
          interval: 35,
          getTitlesWidget: (v, _) =>
              v == 30 || v == 70 ? Text(v.toInt().toString(), style: const TextStyle(fontSize: 10)) : const SizedBox(),
        ),
      ),
    ),
    lineTouchData: const LineTouchData(enabled: false),
  );

  LineChartData _obvChart(ColorScheme scheme) => LineChartData(
    lineBarsData: [
      LineChartBarData(
        spots: _spots(data.obv!),
        color: scheme.primary,
        barWidth: 1.5,
        dotData: const FlDotData(show: false),
      ),
    ],
    extraLinesData: ExtraLinesData(
      horizontalLines: [
        HorizontalLine(y: 0, color: scheme.outline.withValues(alpha: 0.6), dashArray: [4, 3]),
      ],
    ),
    gridData: const FlGridData(show: false),
    borderData: FlBorderData(show: false),
    titlesData: FlTitlesData(
      topTitles: const AxisTitles(),
      leftTitles: const AxisTitles(),
      bottomTitles: const AxisTitles(),
      rightTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: _rightAxis,
          getTitlesWidget: (v, meta) => v == meta.max || v == meta.min
              ? Text(formatCompact(v), style: const TextStyle(fontSize: 10))
              : const SizedBox.shrink(),
        ),
      ),
    ),
    lineTouchData: const LineTouchData(enabled: false),
  );
}

/// Kennzahlen-Kacheln: letztes Volumen, Abweichung vom Ø20, gehandelter Wert.
class _VolumeStatsRow extends StatelessWidget {
  const _VolumeStatsRow({required this.stats, required this.currency, required this.interval});
  final VolumeStats stats;
  final String currency;
  final HistoryInterval interval;

  @override
  Widget build(BuildContext context) {
    final period = switch (interval) {
      HistoryInterval.hour => 'letzte Stunde',
      HistoryInterval.day => 'letzter Tag',
      HistoryInterval.week => 'letzte Woche',
    };
    final rel = stats.relative;
    final symbol = currencySymbol(currency);
    return Wrap(
      key: const Key('volume-stats'),
      spacing: 8,
      runSpacing: 8,
      children: [
        _StatTile(label: 'Volumen $period', value: formatCompact(stats.last)),
        _StatTile(
          label: 'ggü. Ø20',
          value: rel == null ? '–' : formatPercent((rel - 1) * 100),
          valueColor: rel != null && rel >= 2 ? _highVolume : null,
        ),
        _StatTile(label: 'Umsatz $period', value: '${formatCompact(stats.turnover)} $symbol'),
        _StatTile(label: 'Umsatz im Zeitraum', value: '${formatCompact(stats.periodTurnover)} $symbol'),
      ].map((t) => ConstrainedBox(constraints: const BoxConstraints(minWidth: 140), child: t)).toList(),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.label, required this.value, this.valueColor});
  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          Text(value, style: theme.textTheme.titleSmall?.copyWith(color: valueColor)),
        ],
      ),
    );
  }
}

/// Volumenbalken, x-Achse deckungsgleich mit dem Kurschart (gleicher rechter Rand).
class _VolumePainter extends CustomPainter {
  _VolumePainter(this.data, this.scheme, this.labelStyle);
  final VolumeData data;
  final ColorScheme scheme;
  final TextStyle labelStyle;

  @override
  void paint(Canvas canvas, Size size) {
    final n = data.volumes.length;
    final width = size.width - _rightAxis;
    if (n == 0 || width <= 0) return;
    final maxV = data.volumes.reduce(math.max);
    if (maxV <= 0) return;
    double x(int i) => n == 1 ? width / 2 : i / (n - 1) * width;
    double y(double v) => size.height - v / maxV * size.height;
    final barW = math.max(1.0, width / n * 0.7);
    final highs = data.highVolume.toSet();
    for (var i = 0; i < n; i++) {
      final color = highs.contains(i) ? _highVolume : (data.rising[i] ? _golden : _death).withValues(alpha: 0.55);
      canvas.drawRect(
        Rect.fromLTRB(x(i) - barW / 2, y(data.volumes[i]), x(i) + barW / 2, size.height),
        Paint()..color = color,
      );
    }
    final path = Path();
    var started = false;
    for (var i = 0; i < n; i++) {
      final a = data.average[i];
      if (a == null) continue;
      started ? path.lineTo(x(i), y(a)) : path.moveTo(x(i), y(a));
      started = true;
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = scheme.onSurfaceVariant
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    final label = TextPainter(
      text: TextSpan(text: formatCompact(maxV), style: labelStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(canvas, Offset(width + 6, 0));
  }

  @override
  bool shouldRepaint(_VolumePainter old) => old.data != data || old.scheme != scheme || old.labelStyle != labelStyle;
}

/// Volume Profile als waagerechtes Histogramm am rechten Rand des Kurscharts.
class _ProfilePainter extends CustomPainter {
  _ProfilePainter(this.profile, this.range, this.scheme);
  final VolumeProfile profile;
  final (double, double) range;
  final ColorScheme scheme;

  @override
  void paint(Canvas canvas, Size size) {
    final (minY, maxY) = range;
    if (maxY <= minY) return;
    double y(double price) => (maxY - price) / (maxY - minY) * size.height;
    final maxV = profile.volumes.reduce(math.max);
    if (maxV <= 0) return;
    final maxWidth = size.width * 0.3;
    for (var b = 0; b < profile.volumes.length; b++) {
      final w = profile.volumes[b] / maxV * maxWidth;
      final inValueArea = b >= profile.valueAreaLow && b <= profile.valueAreaHigh;
      final color = b == profile.poc
          ? scheme.primary.withValues(alpha: 0.45)
          : inValueArea
          ? scheme.primary.withValues(alpha: 0.2)
          : scheme.outline.withValues(alpha: 0.15);
      canvas.drawRect(
        Rect.fromLTRB(size.width - w, y(profile.binHigh(b)) + 0.5, size.width, y(profile.binLow(b)) - 0.5),
        Paint()..color = color,
      );
    }
    final pocY = y((profile.binLow(profile.poc) + profile.binHigh(profile.poc)) / 2);
    canvas.drawLine(
      Offset(0, pocY),
      Offset(size.width, pocY),
      Paint()
        ..color = scheme.primary.withValues(alpha: 0.5)
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_ProfilePainter old) => old.profile != profile || old.range != range || old.scheme != scheme;
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 14, height: 3, color: color),
      const SizedBox(width: 4),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}
