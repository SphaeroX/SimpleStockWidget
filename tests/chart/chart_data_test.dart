import 'package:flutter_test/flutter_test.dart';
import 'package:simple_stock_widget/chart/chart_data.dart';
import 'package:simple_stock_widget/chart/chart_range.dart';
import 'package:simple_stock_widget/chart/chart_settings.dart';
import 'package:simple_stock_widget/chart/indicators.dart';
import 'package:simple_stock_widget/chart/price_history.dart';

void main() {
  final start = DateTime.utc(2026, 1, 1);
  // 100 Tage: 1..50 steigend, dann fallend → MA20 kreuzt MA50 nach unten (Death Cross).
  final closes = [for (var i = 0; i < 100; i++) i < 50 ? 100.0 + i : 150.0 - (i - 50) * 2];
  final history = PriceHistory(
    symbol: 'X',
    currency: 'USD',
    points: [for (var i = 0; i < closes.length; i++) PricePoint(start.add(Duration(days: i)), closes[i])],
  );
  final request = HistoryRequest(
    fetchFrom: start,
    visibleFrom: start.add(const Duration(days: 60)),
    to: start.add(const Duration(days: 100)),
    interval: HistoryInterval.day,
  );

  test('nur sichtbarer Bereich, Indikatoren aus der ganzen Historie', () {
    final d = ChartData.build(history, request, const ChartSettings(tools: {ChartTool.ma20, ChartTool.ma50}));
    expect(d.points.length, 40);
    expect(d.points.first.time, start.add(const Duration(days: 60)));
    final ma50 = d.overlays.firstWhere((o) => o.tool == ChartTool.ma50);
    expect(ma50.values.length, 40);
    expect(ma50.values.every((v) => v != null), isTrue); // dank Vorlauf schon am linken Rand gültig
    expect(d.rsi, isNull);
  });

  test('Veränderung über den sichtbaren Zeitraum', () {
    final d = ChartData.build(history, request, const ChartSettings(tools: {}));
    expect(d.firstClose, closes[60]);
    expect(d.lastClose, closes[99]);
    expect(d.changePercent, closeTo((closes[99] / closes[60] - 1) * 100, 1e-9));
  });

  test('Kreuzungen im sichtbaren Bereich mit Index relativ zur Anzeige', () {
    final all = ChartData.build(
      history,
      HistoryRequest(fetchFrom: start, visibleFrom: start, to: request.to, interval: HistoryInterval.day),
      const ChartSettings(tools: {ChartTool.crosses}),
    );
    expect(all.crosses.map((c) => c.type), contains(CrossType.death));
    final visible = ChartData.build(history, request, const ChartSettings(tools: {ChartTool.crosses}));
    for (final c in visible.crosses) {
      expect(c.index, inInclusiveRange(0, visible.points.length - 1));
    }
  });

  test('Bollinger und RSI', () {
    final d = ChartData.build(history, request, const ChartSettings(tools: {ChartTool.bollinger, ChartTool.rsi}));
    expect(d.bollinger, isNotNull);
    expect(d.bollinger!.upper.length, 40);
    expect(d.rsi!.length, 40);
    expect(d.rsi!.last, lessThan(30)); // stark fallend
  });

  test('leere Historie', () {
    final d = ChartData.build(
      const PriceHistory(symbol: 'X', currency: 'USD', points: []),
      request,
      const ChartSettings(),
    );
    expect(d.points, isEmpty);
    expect(d.changePercent, isNull);
  });

  group('Handelsvolumen', () {
    // Gleiche Kurse, Volumen 1000; Ausreißer an Tag 30 (unsichtbar) und Tag 80 (sichtbar, Index 20).
    final withVolume = PriceHistory(
      symbol: 'X',
      currency: 'USD',
      points: [
        for (var i = 0; i < closes.length; i++)
          PricePoint(
            start.add(Duration(days: i)),
            closes[i],
            high: closes[i] + 1,
            low: closes[i] - 1,
            volume: i == 30 || i == 80 ? 5000 : 1000,
          ),
      ],
    );
    const volumeTools = ChartSettings(
      tools: {ChartTool.volume, ChartTool.obv, ChartTool.vwap, ChartTool.volumeProfile},
    );

    test('ohne Volumen in den Daten bleiben alle Volumen-Werkzeuge leer', () {
      final d = ChartData.build(history, request, volumeTools);
      expect(d.hasVolume, isFalse);
      expect(d.volume, isNull);
      expect(d.obv, isNull);
      expect(d.profile, isNull);
      expect(d.overlays.where((o) => o.tool == ChartTool.vwap), isEmpty);
    });

    test('Volumen-Panel: Balken, Ø20, Richtung, Ausreißer im sichtbaren Bereich', () {
      final d = ChartData.build(withVolume, request, volumeTools);
      expect(d.hasVolume, isTrue);
      final v = d.volume!;
      expect(v.volumes.length, 40);
      expect(v.volumes[20], 5000);
      expect(v.average.every((a) => a != null), isTrue); // Vorlauf
      expect(v.average.first, 1000); // Tag 41–60: Tag 30 liegt außerhalb des Fensters
      expect(v.highVolume, [20]);
      expect(v.rising.first, isFalse); // Tag 60 fällt gegenüber Tag 59
      expect(v.rising.length, 40);
    });

    test('Kennzahlen: letztes Volumen, relativ zum Ø20, Umsatz', () {
      final d = ChartData.build(withVolume, request, volumeTools);
      final s = d.volume!.stats;
      expect(s.last, 1000);
      expect(s.average, 1200); // Tage 80–99: (5000 + 19 · 1000) / 20
      expect(s.relative, closeTo(1000 / 1200, 1e-12));
      expect(s.turnover, closes[99] * 1000);
      var sum = 0.0;
      for (var i = 60; i < 100; i++) {
        sum += closes[i] * (i == 80 ? 5000 : 1000);
      }
      expect(s.periodTurnover, closeTo(sum, 1e-6));
    });

    test('OBV ab sichtbarem Start bei 0', () {
      final d = ChartData.build(withVolume, request, volumeTools);
      expect(d.obv!.length, 40);
      expect(d.obv!.first, 0);
      expect(d.obv![1], -1000); // fallend
    });

    test('VWAP verankert am sichtbaren Start', () {
      final d = ChartData.build(withVolume, request, volumeTools);
      final vw = d.overlays.firstWhere((o) => o.tool == ChartTool.vwap).values;
      expect(vw.length, 40);
      expect(vw.first, closeTo(closes[60], 1e-9)); // (H + T + C) / 3 = C bei H = C + 1, T = C - 1
    });

    test('Volume Profile über den sichtbaren Bereich', () {
      final d = ChartData.build(withVolume, request, volumeTools);
      final p = d.profile!;
      expect(p.min, closes.sublist(60).reduce((a, b) => a < b ? a : b) - 1);
      expect(p.max, closes[60] + 1);
      expect(p.volumes.reduce((a, b) => a + b), closeTo(39 * 1000 + 5000, 1e-6));
    });
  });
}
