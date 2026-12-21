import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/xirr.dart';

CivilDate _d(int y, int m, int d) => CivilDate(y, m, d);

DatedFlow _f(CivilDate on, int rupees) =>
    DatedFlow(on, Money.fromRupees(rupees));

final CivilDate _apr1 = _d(2026, 4, 1);

/// `days` after 1 Apr 2026.
DatedFlow _at(int days, int rupees) => _f(_apr1.addDays(days), rupees);

void main() {
  group('G-4 figures', () {
    test('sanity: −₹1,00,000 then +₹1,10,000 a year later is 10.0%', () {
      final r = xirr(<DatedFlow>[
        _f(_apr1, -100000),
        _f(_d(2027, 4, 1), 110000),
      ]);
      expect(r.status, XirrStatus.ok);
      expect(r.isOk, isTrue);
      expect(r.rate! * 100, closeTo(10.0, 0.1));
    });

    test('lending: −1,00,000 / +60,000 / +50,000 is 14.1%', () {
      final r = xirr(<DatedFlow>[
        _f(_apr1, -100000),
        _f(_d(2026, 10, 1), 60000),
        _f(_d(2027, 3, 31), 50000),
      ]);
      expect(r.rate! * 100, closeTo(14.1, 0.1));
    });

    test('net of funding: −50,000 / +7,000 / +50,000 is 15.1%', () {
      final r = xirr(<DatedFlow>[
        _f(_apr1, -50000),
        _f(_d(2026, 10, 1), 7000),
        _f(_d(2027, 3, 31), 50000),
      ]);
      expect(r.rate! * 100, closeTo(15.1, 0.1));
    });

    test('overdue loan valued at ₹0 is −63.9% (Newton leaves, bisection)', () {
      final r = xirr(<DatedFlow>[
        _f(_apr1, -100000),
        _f(_d(2026, 10, 1), 60000),
        _f(_d(2027, 3, 31), 0),
      ]);
      expect(r.status, XirrStatus.ok);
      expect(r.rate! * 100, closeTo(-63.9, 0.1));
    });
  });

  group('per-date aggregation', () {
    test('flows on one date are summed and input order does not matter', () {
      final split = xirr(<DatedFlow>[
        _f(_d(2027, 4, 1), 60000),
        _f(_apr1, -40000),
        _f(_d(2027, 4, 1), 50000),
        _f(_apr1, -60000),
      ]);
      expect(split.rate!, closeTo(0.1, 1e-9));
    });

    test('a date whose flows cancel drops out', () {
      // The +/− pair on 1 Apr nets to 0, leaving only an inflow.
      expect(
        xirr(<DatedFlow>[
          _f(_apr1, -500),
          _f(_apr1, 500),
          _f(_d(2026, 6, 1), 100),
        ]).status,
        XirrStatus.notEnoughData,
      );
      // t is measured from the earliest date with a non-zero flow.
      final r = xirr(<DatedFlow>[
        _f(_d(2026, 3, 1), 0),
        _f(_apr1, -100000),
        _f(_d(2027, 4, 1), 110000),
      ]);
      expect(r.rate!, closeTo(0.1, 1e-6));
    });
  });

  group('G-5 not enough data', () {
    test('no flows', () {
      expect(xirr(const <DatedFlow>[]), const XirrResult.notEnoughData());
    });

    test('only outflows', () {
      final r = xirr(<DatedFlow>[_at(0, -100), _at(30, -50)]);
      expect(r.status, XirrStatus.notEnoughData);
      expect(r.rate, isNull);
      expect(r.isOk, isFalse);
    });

    test('only inflows', () {
      expect(
        xirr(<DatedFlow>[_at(0, 100), _at(30, 50)]).status,
        XirrStatus.notEnoughData,
      );
    });

    test('an outflow and an inflow on one date only', () {
      expect(
        xirr(<DatedFlow>[_at(0, -100), _at(0, 300)]).status,
        XirrStatus.notEnoughData,
      );
    });
  });

  group('solver', () {
    test('Newton jumps below −100%; bisection finds −99%', () {
      final r = xirr(<DatedFlow>[_at(0, -100), _at(365, 1)]);
      expect(r.rate!, closeTo(-0.99, 1e-6));
    });

    test('Newton handles a rate above 100% (900%)', () {
      final r = xirr(<DatedFlow>[_at(0, -100), _at(365, 1000)]);
      expect(r.rate!, closeTo(9, 1e-6));
    });

    test('no real root: noConvergence (Newton leaves, no bracket)', () {
      // 100 − 300·x + 250·x² > 0 for every x: there is no rate.
      final r = xirr(<DatedFlow>[_at(0, 100), _at(183, -300), _at(365, 250)]);
      expect(r, const XirrResult.noConvergence());
      expect(r.rate, isNull);
    });

    test(
      'a root beyond the bracket: noConvergence (Newton exhausts, hi caps)',
      () {
        final r = xirr(<DatedFlow>[_at(0, -1), _at(4, 100000)]);
        expect(r.status, XirrStatus.noConvergence);
      },
    );
  });

  group('value types', () {
    test('DatedFlow equality, hash and toString', () {
      final a = _at(0, 5);
      expect(a, _at(0, 5));
      expect(a.hashCode, _at(0, 5).hashCode);
      expect(a == _at(1, 5), isFalse);
      expect(a == _at(0, 6), isFalse);
      expect(a == Object(), isFalse);
      expect(a.toString(), contains('2026-04-01'));
    });

    test('XirrResult equality, hash and toString', () {
      const ok = XirrResult.ok(0.1);
      expect(ok, const XirrResult.ok(0.1));
      expect(ok.hashCode, const XirrResult.ok(0.1).hashCode);
      expect(ok == const XirrResult.ok(0.2), isFalse);
      expect(
        const XirrResult.notEnoughData() == const XirrResult.noConvergence(),
        isFalse,
      );
      expect(ok == Object(), isFalse);
      expect(ok.toString(), contains('ok'));
    });
  });
}
