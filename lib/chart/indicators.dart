import 'dart:math' as math;

/// Einfacher gleitender Durchschnitt; `null`, solange weniger als [period] Werte vorliegen.
List<double?> sma(List<double> values, int period) {
  final out = List<double?>.filled(values.length, null);
  var sum = 0.0;
  for (var i = 0; i < values.length; i++) {
    sum += values[i];
    if (i >= period) sum -= values[i - period];
    if (i >= period - 1) out[i] = sum / period;
  }
  return out;
}

/// Exponentieller Durchschnitt (k = 2/(n+1)), Startwert = SMA der ersten [period] Werte.
List<double?> ema(List<double> values, int period) {
  final out = List<double?>.filled(values.length, null);
  if (values.length < period) return out;
  final k = 2 / (period + 1);
  var prev = values.take(period).reduce((a, b) => a + b) / period;
  out[period - 1] = prev;
  for (var i = period; i < values.length; i++) {
    prev = values[i] * k + prev * (1 - k);
    out[i] = prev;
  }
  return out;
}

class BollingerBands {
  const BollingerBands(this.middle, this.upper, this.lower);
  final List<double?> middle;
  final List<double?> upper;
  final List<double?> lower;
}

/// Bollinger-Bänder: SMA ± k · Standardabweichung (Grundgesamtheit) über [period] Werte.
BollingerBands bollinger(List<double> values, {int period = 20, double k = 2}) {
  final mid = sma(values, period);
  final upper = List<double?>.filled(values.length, null);
  final lower = List<double?>.filled(values.length, null);
  for (var i = period - 1; i < values.length; i++) {
    final m = mid[i]!;
    var sq = 0.0;
    for (var j = i - period + 1; j <= i; j++) {
      sq += (values[j] - m) * (values[j] - m);
    }
    final sd = math.sqrt(sq / period);
    upper[i] = m + k * sd;
    lower[i] = m - k * sd;
  }
  return BollingerBands(mid, upper, lower);
}

/// Relative Stärke nach Wilder (0–100); erster Wert bei Index [period].
List<double?> rsi(List<double> values, {int period = 14}) {
  final out = List<double?>.filled(values.length, null);
  if (values.length <= period) return out;
  var gain = 0.0, loss = 0.0;
  for (var i = 1; i <= period; i++) {
    final d = values[i] - values[i - 1];
    if (d > 0) {
      gain += d;
    } else {
      loss -= d;
    }
  }
  gain /= period;
  loss /= period;
  double value(double g, double l) => l == 0 ? (g == 0 ? 50 : 100) : 100 - 100 / (1 + g / l);
  out[period] = value(gain, loss);
  for (var i = period + 1; i < values.length; i++) {
    final d = values[i] - values[i - 1];
    gain = (gain * (period - 1) + (d > 0 ? d : 0)) / period;
    loss = (loss * (period - 1) + (d < 0 ? -d : 0)) / period;
    out[i] = value(gain, loss);
  }
  return out;
}

enum CrossType { golden, death }

class Cross {
  const Cross(this.index, this.type);
  final int index;
  final CrossType type;

  @override
  bool operator ==(Object other) => other is Cross && other.index == index && other.type == type;
  @override
  int get hashCode => Object.hash(index, type);
  @override
  String toString() => 'Cross($index, ${type.name})';
}

/// Kreuzungen der schnellen über/unter die langsame Linie. Berühren ohne Seitenwechsel zählt nicht.
List<Cross> crosses(List<double?> fast, List<double?> slow) {
  final out = <Cross>[];
  int? lastSign;
  for (var i = 0; i < fast.length && i < slow.length; i++) {
    final f = fast[i], s = slow[i];
    if (f == null || s == null) continue;
    final sign = (f - s).sign.toInt();
    if (sign == 0) continue;
    if (lastSign != null && sign != lastSign) out.add(Cross(i, sign > 0 ? CrossType.golden : CrossType.death));
    lastSign = sign;
  }
  return out;
}

/// Relatives Volumen (RVOL): Volumen geteilt durch den Ø der letzten [period] Perioden (inkl. der aktuellen);
/// `null` ohne genug Werte oder bei Ø 0.
List<double?> relativeVolume(List<double> volumes, {int period = 20}) {
  final avg = sma(volumes, period);
  return [for (var i = 0; i < volumes.length; i++) (avg[i] == null || avg[i] == 0) ? null : volumes[i] / avg[i]!];
}

