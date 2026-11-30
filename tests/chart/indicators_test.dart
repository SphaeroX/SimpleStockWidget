import 'package:flutter_test/flutter_test.dart';
import 'package:simple_stock_widget/chart/indicators.dart';

void main() {
  final v = <double>[1, 2, 3, 4, 5, 6, 7, 8, 9, 10];

  test('SMA: null bis genug Werte, dann gleitender Durchschnitt', () {
    final s = sma(v, 3);
    expect(s.take(2), [null, null]);
    expect(s[2], 2);
    expect(s[9], 9);
  });

  test('EMA: Start mit SMA, dann exponentiell (k = 2/(n+1))', () {
    final e = ema(v, 3);
    expect(e[1], isNull);
    expect(e[2], 2);
    expect(e[3], closeTo(3, 1e-12)); // 4*0.5 + 2*0.5
    expect(e[9], closeTo(9, 1e-12));
  });

  test('Bollinger: Mitte = SMA, Bänder ± k·Standardabweichung', () {
    final b = bollinger([2, 4, 4, 4, 5, 5, 7, 9], period: 8, k: 2);
    expect(b.middle.last, 5);
    expect(b.upper.last, closeTo(9, 1e-12)); // σ = 2
    expect(b.lower.last, closeTo(1, 1e-12));
    expect(b.upper.first, isNull);
  });

  group('RSI (Wilder)', () {
    test('nur steigend → 100', () => expect(rsi(v, period: 3).last, 100));
    test('nur fallend → 0', () => expect(rsi(v.reversed.toList(), period: 3).last, 0));
    test('gleich viele Gewinne und Verluste → 50', () {
      expect(rsi([10, 11, 10, 11, 10], period: 4).last, closeTo(50, 1e-9));
    });
    test('zu wenige Werte → null', () => expect(rsi([1, 2], period: 14).every((x) => x == null), isTrue));
  });

  test('Kreuzungen: Golden Cross (schnell kreuzt nach oben), Death Cross (nach unten)', () {
    final fast = <double?>[null, 1, 2, 4, 3, 1];
    final slow = <double?>[null, 2, 2.5, 3, 3.5, 2];
    final c = crosses(fast, slow);
    expect(c, [const Cross(3, CrossType.golden), const Cross(4, CrossType.death)]);
  });

  test('Berührung ohne Durchkreuzen zählt nicht', () {
    expect(crosses(<double?>[1, 2, 1], <double?>[2, 2, 2]), isEmpty);
  });

  group('Volumen', () {
    test('relatives Volumen = Volumen / Ø der letzten n Perioden (inkl. aktueller)', () {
      final r = relativeVolume([1, 1, 1, 1, 4], period: 4);
      expect(r.take(3), [null, null, null]);
      expect(r[3], 1);
      expect(r[4], closeTo(4 / 1.75, 1e-12));
    });
    test('relatives Volumen bei Ø 0 → null', () => expect(relativeVolume([0, 0, 0], period: 2).last, isNull));

    test('Ausreißer: Indizes mit RVOL ≥ Schwelle', () {
      expect(highVolumeIndices([null, 1.0, 2.5, 1.9, 2.0], threshold: 2), [2, 4]);
    });

    test('OBV: Volumen an steigenden Tagen addieren, an fallenden abziehen, gleich = unverändert', () {
      expect(obv([10, 11, 11, 10, 12], [100, 200, 300, 400, 500]), [0, 200, 200, -200, 300]);
    });

    test('VWAP: kumulierter volumengewichteter typischer Preis ab Index 0', () {
      final v = vwap([10, 20, 30], [1, 1, 2]);
      expect(v, [10, 15, 22.5]);
      expect(vwap([10, 20], [0, 2]), [null, 20]);
    });

    test('typischer Preis = (Hoch + Tief + Schluss) / 3', () => expect(typicalPrice(12, 6, 9), 9));

    group('Volume Profile', () {
      test('Volumen nach Preisstufen, Point of Control und Value Area (70 %)', () {
        final p = volumeProfile([1, 2, 3, 4, 5], [1, 2, 3, 4, 5], [10, 25, 50, 15, 0], bins: 4)!;
        expect(p.min, 1);
        expect(p.max, 5);
        expect(p.volumes, [10, 25, 50, 15]);
        expect(p.poc, 2);
        expect((p.valueAreaLow, p.valueAreaHigh), (1, 2));
        expect(p.binLow(2), 3);
        expect(p.binHigh(2), 4);
      });

      test('Volumen einer Kerze wird anteilig über ihre Spanne verteilt', () {
        final p = volumeProfile([0, 10], [10, 10], [10, 0], bins: 5)!;
        for (final v in p.volumes) {
          expect(v, closeTo(2, 1e-9));
        }
      });

      test('ohne Volumen → null', () {
        expect(volumeProfile([1, 2], [1, 2], [0, 0]), isNull);
        expect(volumeProfile([], [], []), isNull);
      });
    });
  });
}
