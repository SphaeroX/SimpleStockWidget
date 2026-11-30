import 'chart_range.dart';
import 'chart_settings.dart';
import 'indicators.dart';
import 'indicators.dart' as ind;
import 'price_history.dart';

class Overlay {
  const Overlay(this.tool, this.values);
  final ChartTool tool;
  final List<double?> values;
}

/// Kennzahlen zum Handelsvolumen am Ende des sichtbaren Bereichs.
class VolumeStats {
  const VolumeStats({
    required this.last,
    required this.average,
    required this.relative,
    required this.turnover,
    required this.periodTurnover,
  });

  /// Volumen der letzten Periode (Stunde/Tag/Woche).
  final double last;

  /// Ø20 der letzten Periode; `null` ohne genug Historie.
  final double? average;

  /// [last] / [average] (RVOL).
  final double? relative;

  /// Gehandelter Wert der letzten Periode (Schlusskurs × Volumen) in Kurswährung.
  final double turnover;

  /// Summe aus Schlusskurs × Volumen über den sichtbaren Bereich.
  final double periodTurnover;
}

/// Volumen-Panel: Balken, Ø20, Richtung je Periode und Ausreißer (RVOL ≥ 2).
class VolumeData {
  const VolumeData({
    required this.volumes,
    required this.average,
    required this.rising,
    required this.highVolume,
    required this.stats,
  });

  final List<double> volumes;
  final List<double?> average;

  /// Schluss ≥ vorheriger Schluss (Balkenfarbe).
  final List<bool> rising;

  /// Indizes (relativ zur Anzeige) mit auffällig hohem Volumen.
  final List<int> highVolume;
  final VolumeStats stats;
}

/// Alles, was die Chart-Ansicht zeichnet – berechnet aus der ganzen Historie, zugeschnitten auf den sichtbaren Bereich.
class ChartData {
  const ChartData({
    required this.points,
    required this.currency,
    this.overlays = const [],
    this.bollinger,
    this.crosses = const [],
    this.rsi,
    this.hasVolume = false,
    this.volume,
    this.obv,
    this.profile,
  });

  final List<PricePoint> points;
  final String currency;
  final List<Overlay> overlays;
  final BollingerBands? bollinger;
  final List<Cross> crosses;
  final List<double?>? rsi;

  /// Die Quelle liefert im sichtbaren Bereich Volumen (bei Devisen nicht).
  final bool hasVolume;
  final VolumeData? volume;

  /// OBV, am sichtbaren Start auf 0 gesetzt.
  final List<double>? obv;
  final VolumeProfile? profile;

  double? get firstClose => points.isEmpty ? null : points.first.close;
  double? get lastClose => points.isEmpty ? null : points.last.close;
  double? get changePercent => (firstClose == null || firstClose == 0) ? null : (lastClose! / firstClose! - 1) * 100;

  factory ChartData.build(PriceHistory history, HistoryRequest request, ChartSettings settings) {
    final all = history.points;
    final from = request.visibleFrom;
    var offset = from == null ? 0 : all.indexWhere((p) => !p.time.isBefore(from));
    if (offset < 0) offset = all.length;
    final closes = [for (final p in all) p.close];
    List<T> cut<T>(List<T> v) => v.sublist(offset);
    final tools = settings.tools;

    final volumes = [for (final p in all) p.volume ?? 0];
    final visible = cut(all);
    final hasVolume = volumes.skip(offset).any((v) => v > 0);
    final highs = [for (final p in visible) p.high ?? p.close];
    final lows = [for (final p in visible) p.low ?? p.close];

    final overlays = <Overlay>[
      if (tools.contains(ChartTool.ma20)) Overlay(ChartTool.ma20, cut(sma(closes, 20))),
      if (tools.contains(ChartTool.ma50)) Overlay(ChartTool.ma50, cut(sma(closes, 50))),
      if (tools.contains(ChartTool.ma200)) Overlay(ChartTool.ma200, cut(sma(closes, 200))),
      if (tools.contains(ChartTool.ema20)) Overlay(ChartTool.ema20, cut(ema(closes, 20))),
      if (hasVolume && tools.contains(ChartTool.vwap))
        Overlay(
          ChartTool.vwap,
          ind.vwap([
            for (var i = 0; i < visible.length; i++) typicalPrice(highs[i], lows[i], visible[i].close),
          ], cut(volumes)),
        ),
    ];

    VolumeData? volumeData;
    if (hasVolume && tools.contains(ChartTool.volume)) {
      final average = cut(sma(volumes, 20));
      final relative = cut(relativeVolume(volumes));
      final v = cut(volumes);
      var periodTurnover = 0.0;
      for (var i = 0; i < visible.length; i++) {
        periodTurnover += visible[i].close * v[i];
      }
      volumeData = VolumeData(
        volumes: v,
        average: average,
        rising: [for (var i = offset; i < all.length; i++) i == 0 || closes[i] >= closes[i - 1]],
        highVolume: highVolumeIndices(relative),
        stats: VolumeStats(
          last: v.last,
          average: average.last,
          relative: relative.last,
          turnover: visible.last.close * v.last,
          periodTurnover: periodTurnover,
        ),
      );
    }

    List<double>? obvValues;
    if (hasVolume && tools.contains(ChartTool.obv)) {
      final o = cut(ind.obv(closes, volumes));
      obvValues = [for (final x in o) x - o.first];
    }

    BollingerBands? bands;
    if (tools.contains(ChartTool.bollinger)) {
      final b = ind.bollinger(closes);
      bands = BollingerBands(cut(b.middle), cut(b.upper), cut(b.lower));
    }

    var crossList = const <Cross>[];
    if (tools.contains(ChartTool.crosses)) {
      final (fast, slow) = switch (settings.crossPair) {
        CrossPair.ma20ma50 => (20, 50),
        CrossPair.ma50ma200 => (50, 200),
      };
      crossList = [
        for (final c in ind.crosses(sma(closes, fast), sma(closes, slow)))
          if (c.index >= offset) Cross(c.index - offset, c.type),
      ];
    }

    return ChartData(
      points: visible,
      currency: history.currency,
      overlays: overlays,
      bollinger: bands,
      crosses: crossList,
      rsi: tools.contains(ChartTool.rsi) ? cut(ind.rsi(closes)) : null,
      hasVolume: hasVolume,
      volume: volumeData,
      obv: obvValues,
      profile: hasVolume && tools.contains(ChartTool.volumeProfile) ? volumeProfile(lows, highs, cut(volumes)) : null,
    );
  }
}