/// Indizes, an denen das relative Volumen mindestens [threshold] beträgt.
List<int> highVolumeIndices(List<double?> relative, {double threshold = 2}) => [
  for (var i = 0; i < relative.length; i++)
    if (relative[i] case final r? when r >= threshold) i,
];

/// On-Balance-Volume: Start bei 0, Volumen bei steigendem Schluss addiert, bei fallendem abgezogen.
List<double> obv(List<double> closes, List<double> volumes) {
  final out = List<double>.filled(closes.length, 0);
  for (var i = 1; i < closes.length; i++) {
    final d = closes[i] - closes[i - 1];
    out[i] = out[i - 1] + (d > 0 ? volumes[i] : (d < 0 ? -volumes[i] : 0));
  }
  return out;
}

double typicalPrice(double high, double low, double close) => (high + low + close) / 3;

/// Volumengewichteter Durchschnittspreis, kumuliert ab Index 0 (Anker); `null`, solange kein Volumen vorliegt.
List<double?> vwap(List<double> typical, List<double> volumes) {
  final out = List<double?>.filled(typical.length, null);
  var pv = 0.0, v = 0.0;
  for (var i = 0; i < typical.length; i++) {
    pv += typical[i] * volumes[i];
    v += volumes[i];
    if (v > 0) out[i] = pv / v;
  }
  return out;
}

/// Volumen nach Preisstufen mit Point of Control (Stufe mit dem meisten Volumen) und Value Area.
class VolumeProfile {
  const VolumeProfile({
    required this.min,
    required this.max,
    required this.volumes,
    required this.poc,
    required this.valueAreaLow,
    required this.valueAreaHigh,
  });

  final double min;
  final double max;

  /// Volumen je Stufe, von der niedrigsten Preisstufe aufwärts.
  final List<double> volumes;
  final int poc;

  /// Erste und letzte Stufe der Value Area (inklusive).
  final int valueAreaLow;
  final int valueAreaHigh;

  double get binSize => (max - min) / volumes.length;
  double binLow(int i) => min + i * binSize;
  double binHigh(int i) => min + (i + 1) * binSize;
}

/// Näherung aus Kerzen: Das Volumen jeder Periode wird gleichmäßig über ihre Spanne Tief–Hoch verteilt
/// (ohne Spanne komplett auf die Stufe des Kurses). Value Area: ab dem POC jeweils die volumenstärkere
/// Nachbarstufe hinzunehmen, bis [valueArea] des Gesamtvolumens erreicht ist.
VolumeProfile? volumeProfile(
  List<double> lows,
  List<double> highs,
  List<double> volumes, {
  int bins = 24,
  double valueArea = 0.7,
}) {
  final total = volumes.fold(0.0, (a, b) => a + b);
  if (lows.isEmpty || total <= 0) return null;
  final lo = lows.reduce(math.min);
  var hi = highs.reduce(math.max);
  if (hi <= lo) hi = lo + 1; // alle Kurse gleich: eine Stufe
  final size = (hi - lo) / bins;
  final out = List<double>.filled(bins, 0);
  int binOf(double price) => ((price - lo) / size).floor().clamp(0, bins - 1);

  for (var i = 0; i < volumes.length; i++) {
    final v = volumes[i];
    if (v <= 0) continue;
    final l = lows[i], h = highs[i];
    if (h - l < size * 1e-9) {
      out[binOf(l)] += v;
      continue;
    }
    for (var b = binOf(l); b <= binOf(h); b++) {
      final overlap = math.min(h, lo + (b + 1) * size) - math.max(l, lo + b * size);
      if (overlap > 0) out[b] += v * overlap / (h - l);
    }
  }

  var poc = 0;
  for (var b = 1; b < bins; b++) {
    if (out[b] > out[poc]) poc = b;
  }
  var low = poc, high = poc, sum = out[poc];
  while (sum < total * valueArea - 1e-9 && (low > 0 || high < bins - 1)) {
    final below = low > 0 ? out[low - 1] : -1.0;
    final above = high < bins - 1 ? out[high + 1] : -1.0;
    if (above >= below) {
      sum += out[++high];
    } else {
      sum += out[--low];
    }
  }
  return VolumeProfile(min: lo, max: hi, volumes: out, poc: poc, valueAreaLow: low, valueAreaHigh: high);
}
