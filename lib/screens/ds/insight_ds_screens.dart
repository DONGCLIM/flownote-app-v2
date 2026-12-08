import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../design/fn_tokens.dart';
import '../../design/fn_feedback.dart';
import '../../design/fn_shell.dart';
import '../../design/fn_tab_intent.dart';
import '../../design/fn_sheet.dart';
import '../../design/fn_card.dart';
import '../../design/fn_charts_ds.dart';
import '../../providers/receipt_provider.dart';
import '../../models/purchase_list_model.dart';
import '../../models/receipt_model.dart';
import '../../services/auth_service.dart';
import '../../services/cost_calc.dart';
import '../../services/monthly_insight.dart';
import '../../services/purchase_list_service.dart';
import '../../widgets/fn_purchase_parts.dart';
import '../../widgets/fn_signup_sheet.dart';
import '../../services/guest_service.dart';
import '../../theme/fn_ds.dart';
import '../../widgets/fn_inquiry_parts.dart';
import 'fn_data.dart';
import 'purchase_memo_ds_screen.dart';
import 'saved_lists_ds_screen.dart';

/// 시안 `AppH3`의 서브 화면들을 1:1로 옮긴 파일.
/// trend / donut / price / insights / compare / guide(+season/cost/budget)

// ═══════════════════════════════════════════════════════════════════════
// trend — 월별 지출 추이
// ═══════════════════════════════════════════════════════════════════════
/// ```js
/// Shell(navTitle:'월별 지출 추이', onBack)
///   div p16 column gap:14
///     Card bordered
///       BarChart(recent6, w330 h130, onBar, activeIndex)
///       Divider margin '10px 0'
///       div space-between: [월] [금액 700]
///     Card bordered background: blue-99
///       div 13/700 mb6   '{월} 분석'
///       div 13 lh1.6     '최근 6개월 평균(₩X) 대비 ±N% 많이/적게 썼어요.'
///     div wds-body2-normal label-alternative  '최근 6개월 매입 지출 추이입니다...'
/// ```
class TrendDsScreen extends StatelessWidget {
  const TrendDsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = _TrendData.from(context.watch<ReceiptProvider>().allReceipts);

    return FnShell(
      navTitle: '월별 매입 추이',
      // 시즌 매입 비교 화면과 **같은** 앱 공통 배경색이다.
      // 지금까지는 배경도 흰색이라 흰 카드가 묻혀 구분이 안 됐다.
      // 색을 새로 만들지 않고 `FnDs.bg` 를 그대로 쓴다.
      bg: FnDs.bg,
      onBack: () => Navigator.of(context).pop(),
      child: ColoredBox(
        color: FnDs.bg,
        child: FnColumn(
          gap: 14,
          children: t.isEmpty
              ? const [
                  _SeasonCard(
                    child: Text('영수증을 찍으면 매입 추이가 보여요',
                        style: FnDs.tsBody),
                  ),
                ]
              : [
                  _chartCard(t),
                  _sumCard(t),
                  if (t.analysis.isNotEmpty) _analysisCard(t),
                ],
        ),
      ),
    );
  }

  // ── ① 월별 매입 추이 (올해 실선 · 작년 점선) ────────────────
  //
  // 🔴 시즌 매입 비교 화면의 카드/그림을 **그대로 가져다 쓴다.**
  //    `_SeasonCard` 와 `_SeasonTrendPainter` 는 한 줄도 고치지
  //    않았다(사장님 지시). 숫자만 사장님 영수증에서 온다.
  Widget _chartCard(_TrendData t) => _SeasonCard(
        title: '월별 매입 추이',
        // 작년 자료가 없으면 점선을 안 그리므로 안내도 줄인다.
        subtitle: t.hasPrev
            ? '${t.year}년 실선 · ${t.year - 1}년 점선'
            : '${t.year}년 실선',
        child: Column(
          children: [
            SizedBox(
              height: 120,
              width: double.infinity,
              child: CustomPaint(
                painter: _SeasonTrendPainter(
                  now: t.cur,
                  // 🔴 작년 자료가 없으면 **빈 줄**을 넘긴다. 0 을 넘기면
                  //    바닥에 점선이 한 줄 깔려 "작년엔 0원" 처럼 보인다.
                  //    빈 줄이면 그리는 반복문이 한 번도 안 돌아 사라진다.
                  prev: t.hasPrev ? t.prev : const <double>[],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                for (final m in t.labels)
                  Expanded(
                    child: Text(m,
                        textAlign: TextAlign.center, style: FnDs.tsSub),
                  ),
              ],
            ),
          ],
        ),
      );

  // ── ② 합계 · 전년 동기 · 증감 ──────────────────────────────
  Widget _sumCard(_TrendData t) => _SeasonCard(
        child: Column(
          children: [
            _row('${t.year}년 ${t.labels.first}~${t.labels.last}',
                _won(t.total),
                bold: true),
            // 🔴 작년 자료가 없으면 두 줄과 구분선을 통째로 숨긴다.
            if (t.hasPrev) ...[
              const SizedBox(height: FnDs.gapXs),
              _row('전년 동기', _won(t.prevTotal)),
              const SizedBox(height: FnDs.gapS),
              const Divider(height: 1, thickness: 1, color: FnDs.hair),
              const SizedBox(height: FnDs.gapS),
              _row('증감',
                  '${t.diff >= 0 ? '+' : '-'}${_won(t.diff.abs())}',
                  bold: true, valueColor: FnDs.coral),
            ],
          ],
        ),
      );

  /// 시즌 화면의 합계 줄과 **같은 모양**. (왼쪽 이름 / 오른쪽 금액)
  Widget _row(String label, String value,
      {bool bold = false, Color? valueColor}) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontFamily: FnDs.font,
              fontSize: FnDs.fontS,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
              color: bold ? FnDs.title : FnDs.body,
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontFamily: FnDs.font,
            fontSize: FnDs.fontM,
            fontWeight: FontWeight.w700,
            color: valueColor ?? FnDs.title,
          ),
        ),
      ],
    );
  }

  // ── ③ 데이터 분석 ─────────────────────────────────────────
  //
  // 🔴 문장은 `_TrendData` 가 **사장님 영수증으로 셈해서** 만든다.
  //    셀 수 없는 항목은 아예 빠지므로 고정 문장이 없다.
  Widget _analysisCard(_TrendData t) => _SeasonCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.menu_book_rounded,
                    size: 16, color: FnDs.coral),
                const SizedBox(width: FnDs.gapXs),
                const Text('데이터 분석', style: FnDs.tsSection),
              ],
            ),
            const SizedBox(height: FnDs.gapS),
            for (var i = 0; i < t.analysis.length; i++)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : FnDs.gapS),
                child: Text(t.analysis[i], style: FnDs.tsBody),
              ),
          ],
        ),
      );
}

/// 1,234,000원 — 시안은 ₩ 기호 없이 '원' 을 쓴다.
String _won(num v) {
  final n = v.round().abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < n.length; i++) {
    if (i > 0 && (n.length - i) % 3 == 0) b.write(',');
    b.write(n[i]);
  }
  return '${v < 0 ? '-' : ''}$b원';
}

/// 추이 화면이 쓰는 모든 수치. **전부 사장님이 찍은 영수증으로 센다.**
///
/// 🔴 고정 문장·샘플 숫자는 한 줄도 쓰지 않는다. 셀 수 없는 항목은
///    아예 넣지 않는다(사장님 지시 2026-11-30).
class _TrendData {
  const _TrendData({
    required this.year,
    required this.labels,
    required this.cur,
    required this.prev,
    required this.hasPrev,
    required this.analysis,
  });

  final int year;
  final List<String> labels;
  final List<double> cur;
  final List<double> prev;
  final bool hasPrev;
  final List<String> analysis;

  bool get isEmpty => labels.isEmpty;
  double get total => cur.fold<double>(0, (s, v) => s + v);
  double get prevTotal => prev.fold<double>(0, (s, v) => s + v);
  double get diff => total - prevTotal;

  static const _none = _TrendData(
    year: 0,
    labels: <String>[],
    cur: <double>[],
    prev: <double>[],
    hasPrev: false,
    analysis: <String>[],
  );

  static _TrendData from(List<ReceiptModel> rs) {
    if (rs.isEmpty) return _none;

    // 가장 최근 자료가 있는 해를 '올해' 로 본다.
    var year = rs.first.date.year;
    for (final r in rs) {
      if (r.date.year > year) year = r.date.year;
    }
    // 그 해에 자료가 있는 마지막 달까지만 그린다.
    var last = 0;
    for (final r in rs) {
      if (r.date.year == year && r.date.month > last) last = r.date.month;
    }
    if (last == 0) return _none;

    final labels = <String>[];
    final cur = <double>[];
    final prev = <double>[];
    for (var m = 1; m <= last; m++) {
      labels.add('$m월');
      var a = 0.0, b = 0.0;
      for (final r in rs) {
        if (r.date.month != m) continue;
        if (r.date.year == year) a += r.totalAmount;
        if (r.date.year == year - 1) b += r.totalAmount;
      }
      cur.add(a);
      prev.add(b);
    }
    final hasPrev = prev.any((v) => v > 0);

    return _TrendData(
      year: year,
      labels: labels,
      cur: cur,
      prev: prev,
      hasPrev: hasPrev,
      analysis: _analyze(rs, year, last, cur, prev, hasPrev),
    );
  }

  /// 한 달 증감 한 줄.
  ///
  /// 🔴 시즌 매입 비교 화면과 **같은 표시**를 쓴다(#201).
  ///    금액을 앞에 두고 퍼센트를 괄호로 붙인다. 퍼센트만 있으면
  ///    얼마가 움직였는지 감이 안 온다.
  ///      '6월에 전달보다 48만 원 더 썼어요 (+19%)'
  ///    100% 를 넘기는 비율은 [fnDelta] 가 알아서 뺀다.
  ///
  /// [amt] 는 전달 대비 변화액, [base] 는 전달 금액이다.
  static String _deltaLine(int m, double amt, double base, bool up) =>
      '$m월에 전달보다 ${fnDelta(amt, base)} '
      '${up ? '더' : '덜'} 썼어요.';

  /// 셀 수 있는 문장만 만든다. 조건이 안 되면 그 줄은 빠진다.
  static List<String> _analyze(List<ReceiptModel> rs, int year, int last,
      List<double> cur, List<double> prev, bool hasPrev) {
    final out = <String>[];
    final used = <int>[];           // 자료가 있는 달(1부터)
    for (var i = 0; i < cur.length; i++) {
      if (cur[i] > 0) used.add(i + 1);
    }
    if (used.isEmpty) return out;

    final sum = cur.fold<double>(0, (s, v) => s + v);

    // ① 전년 동기 대비 증감 % — 작년 같은 기간 자료가 있을 때만.
    if (hasPrev) {
      final p = prev.fold<double>(0, (s, v) => s + v);
      if (p > 0) {
        // 금액을 앞에, 퍼센트를 괄호로. (시즌 화면과 같은 표시)
        out.add('전년 동기보다 ${fnDelta(sum - p, p)} '
            '${sum >= p ? '더' : '덜'} 썼어요.');
      }
    }

    // ② 증가폭이 가장 큰 달 · 가장 많이 줄어든 달 — 2개월 이상일 때만.
    if (used.length >= 2) {
      // 고르는 기준은 예전 그대로 **비율**이다. 말로 적을 때만
      // 금액을 앞에 내세운다.
      int? upM, downM;
      double up = 0, down = 0;
      double upAmt = 0, downAmt = 0, upBase = 0, downBase = 0;
      for (var k = 1; k < used.length; k++) {
        final a = cur[used[k - 1] - 1], b = cur[used[k] - 1];
        if (a <= 0) continue;
        final pct = (b - a) / a * 100;
        if (upM == null || pct > up) {
          up = pct;
          upAmt = b - a;
          upBase = a;
          upM = used[k];
        }
        if (downM == null || pct < down) {
          down = pct;
          downAmt = b - a;
          downBase = a;
          downM = used[k];
        }
      }
      if (upM != null && up > 0) {
        out.add(_deltaLine(upM, upAmt, upBase, true));
      }
      if (downM != null && down < 0) {
        out.add(_deltaLine(downM, downAmt, downBase, false));
      }
    }

    // ③ 기간 한 달 평균 매입.
    out.add('기간 중 월 평균 매입은 ${_won(sum / used.length)}이에요.');

    // ④ 최근 3개월 증가세 / 감소세 — 3개월 이상일 때만.
    if (used.length >= 3) {
      final t = used.sublist(used.length - 3).map((m) => cur[m - 1]).toList();
      if (t[0] < t[1] && t[1] < t[2]) {
        out.add('최근 3개월은 증가세예요.\n매입이 늘어난 까닭을 한 번 살펴보세요.');
      } else if (t[0] > t[1] && t[1] > t[2]) {
        out.add('최근 3개월은 감소세예요.\n재고가 부족하지 않은지 함께 확인해보세요.');
      }
    }

    // ⑤ 변동이 가장 큰 품목군 — 품목 자료가 있을 때만.
    final half = used.length ~/ 2;
    if (half >= 1) {
      final early = <String, double>{};
      final late_ = <String, double>{};
      for (final r in rs) {
        if (r.date.year != year) continue;
        final idx = used.indexOf(r.date.month);
        if (idx < 0) continue;
        final box = idx < half ? early : late_;
        for (final it in r.items) {
          final g = MonthlyInsight.groupOf(it.name).label;
          box[g] = (box[g] ?? 0) + it.quantity * it.unitPrice;
        }
      }
      String? best;
      double bestPct = 0, bestAmt = 0, bestBase = 0;
      for (final e in early.entries) {
        if (e.value <= 0) continue;
        final pct = ((late_[e.key] ?? 0) - e.value) / e.value * 100;
        if (best == null || pct.abs() > bestPct.abs()) {
          best = e.key;
          bestPct = pct;
          bestAmt = (late_[e.key] ?? 0) - e.value;
          bestBase = e.value;
        }
      }
      if (best != null && bestPct != 0) {
        out.add('품목군 중 $best의 변동이 '
            '${fnDelta(bestAmt, bestBase)} 로 가장 컸어요.');
      }
    }

    return out;
  }
}

// ═══════════════════════════════════════════════════════════════════════
// donut — 면세 / 과세 비중
// ═══════════════════════════════════════════════════════════════════════
/// ```js
/// Shell(navTitle:'면세 / 과세 비중', onBack)
///   div p16 column gap:16 alignItems:center
///     Donut(size:180, thickness:30, rotate:DONUT_ROTATE)
///     div width:100% column gap:8
///       각 항목: [●10px  label]  ...  [%  label-alternative] [금액 700]
///                padding '8px 4px', active면 background fill-normal, radius 8
///     activeSlice===0 && Card bordered violet-95  '부자재 지출 비율이 전월 대비 5% 증가했어요.'
/// ```
class DonutDsScreen extends StatefulWidget {
  const DonutDsScreen({super.key});
  @override
  State<DonutDsScreen> createState() => _DonutDsScreenState();
}

class _DonutDsScreenState extends State<DonutDsScreen> {
  int? _active;

  @override
  Widget build(BuildContext context) {
    // 실데이터가 있으면 실제 과세/면세 금액, 없으면 시안 수치.
    final data = FnDemo.resolve(context.watch<ReceiptProvider>()).taxData;
    final total = data.fold<double>(0, (s, d) => s + d.value);

    return FnShell(
      navTitle: '면세 / 과세 비중',
      onBack: () => Navigator.of(context).pop(),
      child: FnColumn(
        gap: 16,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          FnDonut(
            data: data,
            size: 180,
            thickness: 30,
            rotate: FnDemo.donutRotate,
            activeIndex: _active,
            onSlice: (i) => setState(() => _active = i),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(data.length, (i) {
              final v = data[i];
              final active = _active == i;
              return GestureDetector(
                onTap: () => setState(() => _active = i),
                behavior: HitTestBehavior.opaque,
                child: Container(
                  margin: EdgeInsets.only(top: i == 0 ? 0 : 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                  decoration: BoxDecoration(
                    color: active ? FnColors.fillNormal : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: v.color,
                              borderRadius: BorderRadius.circular(5),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(v.label, style: _t14),
                        ],
                      ),
                      Row(
                        children: [
                          Text(
                            '${(v.value / total * 100).round()}%',
                            style:
                                _t14.copyWith(color: FnColors.labelAlternative),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            FnDemo.won(v.value),
                            style: _t14.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
          if (_active == 0)
            FnCard(
              bordered: true,
              color: const Color(0xFFFCEEEB), // violet-95
              child: Text('부자재 지출 비율이 전월 대비 5% 증가했어요.', style: _t13),
            ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════
// 구매한 꽃값 추이 — 셈하는 곳 (#209)
// ═══════════════════════════════════════════════════════════════════════
//
// 🔴 화면 세 곳(추이 화면·허브 카드·홈 카드)이 **이 함수 하나**를 쓴다.
//    각자 세면 홈에 뜬 단가와 추이 화면의 단가가 어긋난다.
//
// 🔴 경매 시세가 아니다. **사장님이 실제로 치른 값**이다. 영수증은
//    읽기만 한다.

/// 품목 이름을 묶는 열쇠. (#209)
///
/// 🔴 영수증에 적힌 **이름 그대로** 쓰되, 견줄 때 띄어쓰기와 괄호만
///    무시한다. `장미(레드)` = `장미 레드` = `장미레드`.
///    품종·색이 다르면(`장미(화이트)`) 다른 품목이다 — 값이 다르니까.
String fnPriceKey(String name) =>
    name.replaceAll(RegExp(r'[\s()（）\[\]]'), '').toLowerCase();

/// 한 번의 구매. (#209)
@immutable
class FnBuy {
  const FnBuy({
    required this.date,
    required this.price,
    required this.unit,
    required this.vendor,
  });

  final DateTime date;
  final double price;
  final String unit;
  final String vendor;

  /// `07.24`
  String get dayLabel => '${date.month.toString().padLeft(2, '0')}.'
      '${date.day.toString().padLeft(2, '0')}';
}

/// 품목 하나의 구매 흐름. (#209)
@immutable
class FnItemTrend {
  const FnItemTrend({required this.name, required this.buys});

  /// 화면에 보일 이름. 가장 최근 영수증에 적힌 표기를 쓴다.
  final String name;

  /// 산 기록. **날짜 오름차순**이다.
  final List<FnBuy> buys;

  FnBuy get last => buys.last;
  double get price => last.price;
  String get unit => last.unit.trim().isEmpty ? '단' : last.unit.trim();

  /// 한 번만 샀다. 견줄 지난번이 없다.
  bool get isFirst => buys.length < 2;

  /// 지난번 단가. 한 번만 샀으면 0.
  double get before => isFirst ? 0 : buys[buys.length - 2].price;

  double get diff => isFirst ? 0 : price - before;

  /// `▲ 500원 (+6.7%)` / `▼ …` / 한 번만 샀으면 `첫 기록`.
  String get deltaLabel {
    if (isFirst) return '첫 기록';
    if (diff == 0) return '지난번과 같아요';
    final arrow = diff > 0 ? '▲' : '▼';
    // fnDelta 를 그대로 쓴다(#200). 부호 글자만 화살표로 바꾼다.
    final body = fnDelta(diff, before).replaceFirst(RegExp(r'^[+−]'), '');
    return '$arrow $body';
  }

  /// 그래프에 그릴 최근 10번.
  List<FnBuy> get recent10 =>
      buys.length <= 10 ? buys : buys.sublist(buys.length - 10);

  /// 거래처마다 가장 최근 구매. 싼 곳이 앞.
  List<FnBuy> get byVendor {
    final map = <String, FnBuy>{};
    for (final b in buys) {
      if (b.vendor.trim().isEmpty) continue;
      final old = map[b.vendor];
      if (old == null || b.date.isAfter(old.date)) map[b.vendor] = b;
    }
    final out = map.values.toList()..sort((a, b) => a.price.compareTo(b.price));
    return out;
  }
}

/// 영수증에서 품목별 구매 흐름을 뽑는다. **여기 한 곳에서만 센다.** (#209)
///
/// 돌려주는 순서 = **최근 3개월에 가장 자주 산 품목** 순. 그 기간에 산 것이
/// 없으면 전체 기록으로 샌다(오래 쉬었다 오신 분께 빈 화면을 보이지 않는다).
List<FnItemTrend> fnItemTrends(List<ReceiptModel> rs, {DateTime? now}) {
  final today = now ?? DateTime.now();
  final since = DateTime(today.year, today.month - 3, today.day);

  final buys = <String, List<FnBuy>>{};
  final label = <String, String>{};
  final labelAt = <String, DateTime>{};

  for (final r in rs) {
    for (final it in r.items) {
      final name = it.name.trim();
      if (name.isEmpty || it.unitPrice <= 0) continue;
      final key = fnPriceKey(name);
      if (key.isEmpty) continue;
      buys.putIfAbsent(key, () => <FnBuy>[]).add(FnBuy(
            date: r.date,
            price: it.unitPrice,
            unit: it.unit,
            vendor: r.storeName.trim(),
          ));
      // 이름 표기는 **가장 최근 영수증** 것을 쓴다.
      final at = labelAt[key];
      if (at == null || r.date.isAfter(at)) {
        label[key] = name;
        labelAt[key] = r.date;
      }
    }
  }

  final out = <FnItemTrend>[];
  for (final e in buys.entries) {
    final list = e.value..sort((a, b) => a.date.compareTo(b.date));
    out.add(FnItemTrend(name: label[e.key] ?? e.key, buys: list));
  }

  int recentCount(FnItemTrend t) =>
      t.buys.where((b) => !b.date.isBefore(since)).length;

  final hasRecent = out.any((t) => recentCount(t) > 0);
  out.sort((a, b) {
    final ca = hasRecent ? recentCount(a) : a.buys.length;
    final cb = hasRecent ? recentCount(b) : b.buys.length;
    if (ca != cb) return cb.compareTo(ca);
    // 같은 횟수면 최근에 산 것이 앞.
    return b.last.date.compareTo(a.last.date);
  });
  if (hasRecent) out.removeWhere((t) => recentCount(t) == 0);
  return out;
}

// ═══════════════════════════════════════════════════════════════════════
// price — 시세 트래커
// ═══════════════════════════════════════════════════════════════════════
/// ```js
/// Shell(navTitle:'시세 트래커', onBack)
///   div p16 column gap:14
///     chipRow  (품목 Chip들, locked && !isPro → ' 🔒' + proModal)
///     Card bordered
///       div space-between baseline mb10: [₩8,000 /단 22/700] [Badge +12% 전월대비]
///       isRose ? LineChart(dates, 320x100) : BarChart(months, 320x100, orange-50)
///       isRose && 거래처별 단가 비교 (borderTop 1px, gap 6)
///     note
/// ```
class PriceDsScreen extends StatefulWidget {
  const PriceDsScreen({super.key});
  @override
  State<PriceDsScreen> createState() => _PriceDsScreenState();
}

class _PriceDsScreenState extends State<PriceDsScreen> {
  /// 고른 품목 이름. null 이면 가장 자주 산 품목.
  String? _item;

  @override
  Widget build(BuildContext context) {
    final rs = context.watch<ReceiptProvider>().allReceipts;
    final all = fnItemTrends(rs);

    if (all.isEmpty) {
      return FnShell(
        navTitle: '구매한 꽃값 추이',
        bg: FnDs.bg,
        onBack: () => Navigator.of(context).pop(),
        child: ColoredBox(
          color: FnDs.bg,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(FnDs.pagePad),
              child: Text(
                '영수증을 찍으면 구매한 꽃값 흐름이 보여요',
                textAlign: TextAlign.center,
                style: FnDs.tsSub,
              ),
            ),
          ),
        ),
      );
    }

    // 알약은 가장 자주 산 네 가지. 고른 것이 그 안에 없으면 끼워 넣는다.
    final chips = all.take(4).toList();
    final picked = all.firstWhere(
      (t) => t.name == _item,
      orElse: () => chips.first,
    );
    if (!chips.any((t) => t.name == picked.name)) chips.insert(0, picked);

    return FnShell(
      navTitle: '구매한 꽃값 추이',
      bg: FnDs.bg,
      onBack: () => Navigator.of(context).pop(),
      child: ColoredBox(
        color: FnDs.bg,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
              FnDs.pagePad, 14, FnDs.pagePad, FnDs.gapXl),
          children: [
            // ① 품목 알약
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final t in chips) ...[
                    FnPill(
                      label: t.name,
                      selected: t.name == picked.name,
                      onTap: () => setState(() => _item = t.name),
                    ),
                    const SizedBox(width: FnDs.gapXs),
                  ],
                ],
              ),
            ),
            const SizedBox(height: FnDs.gapS),
            // ② 최근 단가 큰 카드
            _PriceHeadCard(trend: picked),
            const SizedBox(height: FnDs.gapS),
            // ③ 단가 추이 그래프
            _PriceChartCard(trend: picked),
            const SizedBox(height: FnDs.gapS),
            // ④ 거래처별 단가
            _PriceVendorCard(trend: picked),
            const SizedBox(height: FnDs.gapS),
            const Text(
              '내 영수증에 기록된 구매 가격 기준이에요. 경매 시세와 다를 수 있어요.',
              style: FnDs.tsSub,
            ),
          ],
        ),
      ),
    );
  }
}

/// ② 최근 단가 + 지난번 대비. (#209)
class _PriceHeadCard extends StatelessWidget {
  const _PriceHeadCard({required this.trend});

  final FnItemTrend trend;

  @override
  Widget build(BuildContext context) {
    final up = trend.diff > 0;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(FnDs.cardPad),
      decoration: FnDs.cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                CostCalc.won(trend.price),
                style: const TextStyle(
                  fontFamily: FnDs.font,
                  fontSize: FnDs.font2xl,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  color: FnDs.title,
                ),
              ),
              const SizedBox(width: 4),
              Text('/${trend.unit}', style: FnDs.tsSub),
            ],
          ),
          const SizedBox(height: FnDs.gapXs),
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: trend.isFirst ? FnDs.bg : FnDs.coralFaint,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              trend.isFirst
                  ? '첫 기록'
                  : '지난번보다 ${trend.deltaLabel}',
              style: TextStyle(
                fontFamily: FnDs.font,
                fontSize: FnDs.fontXs,
                fontWeight: FontWeight.w700,
                color: trend.isFirst
                    ? FnDs.sub
                    : (up ? FnDs.coral : FnDs.body),
              ),
            ),
          ),
          const SizedBox(height: FnDs.gapXs),
          Text(
            '${trend.name} · ${trend.buys.length}번 구매 · '
            '최근 ${trend.last.dayLabel}',
            style: FnDs.tsSub,
          ),
        ],
      ),
    );
  }
}

/// ③ 최근 열 번의 단가를 점으로 잇는다. (#209)
class _PriceChartCard extends StatelessWidget {
  const _PriceChartCard({required this.trend});

  final FnItemTrend trend;

  @override
  Widget build(BuildContext context) {
    final buys = trend.recent10;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(FnDs.cardPad),
      decoration: FnDs.cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('단가 추이', style: FnDs.tsSection),
          const SizedBox(height: FnDs.gapM),
          SizedBox(
            height: 120,
            child: CustomPaint(
              painter: _PriceLinePainter(buys),
              size: Size.infinite,
            ),
          ),
          const SizedBox(height: FnDs.gapXs),
          Row(
            children: [
              for (final b in buys)
                Expanded(
                  child: Text(
                    b.dayLabel,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    style: const TextStyle(
                      fontFamily: FnDs.font,
                      fontSize: 9.5,
                      color: FnDs.sub,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 꺾은선 + 가장 싼 점·비싼 점에 금액. (#209)
class _PriceLinePainter extends CustomPainter {
  const _PriceLinePainter(this.buys);

  final List<FnBuy> buys;

  @override
  void paint(Canvas canvas, Size size) {
    if (buys.isEmpty) return;
    var lo = buys.first.price, hi = buys.first.price;
    for (final b in buys) {
      if (b.price < lo) lo = b.price;
      if (b.price > hi) hi = b.price;
    }
    // 전부 같은 값이면 가운데 한 줄로 그린다.
    final span = hi - lo;
    const pad = 22.0;

    Offset at(int i) {
      final dx = buys.length == 1
          ? size.width / 2
          : size.width * i / (buys.length - 1);
      final t = span <= 0 ? 0.5 : (buys[i].price - lo) / span;
      final dy = size.height - pad - (size.height - pad * 2) * t;
      return Offset(dx, dy);
    }

    final line = Paint()
      ..color = FnDs.coral
      ..strokeWidth = 2.4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < buys.length; i++) {
      path.lineTo(at(i).dx, at(i).dy);
    }
    canvas.drawPath(path, line);

    final dot = Paint()..color = FnDs.coral;
    for (var i = 0; i < buys.length; i++) {
      canvas.drawCircle(at(i), 2.8, dot);
    }

    // 가장 싼 점·비싼 점에만 금액을 적는다. 전부 적으면 겹쳐서 못 읽는다.
    if (span <= 0) return;
    var loAt = 0, hiAt = 0;
    for (var i = 0; i < buys.length; i++) {
      if (buys[i].price < buys[loAt].price) loAt = i;
      if (buys[i].price > buys[hiAt].price) hiAt = i;
    }
    void tag(int i, bool above) {
      final tp = TextPainter(
        text: TextSpan(
          text: CostCalc.comma(buys[i].price),
          style: const TextStyle(
            fontFamily: FnDs.font,
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: FnDs.body,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final o = at(i);
      var dx = o.dx - tp.width / 2;
      if (dx < 0) dx = 0;
      if (dx + tp.width > size.width) dx = size.width - tp.width;
      tp.paint(canvas, Offset(dx, above ? o.dy - 16 : o.dy + 6));
    }

    tag(hiAt, true);
    tag(loAt, false);
  }

  @override
  bool shouldRepaint(covariant _PriceLinePainter old) => old.buys != buys;
}

/// ④ 거래처별 단가. (#209)
///
/// 🔴 '최저가' 는 **최근 4주 안에 산 곳끼리만** 견준다. 반년 전 값이
///    오늘 가장 싼 곳처럼 보이면 그걸 믿고 갔다가 헛걸음하신다.
///    오래된 곳은 흐리게 두고 견주지 않는다.
class _PriceVendorCard extends StatelessWidget {
  const _PriceVendorCard({required this.trend});

  final FnItemTrend trend;

  @override
  Widget build(BuildContext context) {
    final rows = trend.byVendor;
    if (rows.isEmpty) return const SizedBox.shrink();

    final fresh = DateTime.now().subtract(const Duration(days: 28));
    double? best;
    for (final b in rows) {
      if (b.date.isBefore(fresh)) continue;
      if (best == null || b.price < best) best = b.price;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(FnDs.cardPad),
      decoration: FnDs.cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('거래처별 단가', style: FnDs.tsSection),
          const SizedBox(height: FnDs.gapS),
          for (final b in rows) ...[
            Builder(builder: (_) {
              final old = b.date.isBefore(fresh);
              final isBest = !old && best != null && b.price == best;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        b.vendor,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: FnDs.font,
                          fontSize: FnDs.fontM,
                          fontWeight: FontWeight.w600,
                          color: old ? FnDs.sub : FnDs.title,
                        ),
                      ),
                    ),
                    if (isBest) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: FnDs.coralFaint,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          '최저가',
                          style: TextStyle(
                            fontFamily: FnDs.font,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: FnDs.coral,
                          ),
                        ),
                      ),
                      const SizedBox(width: FnDs.gapXs),
                    ],
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          CostCalc.won(b.price),
                          style: TextStyle(
                            fontFamily: FnDs.font,
                            fontSize: FnDs.fontM,
                            fontWeight: FontWeight.w700,
                            color: old ? FnDs.sub : FnDs.title,
                          ),
                        ),
                        Text('${b.dayLabel} 구매',
                            style: const TextStyle(
                              fontFamily: FnDs.font,
                              fontSize: 11,
                              color: FnDs.sub,
                            )),
                      ],
                    ),
                  ],
                ),
              );
            }),
          ],
          if (rows.any((b) => b.date.isBefore(fresh))) ...[
            const SizedBox(height: FnDs.gapXs),
            const Text(
              '흐린 곳은 4주보다 오래된 기록이라 최저가 비교에서 뺐어요.',
              style: FnDs.tsSub,
            ),
          ],
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════
// insights — 월별 인사이트 (#180)
// ═══════════════════════════════════════════════════════════════════════
/// 월별 인사이트 — 매입을 돌아보는 리포트. (시안 #180 · 규칙 #181)
///
/// ## 배치 (시안 순서)
///
/// ```
///   [←] 월별 인사이트
///   ┌ 2026년 7월 점검 결과                 ┐ _InsightHeadCard (코랄)
///   │ 살펴볼 항목 4건                      │
///   │ 절감 여지 175,000원                  │
///   │ 영수증 8매 · 매입 3,050,000원         │
///   └ 지난 3개월 평균과 비교했어요           ┘
///   (전체 4)(단가 3)(지출 1)                 _InsightChips
///   ┌ [단가] 장미(레드) 단가 급등           ┐ _InsightCardView
///   │ +12.0%        7,140원 → 8,000원      │
///   │ 절감 여지 77,000원                    │
///   │ 지난 3개월 평균보다 …                 │
///   └ 구매한 꽃값 추이 보기 ›                ┘ → PriceDsScreen
///   내 영수증 데이터를 기반으로 계산해요
/// ```
///
/// ## 세 가지 모습 (#181)
///
/// | 영수증 | 보이는 것 |
/// |---|---|
/// | 지난달 + 그 이전 달 | 비교 리포트 — 단가·지출 카드 |
/// | 지난달뿐 / 이번 달뿐 | **첫 달 리포트** — 품목 비중·많이 산 품목 |
/// | 하나도 없음 | 안내와 스캔 버튼 |
///
/// 🔴 셈은 이 파일에서 하지 않는다. 화면에서 또 나누면 배지의 `+12.0%` 와
///    설명 문장의 `12.0%` 가 어긋난다.
class InsightsDsScreen extends StatefulWidget {
  const InsightsDsScreen({super.key, this.report, this.now});

  /// 미리 만든 리포트. 비워 두면 내 영수증에서 만든다.
  ///
  /// 🔴 테스트에서 Provider 없이 띄우려고 열어 두었다. (원가 계산기와 같은 방식)
  final MonthlyInsightReport? report;

  /// '오늘'을 바꿔 끼울 수 있게 둔다. 테스트에서 달을 고정한다.
  final DateTime? now;

  @override
  State<InsightsDsScreen> createState() => _InsightsDsScreenState();
}

class _InsightsDsScreenState extends State<InsightsDsScreen> {
  /// null 이면 전체. 아니면 그 묶음만. (#212 묶음 이름을 글자로 든다)
  String? _filter;

  MonthlyInsightReport? _build() {
    final given = widget.report;
    if (given != null) return given;
    try {
      return MonthlyInsight.build(
        context.watch<ReceiptProvider>().allReceipts,
        now: widget.now,
      );
    } catch (_) {
      // Provider 가 없는 자리(테스트 등)에서는 만들지 않는다.
      return null;
    }
  }

  /// 내 영수증. Provider 가 없는 자리에서는 빈 목록이다.
  List<ReceiptModel> _receipts() {
    try {
      return context.watch<ReceiptProvider>().allReceipts;
    } catch (_) {
      return const <ReceiptModel>[];
    }
  }

  /// 루트로 나간 뒤 스캔 탭을 연다. (#113 과 같은 방식)
  void _goScan() {
    FnTabIntent.request('scan');
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  void _open(Widget page) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => page),
    );
  }

  // ── 카드 만들기 ──────────────────────────────────────────────
  //
  // 🔴 #212 **새 계산을 만들지 않았다.** 이미 있는 것만 가져다 쓴다.
  //    · 단가·거래처 → `fnItemTrends()` (구매한 꽃값 추이, #209)
  //    · 부자재 비중 → `MonthlyInsight.groupOf()` (홈 품목 비중, #183)
  //    · 지출 증가   → `MonthlyInsight.build()` 가 이미 센 지출 카드
  //    영수증은 읽기만 한다.

  /// 목적격 조사. `거베라를` · `장미을` 이 아니라 `장미를`.
  static String _obj(String name) {
    if (name.isEmpty) return '$name를';
    final c = name.codeUnitAt(name.length - 1);
    final hasFinal =
        c >= 0xAC00 && c <= 0xD7A3 && (c - 0xAC00) % 28 != 0;
    return hasFinal ? '$name을' : '$name를';
  }

  /// ③ 단가 카드 — 지난번보다 10% 넘게 움직인 품목, 최대 3개. (#212)
  List<_Row> _priceRows(List<ReceiptModel> rs, DateTime month) {
    final out = <_Row>[];
    for (final t in fnItemTrends(rs)) {
      if (t.isFirst) continue;
      // 이번 달에 산 것만 본다.
      if (t.last.date.year != month.year ||
          t.last.date.month != month.month) {
        continue;
      }
      final before = t.before;
      if (before <= 0) continue;
      if ((t.diff / before).abs() <= MonthlyInsight.riseThreshold) continue;

      final up = t.diff > 0;
      out.add(_Row(
        kind: '단가',
        title: up
            ? '${t.name} 단가가 올랐어요'
            : '${_obj(t.name)} 더 싸게 샀어요',
        big: '${up ? '▲' : '▼'} ${CostCalc.won(t.diff.abs())}',
        rise: up,
        sub: '지난번 ${CostCalc.won(before)} → 이번 ${CostCalc.won(t.price)}',
        linkLabel: '구매한 꽃값 추이 보기',
        onLink: () => _open(const PriceDsScreen()),
        weight: t.diff.abs(),
      ));
    }
    out.sort((a, b) => b.weight.compareTo(a.weight));
    return out.length <= 3 ? out : out.sublist(0, 3);
  }

  /// ④ 거래처 카드 — 최근 4주 안에 두 곳 이상에서 산 품목. (#212)
  ///
  /// 🔴 절감액은 셈하지 않는다(사장님 지시). 값만 나란히 보여 드린다.
  _Row? _vendorRow(List<ReceiptModel> rs) {
    final fresh = DateTime.now().subtract(const Duration(days: 28));
    _Row? best;
    var widest = 0.0;

    for (final t in fnItemTrends(rs)) {
      // `byVendor` 는 거래처마다 최근 한 건을, 싼 곳부터 돌려준다. (#209)
      final recent =
          t.byVendor.where((b) => !b.date.isBefore(fresh)).toList();
      if (recent.length < 2) continue;
      final gap = recent.last.price - recent.first.price;
      if (gap <= 0 || gap <= widest) continue;

      widest = gap;
      final shown = recent.length <= 3 ? recent : recent.sublist(0, 3);
      best = _Row(
        kind: '거래처',
        title: '${t.name}, 거래처마다 가격이 달라요',
        mid: '${shown.map((b) => '${b.vendor} ${CostCalc.won(b.price)}')
            .join(' / ')} (최근 4주)',
        linkLabel: '구매한 꽃값 추이 보기',
        onLink: () => _open(const PriceDsScreen()),
      );
    }
    return best;
  }

  /// ⑤ 부자재 카드 — 비중이 지난달보다 5%p 넘게 늘었을 때만. (#212)
  _Row? _supplyRow(List<ReceiptModel> rs, DateTime month) {
    final prev = DateTime(month.year, month.month - 1);

    // 분류는 `MonthlyInsight.groupOf()` 를 **그대로 쓴다.** 홈 품목 비중과
    // 같은 기준이라 두 화면의 비중이 어긋나지 않는다.
    double supplyOf(DateTime m) => _sum(rs, m, onlySupply: true);
    double allOf(DateTime m) => _sum(rs, m, onlySupply: false);

    final curAll = allOf(month);
    final prevAll = allOf(prev);
    if (curAll <= 0 || prevAll <= 0) return null;

    final curSupply = supplyOf(month);
    final prevSupply = supplyOf(prev);
    final curShare = curSupply / curAll;
    final prevShare = prevSupply / prevAll;
    if (curShare - prevShare <= 0.05) return null;

    final more = curSupply - prevSupply;
    if (more <= 0) return null;

    return _Row(
      kind: '지출',
      title: '부자재가 늘었어요',
      big: '부자재에 ${fnMoneyShort(more)} 더 썼어요',
      rise: true,
      sub: '비중 ${(prevShare * 100).round()}% → '
          '${(curShare * 100).round()}%',
      body: '롤 단위 부자재는 남은 재고를 확인해 보세요.',
      linkLabel: '품목 분석 보기',
      onLink: () => _open(const ItemSpendDsScreen()),
    );
  }

  /// 한 달 매입액. [onlySupply] 면 부자재만.
  static double _sum(List<ReceiptModel> rs, DateTime m,
      {required bool onlySupply}) {
    var total = 0.0;
    for (final r in rs) {
      if (r.date.year != m.year || r.date.month != m.month) continue;
      for (final it in r.items) {
        if (it.name.trim().isEmpty) continue;
        final amount = it.unitPrice * it.quantity;
        if (amount <= 0) continue;
        if (onlySupply &&
            MonthlyInsight.groupOf(it.name) != ItemGroup.supply) {
          continue;
        }
        total += amount;
      }
    }
    return total;
  }

  /// ② 지출 카드 — 이미 센 지출 카드를 **금액 중심**으로 다시 적는다. (#212)
  _Row? _spendRow(MonthlyInsightReport report) {
    for (final c in report.cards) {
      if (c.kind != InsightKind.spending) continue;
      if (c.ratio == 0) continue;
      // 평소 금액 = 이번 달 매입 ÷ (1 + 늘어난 비율). 같은 수치를 되돈 것이다.
      final base = report.monthTotal / (1 + c.ratio);
      final diff = report.monthTotal - base;
      // 퍼센트는 `fnDelta` 가 적어 준 괄호만 떼어 쓴다. (#200)
      final pct =
          RegExp(r'\([^)]*\)').firstMatch(fnDelta(diff, base))?.group(0);
      return _Row(
        kind: '지출',
        title: c.title,
        big: '평소보다 ${fnMoneyShort(diff.abs())} '
            '${diff >= 0 ? '더 썼어요' : '덜 썼어요'}',
        rise: diff >= 0,
        tail: pct,
        sub: c.fromTo,
        linkLabel: '지출 추이 보기',
        onLink: () => _open(const TrendDsScreen()),
      );
    }
    return null;
  }

  /// 첫 달 리포트의 비중·품목 카드는 이미 있는 것을 그대로 옮긴다.
  List<_Row> _keptRows(MonthlyInsightReport report) => [
        for (final c in report.cards)
          if (c.kind == InsightKind.mix || c.kind == InsightKind.top)
            _Row(
              kind: c.badge,
              title: c.title,
              big: c.lines.isEmpty ? c.big : null,
              sub: c.lines.isEmpty ? c.fromTo : null,
              lines: c.lines,
              body: c.body,
            ),
      ];

  List<_Row> _rows(MonthlyInsightReport report) {
    final rs = _receipts();
    final month = report.month;
    final out = <_Row>[..._priceRows(rs, month)];
    final spend = _spendRow(report);
    if (spend != null) out.add(spend);
    final supply = _supplyRow(rs, month);
    if (supply != null) out.add(supply);
    final vendor = _vendorRow(rs);
    if (vendor != null) out.add(vendor);
    out.addAll(_keptRows(report));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final report = _build();
    final rows = report == null ? const <_Row>[] : _rows(report);
    final shown =
        rows.where((r) => _filter == null || r.kind == _filter).toList();

    return FnShell(
      navTitle: '월별 인사이트',
      bg: FnDs.bg,
      onBack: () => Navigator.of(context).pop(),
      child: ColoredBox(
        color: FnDs.bg,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
              FnDs.pagePad, 14, FnDs.pagePad, FnDs.gapXl),
          children: [
            if (report == null) ...[
              // 영수증이 한 장도 없다. 무엇을 하면 되는지 알려 준다.
              const _InsightEmpty(text: MonthlyInsightReport.noReceiptNote),
              const SizedBox(height: FnDs.gapM),
              FnPrimaryButton(label: '영수증 스캔하기', onTap: _goScan),
            ] else ...[
              _InsightHeadCard(report: report, found: rows.length),
              if (rows.isNotEmpty) ...[
                const SizedBox(height: FnDs.gapM),
                _InsightChips(
                  rows: rows,
                  selected: _filter,
                  onTap: (k) => setState(() => _filter = k),
                ),
                for (final r in shown) ...[
                  const SizedBox(height: FnDs.gapM),
                  _InsightCardView(row: r),
                ],
              ] else ...[
                const SizedBox(height: FnDs.gapM),
                const _InsightEmpty(
                  text: '이번 달은 살펴볼 항목이 없어요. 잘 관리하고 계세요!',
                ),
              ],
              // 🔴 #212 아직 자료가 적어 카드가 얼마 없을 때만 알려 드린다.
              if (rows.length <= 2) ...[
                const SizedBox(height: FnDs.gapM),
                Text(
                  '영수증이 쌓이면 분석이 늘어나요 · 지금 ${report.receiptCount}매',
                  style: FnDs.tsSub,
                ),
              ],
            ],
            const SizedBox(height: FnDs.gapM),
            const Text(
              '내 영수증 데이터를 기반으로 계산해요',
              style: FnDs.tsSub,
            ),
          ],
        ),
      ),
    );
  }
}

/// 인사이트 한 장에 들어가는 값. (#212)
@immutable
class _Row {
  const _Row({
    required this.kind,
    required this.title,
    this.big,
    this.tail,
    this.mid,
    this.sub,
    this.body,
    this.lines = const [],
    this.rise = false,
    this.linkLabel,
    this.onLink,
    this.weight = 0,
  });

  /// 알약에 쓰는 묶음 이름. `단가` · `지출` · `거래처` …
  final String kind;

  final String title;

  /// 왼쪽 큰 글자.
  final String? big;

  /// 큰 글자 뒤에 붙는 작은 글자. 지출 카드의 `(+21.0%)`.
  final String? tail;

  /// 큰 글자 대신 쓰는 가운데 줄. 거래처 카드가 쓴다.
  final String? mid;

  /// 오른쪽(또는 아래) 작은 글자.
  final String? sub;

  final String? body;

  /// 여러 줄로 보여 줄 때. (많이 산 품목)
  final List<String> lines;

  /// 오른 것을 알리는 카드인가. 글자를 코랄로 쓴다.
  final bool rise;

  final String? linkLabel;
  final VoidCallback? onLink;

  /// 고를 때 쓰는 크기. 큰 것부터 보여 준다.
  final double weight;
}

/// 맨 위 코랄 카드 — 이 달에 무엇을 찾았는지 한눈에.
class _InsightHeadCard extends StatelessWidget {
  const _InsightHeadCard({required this.report, required this.found});

  final MonthlyInsightReport report;

  /// 찾은 카드 수.
  final int found;

  static const _dim = TextStyle(
    fontFamily: FnDs.font,
    fontSize: FnDs.fontXs,
    color: Color(0xCCFFFFFF),
  );

  @override
  Widget build(BuildContext context) {
    final first = report.isFirstMonth;

    // 🔴 #212 '절감 여지' 를 뺐다. 아껴질 돈을 미리 말하면 그만큼
    //    안 아껴졌을 때 거짓이 된다. 대신 **이미 센 숫자**만 적는다.
    final big = '이번 달 매입 ${fnMoneyShort(report.monthTotal)} · '
        '영수증 ${report.receiptCount}매';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(FnDs.cardPad),
      decoration: BoxDecoration(
        color: FnDs.coral,
        borderRadius: BorderRadius.circular(FnDs.cardRadius),
        boxShadow: FnDs.cardShadow,
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0x33FFFFFF),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              report.headTitle,
              style: const TextStyle(
                fontFamily: FnDs.font,
                fontSize: FnDs.fontXs,
                fontWeight: FontWeight.w700,
                color: FnDs.onCoral,
              ),
            ),
          ),
          const SizedBox(height: FnDs.gapS),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              big,
              textAlign: TextAlign.center,
              maxLines: 1,
              style: const TextStyle(
                fontFamily: FnDs.font,
                fontSize: FnDs.fontXl,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: FnDs.onCoral,
              ),
            ),
          ),
          const SizedBox(height: FnDs.gapXs),
          Text('살펴볼 항목 $found건',
              textAlign: TextAlign.center, style: _dim),
          // 무엇과 견준 숫자인지 적어 둔다. 안 적으면 어디서 온 값인지 모른다.
          if (!first) ...[
            const SizedBox(height: FnDs.gap2xs),
            Text(report.compareNote, textAlign: TextAlign.center, style: _dim),
          ] else if (report.periodNote != null) ...[
            const SizedBox(height: FnDs.gap2xs),
            Text(report.periodNote!, textAlign: TextAlign.center, style: _dim),
          ],
        ],
      ),
    );
  }
}

/// 전체 / 단가 / 지출 / 거래처 … 알약. **카드가 있는 묶음만** 보인다.
class _InsightChips extends StatelessWidget {
  const _InsightChips({
    required this.rows,
    required this.selected,
    required this.onTap,
  });

  final List<_Row> rows;
  final String? selected;
  final ValueChanged<String?> onTap;

  /// 보여 줄 차례. 부자재 카드는 `지출` 에 들어간다.
  static const _order = ['단가', '지출', '거래처', '비중', '품목'];

  @override
  Widget build(BuildContext context) {
    int countOf(String k) => rows.where((e) => e.kind == k).length;

    final chips = <(String, String?)>[
      ('전체 ${rows.length}', null),
      for (final k in _order)
        if (countOf(k) > 0) ('$k ${countOf(k)}', k),
    ];

    return SizedBox(
      height: 34,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: chips.length,
        separatorBuilder: (_, __) => const SizedBox(width: FnDs.gapXs),
        itemBuilder: (_, i) => FnPill(
          label: chips[i].$1,
          selected: selected == chips[i].$2,
          onTap: () => onTap(chips[i].$2),
        ),
      ),
    );
  }
}

/// 인사이트 한 장.
class _InsightCardView extends StatelessWidget {
  const _InsightCardView({required this.row});

  final _Row row;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(FnDs.cardPad),
      decoration: FnDs.cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: FnDs.coralFaint,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                row.kind,
                style: const TextStyle(
                  fontFamily: FnDs.font,
                  fontSize: FnDs.fontXs,
                  fontWeight: FontWeight.w700,
                  color: FnDs.coral,
                ),
              ),
            ),
          ),
          const SizedBox(height: FnDs.gapXs),
          Text(row.title, style: FnDs.tsSection),
          const SizedBox(height: FnDs.gapS),
          // 여러 줄짜리(많이 산 품목)는 큰 숫자 대신 줄을 늘어놓는다.
          if (row.lines.isNotEmpty)
            for (var i = 0; i < row.lines.length; i++) ...[
              if (i > 0) const SizedBox(height: FnDs.gapXs),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${i + 1}',
                    style: const TextStyle(
                      fontFamily: FnDs.font,
                      fontSize: FnDs.fontS,
                      fontWeight: FontWeight.w800,
                      color: FnDs.coral,
                    ),
                  ),
                  const SizedBox(width: FnDs.gapXs),
                  Expanded(
                    child: Text(
                      row.lines[i],
                      style: const TextStyle(
                        fontFamily: FnDs.font,
                        fontSize: FnDs.fontS,
                        fontWeight: FontWeight.w700,
                        color: FnDs.title,
                      ),
                    ),
                  ),
                ],
              ),
            ]
          else if (row.mid != null)
            // 거래처 카드 — 값을 나란히 적는다.
            Text(
              row.mid!,
              style: const TextStyle(
                fontFamily: FnDs.font,
                fontSize: FnDs.fontM,
                height: 1.5,
                fontWeight: FontWeight.w700,
                color: FnDs.title,
              ),
            )
          else if (row.big != null) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Flexible(
                  child: Text(
                    row.big!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: FnDs.font,
                      fontSize: FnDs.fontXl,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                      color: row.rise ? FnDs.coral : FnDs.title,
                    ),
                  ),
                ),
                if (row.tail != null) ...[
                  const SizedBox(width: 6),
                  Text(
                    row.tail!,
                    style: FnDs.tsSub,
                  ),
                ],
              ],
            ),
            if (row.sub != null) ...[
              const SizedBox(height: FnDs.gap2xs),
              Text(row.sub!, style: FnDs.tsSub),
            ],
          ],
          if (row.body != null) ...[
            const SizedBox(height: FnDs.gapS),
            Text(
              row.body!,
              style: const TextStyle(
                fontFamily: FnDs.font,
                fontSize: FnDs.fontS,
                height: 1.5,
                color: FnDs.body,
              ),
            ),
          ],
          // 갈 화면이 있는 카드에만 바로가기 줄을 그린다.
          if (row.onLink != null && row.linkLabel != null) ...[
            const SizedBox(height: FnDs.gapS),
            const Divider(height: 1, thickness: 1, color: FnDs.hair),
            const SizedBox(height: FnDs.gapS),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: row.onLink,
              child: Row(
                children: [
                  Text(
                    row.linkLabel!,
                    style: const TextStyle(
                      fontFamily: FnDs.font,
                      fontSize: FnDs.fontS,
                      fontWeight: FontWeight.w700,
                      color: FnDs.coral,
                    ),
                  ),
                  const SizedBox(width: 2),
                  const Icon(Icons.chevron_right_rounded,
                      size: 18, color: FnDs.coral),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 보여줄 게 없을 때.
class _InsightEmpty extends StatelessWidget {
  const _InsightEmpty({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding:
          const EdgeInsets.symmetric(horizontal: FnDs.cardPad, vertical: 32),
      decoration: FnDs.cardDeco(),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontFamily: FnDs.font,
          fontSize: FnDs.fontS,
          height: 1.5,
          color: FnDs.sub,
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════
// compare — 단가 비교
// ═══════════════════════════════════════════════════════════════════════
/// ```js
/// rows = [{대한꽃도매,8000},{그린플러스,8700},{미림화훼,8300}]; min = 8000
/// Shell(navTitle: compareItem + ' 단가 비교', onBack → insights)
///   div p16 column gap:10
///     rows.map → Card bordered  space-between
///       span 업체명 / span 700 (최저가면 green-50 + ' · 최저가')
///     Card background blue-95   div 13 blue-50  '동일 품목의 거래처별 단가차를 협상 근거로 활용해보세요.'
/// ```
class CompareDsScreen extends StatelessWidget {
  const CompareDsScreen({super.key, this.item = '거베라'});
  final String item;

  static const _rows = [
    (vendor: '대한꽃도매', price: 8000.0),
    (vendor: '그린플러스', price: 8700.0),
    (vendor: '미림화훼', price: 8300.0),
  ];

  @override
  Widget build(BuildContext context) {
    final min = _rows.map((r) => r.price).reduce((a, b) => a < b ? a : b);

    return FnShell(
      navTitle: '$item 단가 비교',
      onBack: () => Navigator.of(context).pop(),
      child: FnColumn(
        gap: 10,
        children: [
          ..._rows.map(
            (r) => FnCard(
              bordered: true,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(r.vendor, style: _t14),
                  Text(
                    FnDemo.won(r.price) + (r.price == min ? ' · 최저가' : ''),
                    style: _t14.copyWith(
                      fontWeight: FontWeight.w700,
                      color: r.price == min
                          ? FnColors.leaf50
                          : FnColors.labelNormal,
                    ),
                  ),
                ],
              ),
            ),
          ),
          FnCard(
            color: FnColors.rose95, // blue-95
            child: Text(
              '동일 품목의 거래처별 단가차를 협상 근거로 활용해보세요.',
              style: _t13.copyWith(color: FnColors.primaryNormal, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════
// guide — 스마트 사입 가이드 (+ season / cost / budget)
// ═══════════════════════════════════════════════════════════════════════
/// ```js
/// menu = [
///  {guide-season,'① 시즌 매입 비교','지난 시즌 및 전년 동월 대비 사입 지출 금액을 비교해요.'},
///  {guide-cost,  '② 원가 계산기','꽃 조합·수량으로 레시피 원가를 산출하고, 목표 마진율에 맞는 판매가를 계산해요.'},
///  {guide-budget,'③ 예산 검토','다음 사입에 필요한 꽃 리스트를 입력하면, 최근 시세로 예상 구매 예산을 검토해요.'},
/// ]
/// Card bordered onClick: [title 15/700] [ChevronRight 16 label-assistive]
///                        desc 13 label-alternative mt6 lh1.5
/// ```
class GuideDsScreen extends StatelessWidget {
  const GuideDsScreen({super.key});

  /// 예산 검토의 '이번 사입 한도' 처음 값.
  ///
  /// 🔴 #217 **허브와 예산 검토는 이 값을 더 쓰지 않는다.** 정한 적도
  ///    없는 한도로 "한도까지 13만 원 남았어요" 라고 적으면 거짓말이 된다.
  ///    지우지 않고 남겨 둔 이유는 다른 화면이 부를 수 있어서다.
  static const double defaultBudgetCap = 400000;

  @override
  Widget build(BuildContext context) {
    // 저장소를 아직 안 읽었으면 읽는다. 두 번 불러도 한 번만 돈다.
    unawaited(FnBudgetCapStore.instance.ensureLoaded());
    // 사입 리스트나 한도가 바뀌면 허브도 따라 바뀐다.
    return AnimatedBuilder(
      animation: Listenable.merge([
        PurchaseListService.instance,
        FnBudgetCapStore.instance,
      ]),
      builder: (context, _) => _body(context, _GuideData.build()),
    );
  }

  Widget _body(BuildContext context, _GuideData d) {
    // 🔴 #217 메뉴를 세 묶음으로 나눴다. 순서는 사장님이 정하셨다.
    final groups = <(String, List<_GuideRow>)>[
      (
        '사입 준비하기',
        const [
          _GuideRow(
            icon: Icons.edit_outlined,
            title: '사입 메모장',
            question: '어떤 꽃으로 제작할지 적어보고 그려볼까?',
            page: 'memo',
          ),
          _GuideRow(
            icon: Icons.checklist_rounded,
            title: '사입 리스트',
            question: '이번엔 뭘 사야 하지?',
            page: 'saved',
          ),
          _GuideRow(
            icon: Icons.account_balance_wallet_outlined,
            title: '예산 검토',
            question: '이번 사입, 예산 안에 들어올까?',
            page: 'budget',
          ),
        ]
      ),
      (
        '내 매입 돌아보기',
        const [
          // 🔴 꽃값 추이와 시즌 비교가 둘 다 꺾은선이라 분간이 안 됐다.
          //    꽃값은 꽃, 시즌은 달력으로 가른다(#216).
          _GuideRow(
            icon: Icons.local_florist_outlined,
            title: '구매한 꽃값 추이',
            question: '지난번보다 비싸게 샀을까?',
            page: 'price',
          ),
          _GuideRow(
            icon: Icons.calendar_month_outlined,
            title: '시즌 매입 비교',
            question: '작년 이맘때보다 많이 샀을까?',
            page: 'season',
          ),
        ]
      ),
      (
        '판매가 정하기',
        const [
          _GuideRow(
            icon: Icons.calculate_outlined,
            title: '원가 계산기',
            question: '이 상품, 얼마에 팔아야 남을까?',
            page: 'cost',
          ),
        ]
      ),
    ];

    return FnShell(
      navTitle: '스마트 사입 가이드',
      bg: FnDs.bg,
      onBack: () => Navigator.of(context).pop(),
      child: ColoredBox(
        color: FnDs.bg,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
              FnDs.pagePad, 18, FnDs.pagePad, FnDs.gapXl),
          children: [
            _GuideBudgetCard(
              data: d,
              // 🔴 카드를 누르면 예산 검토로. 한도 글자만 따로 눌러
              //    바로 고칠 수 있다 — 내용을 다 고칠 필요가 없다(#217).
              onTap: () => _open(context, 'budget'),
              onEditCap: () => unawaited(fnEditBudgetCap(context)),
            ),
            const SizedBox(height: FnDs.gapM),
            for (final g in groups) ...[
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Text(g.$1, style: FnDs.tsSub),
              ),
              _GuideGroupCard(
                rows: g.$2,
                onTap: (p) => _open(context, p),
              ),
              const SizedBox(height: FnDs.gapM),
            ],
            const Text(
              '내 영수증의 매입 단가를 기준으로 계산해요.\n'
              '저장하면 다음 사입에 이어서 쓸 수 있어요.',
              style: FnDs.tsSub,
            ),
          ],
        ),
      ),
    );
  }

  /// 게스트에게 잠긴 메뉴인가. 잠겼으면 **기능 한 줄 설명**을 준다. (#192)
  ///
  /// 🔴 가이드 화면 자체는 게스트도 들어와 **내용을 본다.** 사장님 지시 —
  ///    "들어가 내용은 볼 수 있게, 안에 있는 기능 버튼을 누르면 가입 시트".
  ///    목록과 설명을 보셔야 이 앱이 무엇을 해 주는지 알 수 있다.
  static String? _guestLockLine(String page) => switch (page) {
        'price' => '품목마다 내가 산 꽃값이 오르내린 흐름을 보여 드려요',
        'season' => '작년 이맘때와 올해 매입을 나란히 비교해 드려요',
        'cost' => '매입가에 마진을 얹은 판매가를 바로 계산해 드려요',
        'budget' => '정한 예산 안에서 뭘 얼마나 살지 같이 맞춰 드려요',
        'saved' => '사입 리스트를 저장해 두고 시장에서 체크하며 쓸 수 있어요',
        'memo' => '사입 메모와 부케 스케치를 함께 기록할 수 있어요',
        _ => null,
      };

  /// 🔴 아직 없는 화면은 넘어가지 않고 안내만 띄운다.
  ///    빈 화면으로 보내면 사장님이 "고장났나" 하게 된다.
  void _open(BuildContext context, String page, {String? openId}) {
    // 🔴 **게스트일 때만** 갈라진다. 회원은 아래로 그대로 내려가 예전과
    //    똑같이 화면이 열린다.
    if (GuestService.instance.isGuest) {
      final line = _guestLockLine(page);
      if (line != null) {
        unawaited(showFnSignUpSheet(context, feature: line));
        return;
      }
    }

    final screen = switch (page) {
      // 🔴 #209 구매한 꽃값 추이.
      'price' => const PriceDsScreen(),
      'season' => const GuideSeasonDsScreen(),
      'cost' => const GuideCostDsScreen(),
      'budget' => const GuideBudgetDsScreen(),
      // 🔴 #185 에서 사입 메모장을 만들었다. 어느 리스트에 적을지는
      //    화면이 스스로 고른다(가장 최근 준비/사입 중 → 없으면 새로).
      'memo' => const PurchaseMemoDsScreen(),
      // 🔴 #187 에서 저장된 사입 리스트 화면을 만들었다.
      'saved' => SavedListsDsScreen(openId: openId),
      _ => null,
    };
    if (screen == null) {
      showFnToast(context, '곧 준비해서 알려드릴게요.');
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }
}

/// 이번 사입 한도. **사입 리스트와 따로** 둔다. (#217)
///
/// 🔴 왜 따로 두나 — 전에는 한도가 사입 리스트 안에 들어 있었다.
///    그래서 한도 하나 바꾸려고 리스트를 열어 내용을 다 고쳐야 했고,
///    리스트가 아직 없으면 한도를 적을 자리조차 없었다.
///
/// 🔴 **계정마다 따로** 둔다 — `fn_budget_cap_v1_<uid>`.
///    허브와 예산 검토가 이 한 값을 같이 본다.
class FnBudgetCapStore extends ChangeNotifier {
  FnBudgetCapStore._();
  static final FnBudgetCapStore instance = FnBudgetCapStore._();

  static const String _k = 'fn_budget_cap_v1';

  double _cap = 0;
  bool _ready = false;
  bool _loading = false;

  /// 적어 두신 한도. **정한 적이 없으면 0.**
  double get cap => _cap;

  bool get hasCap => _cap > 0;
  bool get isReady => _ready;

  static String get _who {
    try {
      final uid = AuthService.instance.currentUser?.uid;
      return (uid == null || uid.isEmpty) ? 'guest' : uid;
    } catch (_) {
      return 'guest';
    }
  }

  String get _key => '${_k}_$_who';

  /// 아직 안 읽었으면 읽는다. 여러 번 불러도 한 번만 돈다.
  Future<void> ensureLoaded() async {
    if (_ready || _loading) return;
    _loading = true;
    try {
      final p = await SharedPreferences.getInstance();
      _cap = p.getDouble(_key) ?? 0;
    } catch (_) {
      // 저장소를 못 열어도 화면은 그대로 뜬다. 한도만 비어 보인다.
    }
    _ready = true;
    _loading = false;
    notifyListeners();
  }

  /// 한도를 바꾼다. 0 이하면 '한도 없음'.
  Future<void> save(double v) async {
    _cap = v <= 0 ? 0 : v;
    _ready = true;
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      if (_cap <= 0) {
        await p.remove(_key);
      } else {
        await p.setDouble(_key, _cap);
      }
    } catch (_) {}
  }
}

/// 한도를 고치는 작은 창. 아래에서 올라온다. (#217)
///
/// 🔴 만 원 단위로 여쭙는다. `500000` 을 치는 것보다 `50` 이 쉽다.
///    비우고 저장하면 한도 없음이 된다 — 지우는 버튼을 따로 두지 않았다.
Future<void> fnEditBudgetCap(BuildContext context) async {
  final store = FnBudgetCapStore.instance;
  await store.ensureLoaded();
  if (!context.mounted) return;

  final man = store.cap > 0 ? (store.cap / 10000) : 0.0;
  final ctrl = TextEditingController(
    text: man <= 0
        ? ''
        : (man == man.roundToDouble()
            ? man.round().toString()
            : man.toString()),
  );

  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: FnDs.card,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetCtx) => Padding(
      padding: EdgeInsets.fromLTRB(
        FnDs.pagePad,
        FnDs.gapM,
        FnDs.pagePad,
        FnDs.gapM + MediaQuery.viewInsetsOf(sheetCtx).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('이번 사입 한도', style: FnDs.tsSection),
          const SizedBox(height: FnDs.gapM),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: FnDs.inputH,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: FnDs.inputPadH),
                    decoration: BoxDecoration(
                      color: FnDs.card,
                      borderRadius: BorderRadius.circular(FnDs.inputRadius),
                      border: Border.all(
                          color: FnDs.line, width: FnDs.inputBorderW),
                    ),
                    child: Center(
                      child: TextField(
                        controller: ctrl,
                        autofocus: true,
                        maxLines: 1,
                        textAlign: TextAlign.right,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: false),
                        inputFormatters: <TextInputFormatter>[
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        cursorColor: FnDs.coral,
                        style: const TextStyle(
                          fontFamily: FnDs.font,
                          fontSize: FnDs.inputFont,
                          fontWeight: FontWeight.w700,
                          color: FnDs.title,
                        ),
                        decoration: const InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                          hintText: '50',
                          hintStyle: TextStyle(
                            fontFamily: FnDs.font,
                            fontSize: FnDs.inputFont,
                            color: FnDs.inputHint,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: FnDs.gapXs),
              const Text(
                '만 원',
                style: TextStyle(
                  fontFamily: FnDs.font,
                  fontSize: FnDs.fontM,
                  fontWeight: FontWeight.w700,
                  color: FnDs.title,
                ),
              ),
            ],
          ),
          const SizedBox(height: FnDs.gapXs),
          const Text('비우고 저장하면 한도를 쓰지 않아요.', style: FnDs.tsSub),
          const SizedBox(height: FnDs.gapM),
          FnPrimaryButton(
            label: '저장',
            onTap: () => Navigator.of(sheetCtx).pop(),
          ),
        ],
      ),
    ),
  );

  final v = fnNum(ctrl.text);
  ctrl.dispose();
  await store.save(v * 10000);
}

/// 허브가 보여 줄 값들. **이미 저장된 것만 읽는다.** (#202 · #216 · #217)
///
/// 🔴 요약 줄을 모두 뺐다(#217). 여섯 장에 금액·품목 수·☐ 장미가
///    늘어서면 무엇을 눌러야 할지 더 헷갈린다. 숫자는 맨 위 카드 한 장에만.
@immutable
class _GuideData {
  const _GuideData({required this.next, required this.cap});

  const _GuideData.empty()
      : next = null,
        cap = 0;

  /// 오늘 이후 가장 가까운, 아직 안 끝난 사입 리스트.
  final PurchaseList? next;

  /// 적어 두신 이번 사입 한도. **정한 적이 없으면 0.**
  ///
  /// 🔴 0 일 때 400,000 을 대신 끼워 넣지 않는다(#216 · #217).
  ///    정하신 적도 없는 한도로 "한도까지 13만 원 남았어요" 라고 적으면
  ///    거짓말이 된다. 그때는 막대 대신 '한도 정하기 ›' 를 보여 드린다.
  final double cap;

  bool get hasNext => next != null;

  /// 한도를 적어 두셨는가.
  bool get hasCap => cap > 0;

  double get planned => next?.plannedTotal ?? 0;

  /// 품목 수.
  int get count => next?.items.length ?? 0;

  /// 막대 채움 0~1.
  double get ratio =>
      cap <= 0 ? 0 : (planned / cap).clamp(0.0, 1.0).toDouble();

  /// 한도까지 남은 돈. 음수면 넘긴 것.
  double get left => cap - planned;

  /// 한도를 넘겼는가.
  bool get over => hasCap && planned > cap;

  static _GuideData build() {
    // 🔴 게스트는 허브 모양만 본다. 숫자는 전부 "기록 없음". (#202)
    if (GuestService.instance.isGuest) return const _GuideData.empty();

    final saved = PurchaseListService.instance.saved;

    // ── 다가오는 사입: 오늘 0시 이후, 아직 안 끝난 것 중 가장 가까운 날 ──
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    PurchaseList? next;
    for (final e in saved) {
      if (e.status == PurchaseStatus.done) continue;
      if (e.date.isBefore(today)) continue;
      if (next == null || e.date.isBefore(next.date)) next = e;
    }

    // 🔴 한도는 **사입 리스트와 따로** 둔 한 곳에서만 읽는다(#217).
    //    예산 검토 화면도 같은 값을 본다.
    return _GuideData(next: next, cap: FnBudgetCapStore.instance.cap);
  }
}

/// 가이드 목록 한 줄에 들어가는 값. (#217 두 줄)
@immutable
class _GuideRow {
  const _GuideRow({
    required this.icon,
    required this.title,
    required this.question,
    required this.page,
  });

  final IconData icon;

  /// 메뉴 이름. 굵게. (`사입 리스트`)
  final String title;

  /// 사장님이 속으로 하실 질문. 작게 회색.
  final String question;

  final String page;
}

/// 채움 막대 한 줄. (#218 다시 만듦)
///
/// 🔴 **왜 안 보였나** — 전에는 `SizedBox(height: 8)` 안에 `Row` +
///    `Expanded` 로 비율을 나눴다. 그런데 이 막대가 들어가는 곳은
///    `crossAxisAlignment: CrossAxisAlignment.start` 인 `Column` 이다.
///    그런 `Column` 은 자식에게 **폭을 정해 주지 않는다**(느슨한 제약).
///    `SizedBox` 는 높이만 붙들고 폭은 자식에게 묻는데, `Row` 는
///    `Expanded` 뿐이라 \"내가 원하는 폭\" 이 0 이다. → 폭 0 으로 접혀
///    자리만 비워 둔 채 아무것도 안 그려졌다.
///
/// 🔴 그래서 `width: double.infinity` 로 **폭을 먼저 못 박고**,
///    채움은 `FractionallySizedBox` 로 그 폭의 비율만큼 깐다. 이러면
///    부모가 폭을 알려 주든 말든 카드 안쪽 전체 폭으로 그려진다.
class _GuideFillBar extends StatelessWidget {
  const _GuideFillBar({required this.ratio, this.color = FnDs.coral});

  /// 0~1. 넘겨 받기 전에 이미 잘라서 준다.
  final double ratio;

  /// 채움 색. 한도를 넘었으면 진한 코랄.
  final Color color;

  @override
  Widget build(BuildContext context) {
    final f = ratio.isNaN ? 0.0 : ratio.clamp(0.0, 1.0).toDouble();
    return SizedBox(
      width: double.infinity,
      height: 8,
      child: Stack(
        children: [
          // 바탕 — 카드 안쪽 전체 폭.
          Container(
            decoration: BoxDecoration(
              color: FnDs.coralFaint,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          // 채움 — 왼쪽부터 비율만큼.
          FractionallySizedBox(
            widthFactor: f,
            alignment: Alignment.centerLeft,
            child: Container(
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 옛 이름. 예산 검토 화면이 아직 이 이름으로 부른다. (#218)
Widget _guideBar(double ratio, double h, {Color color = FnDs.coral}) =>
    _GuideFillBar(ratio: ratio, color: color);

/// 한도 알약. **눌러서 바꿀 수 있다**는 것을 눈에 띄게 한다. (#218)
///
/// 🔴 전에는 그냥 회색 글자(`이번 사입 한도 50만 원`)였다. 눌러도
///    되는지 알 길이 없어서 사장님이 리스트를 열어 고치셨다.
class _GuideCapPill extends StatelessWidget {
  const _GuideCapPill({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      // 누르는 자리는 알약보다 넉넉하게. 작은 알약은 손가락이 빗나간다.
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 32),
        child: Center(
          widthFactor: 1,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: FnDs.card,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: FnDs.coral, width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontFamily: FnDs.font,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: FnDs.coral,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.edit_outlined, size: 13, color: FnDs.coral),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 맨 위 "이번 사입 준비" 카드. (#216 막대 · #217 한도 · #218 알약)
///
/// ```
///   이번 사입 준비
///   예상 예산
///   24만 원
///   8개 품목                      ( 한도 50만 원 ✎ )
///   ▇▇▇▇▇░░░░░
///   한도까지 26만 원 남았어요
/// ```
class _GuideBudgetCard extends StatelessWidget {
  const _GuideBudgetCard({
    required this.data,
    required this.onTap,
    required this.onEditCap,
  });

  final _GuideData data;
  final VoidCallback onTap;

  /// 한도 알약을 눌렀을 때. 지금 쓰던 입력 창이 그대로 열린다.
  final VoidCallback onEditCap;

  @override
  Widget build(BuildContext context) {
    final d = data;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(FnDs.cardPad),
        decoration: FnDs.cardDeco(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: d.hasNext ? _filled(d) : _blank(),
        ),
      ),
    );
  }

  /// 한도 알약 하나. 적어 두신 적이 없으면 '한도 정하기'.
  Widget _pill(_GuideData d) => _GuideCapPill(
        label: d.hasCap ? '한도 ${fnMoneyShort(d.cap)}' : '한도 정하기',
        onTap: onEditCap,
      );

  /// 다가오는 사입이 없을 때. 🔴 0원을 적지 않는다.
  List<Widget> _blank() => [
        const Text('이번 사입 준비', style: FnDs.tsSection),
        const SizedBox(height: FnDs.gapXs),
        const Text(
          '이번 사입 리스트를 만들어볼까요?',
          style: TextStyle(
            fontFamily: FnDs.font,
            fontSize: FnDs.fontM,
            fontWeight: FontWeight.w700,
            color: FnDs.coral,
          ),
        ),
        const SizedBox(height: FnDs.gap2xs),
        const Text('살 꽃과 예산을 적어 두면 여기에서 바로 볼 수 있어요.',
            style: FnDs.tsSub),
        const SizedBox(height: FnDs.gapXs),
        _pill(data),
      ];

  List<Widget> _filled(_GuideData d) {
    return [
      const Text('이번 사입 준비', style: FnDs.tsSection),
      const SizedBox(height: FnDs.gapS),
      const Text('예상 예산', style: FnDs.tsSub),
      const SizedBox(height: FnDs.gap2xs),
      Text(
        fnMoneyShort(d.planned),
        style: const TextStyle(
          fontFamily: FnDs.font,
          fontSize: FnDs.font2xl,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
          color: FnDs.coral,
        ),
      ),
      const SizedBox(height: FnDs.gapS),
      // ④ 왼쪽 품목 수 · 오른쪽 한도 알약
      Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(child: Text('${d.count}개 품목', style: FnDs.tsSub)),
          _pill(d),
        ],
      ),
      // 🔴 ⑤ 한도가 있으면 **늘** 막대를 그린다. 한도 알약과 막대가
      //    같은 값을 보게 해야 눈으로 바로 맞춰 보신다. 한도가 없으면
      //    0 으로 나눌 수 없으니 막대와 남은 돈 줄을 함께 접는다.
      if (d.hasCap) ...[
        const SizedBox(height: 10),
        _GuideFillBar(
          ratio: d.ratio,
          color: d.over ? FnDs.negative : FnDs.coral,
        ),
        const SizedBox(height: 10),
        // ⑥ 남은 돈 / 넘긴 돈
        Text.rich(
          TextSpan(
            style: const TextStyle(
              fontFamily: FnDs.font,
              fontSize: FnDs.fontS,
              fontWeight: FontWeight.w600,
              color: FnDs.title,
            ),
            children: [
              TextSpan(text: d.over ? '한도보다 ' : '한도까지 '),
              TextSpan(
                text: fnMoneyShort(d.left.abs()),
                style: TextStyle(color: d.over ? FnDs.negative : FnDs.coral),
              ),
              TextSpan(text: d.over ? ' 많아요' : ' 남았어요'),
            ],
          ),
        ),
      ],
    ];
  }
}

/// 한 묶음을 담는 흰 카드. 줄 사이에 얇은 선을 넣는다. (#217)
class _GuideGroupCard extends StatelessWidget {
  const _GuideGroupCard({required this.rows, required this.onTap});

  final List<_GuideRow> rows;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: FnDs.cardDeco(),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: FnDs.cardPad),
                child: Divider(height: 1, thickness: 1, color: FnDs.hair),
              ),
            _GuideMenuCard(
              row: rows[i],
              onTap: () => onTap(rows[i].page),
            ),
          ],
        ],
      ),
    );
  }
}

/// 가이드 목록 한 줄. 왼쪽 아이콘 + 이름·질문 + 오른쪽 끝 화살표.
///
/// ```
///   [아이콘]  사입 리스트                        ›
///             이번엔 뭘 사야 하지?
/// ```
///
/// 🔴 줄 전체가 눌린다. 글자만 눌리면 빈 곳을 짚었을 때 아무 일도
///    안 나서 "먹통이네" 하신다. 높이도 64 아래로는 안 내려간다.
class _GuideMenuCard extends StatelessWidget {
  const _GuideMenuCard({required this.row, required this.onTap});

  final _GuideRow row;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: FnDs.cardPad, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: FnDs.coralFaint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(row.icon, size: 20, color: FnDs.coral),
              ),
              const SizedBox(width: FnDs.gapS),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      row.title,
                      style: const TextStyle(
                        fontFamily: FnDs.font,
                        fontSize: FnDs.fontL,
                        fontWeight: FontWeight.w700,
                        color: FnDs.title,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      row.question,
                      style: const TextStyle(
                        fontFamily: FnDs.font,
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        // 🔴 지금보다 조금 진한 회색. 질문이 너무
                        //    흐려서 읽히지 않는다는 말씀이 있었다(#217).
                        color: FnDs.body,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: FnDs.gapXs),
              const Icon(Icons.chevron_right_rounded,
                  size: 18, color: FnDs.chevron),
            ],
          ),
        ),
      ),
    );
  }
}

/// 시즌 매입 비교 — 사장님 시안 1:1.
///
/// ## 배치 (시안 순서)
///
/// ```
///   [←] 시즌 매입 비교
///   기간을 설정하면 올해 매입을 전년 동기 또는
///   올해 월평균과 비교할 수 있어요.
///   ┌ 시작 월 [1월]   종료 월 [7월]              ┐  _SeasonFilterCard
///   └ (전년 동기) (올해 월평균)                   ┘
///   ┌ 선택 기간 매입 / [전년 대비 +7.5%]         ┐  _SeasonTotalCard
///   │ 27,890,000원                               │
///   └ 전년 동기            25,940,000원          ┘
///   ┌ 기간 비교 — 묶음 막대 7쌍                   ┐  _SeasonBarsCard
///   ┌ 품목군별 증감 — 4줄                         ┐  _SeasonItemsCard
///   ┌ 성수기 지도 — 7칸 진하기                    ┐  _SeasonHeatCard
///   ┌ 월별 매입 추이 — 실선/점선                  ┐  _SeasonTrendCard
///   ┌ 2026년 1~7월 / 전년 동기 / 증감             ┐  _SeasonSumCard
///   ┌ 데이터 분석                                 ┐  _SeasonNoteCard
/// ```

// ── 증감 표시 (#200) ─────────────────────────────────────────
//
// 🔴 사장님 지시(2026-12-01) — **금액을 크게, 퍼센트는 옆에 작게.**
//    "+195만 원 (+7.5%)" 꼴이다. 퍼센트만 있으면 얼마가 움직였는지
//    감이 안 오고, 전달이 거의 0원이면 비율이 수천 %로 튄다.
//
// 🔴 나중에 추이 화면(TrendDsScreen)에서도 같은 함수를 쓴다.
//    (이번에는 그 화면을 건드리지 않았다 — 붙일 때 이 함수만 부르면 된다)

/// 돈을 짧게. 1만 원 이상은 **만 원 단위 반올림**, 미만은 원 단위.
///
///   480,000 -> '48만 원'      8,000 -> '8,000원'
String fnMoneyShort(num v) {
  final a = v.abs().round();
  if (a >= 10000) return '${(a / 10000).round()}만 원';
  final n = a.toString();
  final b = StringBuffer();
  for (var i = 0; i < n.length; i++) {
    if (i > 0 && (n.length - i) % 3 == 0) b.write(',');
    b.write(n[i]);
  }
  return '$b원';
}

/// 증감 한 덩이. `diff` 는 변화량, `base` 는 비교 대상 금액.
///
/// 🔴 퍼센트가 **100%를 넘으면 퍼센트를 아예 뺀다.** "+1,400%" 같은 숫자는
///    읽는 분께 아무 뜻이 없다. 비교 대상이 0원일 때도 마찬가지다.
///
///   fnDelta(1950000, 25940000) -> '+195만 원 (+7.5%)'
///   fnDelta(-80000,   40000)   -> '−8만 원'
String fnDelta(double diff, double base) {
  final sign = diff < 0 ? '−' : '+';
  final money = '$sign${fnMoneyShort(diff)}';
  if (base <= 0) return money;
  final pct = diff / base * 100;
  if (pct.abs() > 100) return money;
  return '$money ($sign${pct.abs().toStringAsFixed(1)}%)';
}

/// 시즌 매입 비교 화면이 쓰는 모든 수치.
///
/// 🔴 **전부 사장님이 찍은 영수증으로 센다.** 예시값은 한 줄도 쓰지 않는다.
///    셀 수 없는 항목(작년 자료가 없는 비교 등)은 아예 내보내지 않는다.
class _SeasonData {
  const _SeasonData({
    required this.year,
    required this.labels,
    required this.cur,
    required this.base,
    required this.hasPrev,
    required this.basis,
    required this.groups,
  });

  /// 기준 해(올해).
  final int year;

  /// 선택한 달 이름들. '1월' …
  final List<String> labels;

  /// 그 달의 올해 매입액.
  final List<double> cur;

  /// 비교 기준값. 전년 동기면 작년 같은 달, 월 평균이면 모든 달이 같은 값.
  final List<double> base;

  /// 작년 자료가 한 달이라도 있는가. 없으면 전년 비교를 숨긴다.
  final bool hasPrev;

  /// 0 = 전년 동기, 1 = 올해 월 평균.
  final int basis;

  /// 품목군별 (이름, 올해 금액, 작년 같은 기간 금액). 금액 큰 순.
  final List<(String, double, double)> groups;

  double get total => cur.fold<double>(0, (s, v) => s + v);
  double get baseTotal => base.fold<double>(0, (s, v) => s + v);
  double get diff => total - baseTotal;

  /// 선택 기간에 영수증이 한 장도 없는가.
  bool get isEmpty => total <= 0;

  /// 전년 비교를 보여 줄 수 있는가. (월 평균 모드는 늘 보여 준다)
  bool get canCompare => basis == 1 || hasPrev;

  String get basisLabel => basis == 1 ? '올해 월 평균' : '전년 동기';

  /// 배지 문구. 비교할 수 없으면 null.
  String? get badge {
    if (!canCompare || baseTotal <= 0) return null;
    final head = basis == 1 ? '월 평균 대비' : '전년 대비';
    return '$head ${fnDelta(diff, baseTotal)}';
  }

  static _SeasonData from(
    List<ReceiptModel> rs,
    int year,
    int fromM,
    int toM,
    int basis,
  ) {
    final labels = <String>[];
    final cur = <double>[];
    final prev = <double>[];
    for (var m = fromM; m <= toM; m++) {
      labels.add('$m월');
      var a = 0.0, b = 0.0;
      for (final r in rs) {
        if (r.date.month != m) continue;
        if (r.date.year == year) a += r.totalAmount;
        if (r.date.year == year - 1) b += r.totalAmount;
      }
      cur.add(a);
      prev.add(b);
    }
    final hasPrev = prev.any((v) => v > 0);

    // 올해 **영수증이 있는 달**들의 한 달 평균. 빈 달은 평균을 떨어뜨리지
    // 않도록 세지 않는다(1월에 시작하신 분이 불리해진다).
    final byMonth = <int, double>{};
    for (final r in rs) {
      if (r.date.year != year) continue;
      byMonth[r.date.month] = (byMonth[r.date.month] ?? 0) + r.totalAmount;
    }
    final used = byMonth.values.where((v) => v > 0).toList();
    final avg = used.isEmpty
        ? 0.0
        : used.fold<double>(0, (s, v) => s + v) / used.length;

    final base = basis == 1
        ? List<double>.filled(labels.length, avg)
        : prev;

    // 품목군별 — 분류는 `MonthlyInsight.groupOf` 를 **그대로** 쓴다.
    // 홈 품목 비중 카드와 같은 기준이어야 숫자가 어긋나지 않는다.
    final now = <String, double>{};
    final old = <String, double>{};
    for (final r in rs) {
      if (r.date.month < fromM || r.date.month > toM) continue;
      final isNow = r.date.year == year;
      final isOld = r.date.year == year - 1;
      if (!isNow && !isOld) continue;
      for (final it in r.items) {
        final g = MonthlyInsight.groupOf(it.name).label;
        final amt = it.quantity * it.unitPrice;
        if (isNow) {
          now[g] = (now[g] ?? 0) + amt;
        } else {
          old[g] = (old[g] ?? 0) + amt;
        }
      }
    }
    final groups = <(String, double, double)>[
      for (final e in now.entries)
        if (e.value > 0) (e.key, e.value, old[e.key] ?? 0),
    ]..sort((a, b) => b.$2.compareTo(a.$2));

    return _SeasonData(
      year: year,
      labels: labels,
      cur: cur,
      base: base,
      hasPrev: hasPrev,
      basis: basis,
      groups: groups,
    );
  }
}

///
/// 🔴 여기 숫자는 전부 **예시값**이다. 사장님 지시: "데이터는 예시값으로
///    채우고, 실제 기능은 만들지 마." 붙일 자리는 `docs/TODO_기능연결.md`.
///
/// 🔴 시작/종료 월과 비교 기준 두 가지는 **눌리기는 한다.** 누르면 화면이
///    바뀌지만 숫자는 그대로다. 아예 안 눌리면 고장으로 보이고, 숫자까지
///    바뀌면 거짓말이 된다. 그래서 고른 값만 표시하고 안내를 띄운다.
class GuideSeasonDsScreen extends StatefulWidget {
  const GuideSeasonDsScreen({super.key});

  /// 🔴 예시값은 전부 지웠다. (#200)
  ///
  ///    예전에는 `total = '27,890,000원'` 같은 고정 숫자를 박아
  ///    두었다. 사장님이 자기 가게 매입으로 오해하셔서 예산을 잡으시면
  ///    큰일이 난다. 이제 모든 숫자를 [_SeasonData] 가 **직접 찍으신
  ///    영수증으로** 셀다.
  ///
  /// 🔴 `_SeasonTrendCard` · `_SeasonSumCard` · `_SeasonNoteCard` 는
  ///    이 화면에서 **빼달라는 지시**라 그리지 않는다. 클래스는
  ///    지우지 않고 남겨 두었다 — 같은 부품(`_SeasonCard`,
  ///    `_SeasonTrendPainter`)을 `TrendDsScreen` 이 쓰고 있다.

  static const List<String> months = [
    '1월', '2월', '3월', '4월', '5월', '6월', '7월',
    '8월', '9월', '10월', '11월', '12월',
  ];

  @override
  State<GuideSeasonDsScreen> createState() => _GuideSeasonDsScreenState();
}

class _GuideSeasonDsScreenState extends State<GuideSeasonDsScreen> {
  /// 기본값은 **1월 ~ 이번 달**이다. (사장님 지시 2026-12-01)
  late String _from = '1월';
  late String _to = '${DateTime.now().month}월';

  /// 0 = 전년 동기, 1 = 올해 월평균.
  int _basis = 0;

  int _m(String label) => int.parse(label.replaceAll('월', ''));

  @override
  Widget build(BuildContext context) {
    // 기준 해는 **가장 최근 영수증이 있는 해**다. 올해 한 장도 안
    // 찍으셨으면 작년 장부라도 보여 드리는 편이 낫다.
    final rs = context.watch<ReceiptProvider>().allReceipts;
    var year = DateTime.now().year;
    for (final r in rs) {
      if (r.date.year > year) year = r.date.year;
    }
    var fromM = _m(_from), toM = _m(_to);
    if (toM < fromM) toM = fromM;          // 거꾸로 고르셨을 때
    final d = _SeasonData.from(rs, year, fromM, toM, _basis);

    return FnShell(
      navTitle: '시즌 매입 비교',
      bg: FnDs.bg,
      onBack: () => Navigator.of(context).pop(),
      child: ColoredBox(
        color: FnDs.bg,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
              FnDs.pagePad, 14, FnDs.pagePad, FnDs.gapXl),
          children: [
            const Text(
              '기간을 설정하면 올해 매입을 전년 동기 또는\n'
              '올해 월평균과 비교할 수 있어요.',
              style: FnDs.tsSub,
            ),
            const SizedBox(height: FnDs.gapM),
            _SeasonFilterCard(
              from: _from,
              to: _to,
              basis: _basis,
              onFrom: (v) => setState(() => _from = v),
              onTo: (v) => setState(() => _to = v),
              onBasis: (v) => setState(() => _basis = v),
            ),
            const SizedBox(height: FnDs.gapS),
            // 영수증이 한 장도 없으면 빈 칸을 줄줄이 보여 드리지 않는다.
            if (d.isEmpty)
              const _SeasonCard(
                child: Text('영수증을 찍으면 시즌 비교가 보여요',
                    style: FnDs.tsBody),
              )
            else ...[
              _SeasonTotalCard(d),
              const SizedBox(height: FnDs.gapS),
              _SeasonBarsCard(d),
              const SizedBox(height: FnDs.gapS),
              if (d.groups.isNotEmpty) ...[
                _SeasonItemsCard(d),
                const SizedBox(height: FnDs.gapS),
              ],
              _SeasonHeatCard(d),
            ],
            // 🔴 월별 매입 추이 · 합계 · 데이터 분석 세 카드는 사장님
            //    지시로 **이 화면에서 뻐다.** 같은 내용을 '월별 매입
            //    추이'(TrendDsScreen) 가 이미 보여 드린다.
          ],
        ),
      ),
    );
  }
}

/// 카드 공통 껍데기 — 제목 + 선택 부제 + 내용.
class _SeasonCard extends StatelessWidget {
  const _SeasonCard({this.title, this.subtitle, required this.child});

  final String? title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(FnDs.cardPad),
      decoration: FnDs.cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Text(title!, style: FnDs.tsSection),
            const SizedBox(height: FnDs.gap2xs),
          ],
          if (subtitle != null) ...[
            Text(subtitle!, style: FnDs.tsSub),
            const SizedBox(height: FnDs.gapS),
          ],
          child,
        ],
      ),
    );
  }
}

/// 기간·비교 기준 고르기.
class _SeasonFilterCard extends StatelessWidget {
  const _SeasonFilterCard({
    required this.from,
    required this.to,
    required this.basis,
    required this.onFrom,
    required this.onTo,
    required this.onBasis,
  });

  final String from;
  final String to;
  final int basis;
  final ValueChanged<String> onFrom;
  final ValueChanged<String> onTo;
  final ValueChanged<int> onBasis;

  @override
  Widget build(BuildContext context) {
    return _SeasonCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('시작 월', style: FnDs.tsSub),
                    const SizedBox(height: 6),
                    FnCategoryPicker(
                      value: from,
                      onTap: () => _pickMonth(context, from, onFrom, '시작 월'),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: FnDs.gapS),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('종료 월', style: FnDs.tsSub),
                    const SizedBox(height: 6),
                    FnCategoryPicker(
                      value: to,
                      onTap: () => _pickMonth(context, to, onTo, '종료 월'),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: FnDs.gapS),
          Row(
            children: [
              _BasisPill(
                label: '전년 동기',
                selected: basis == 0,
                onTap: () => onBasis(0),
              ),
              const SizedBox(width: FnDs.gapXs),
              _BasisPill(
                label: '올해 월평균',
                selected: basis == 1,
                onTap: () => onBasis(1),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _pickMonth(BuildContext context, String now,
      ValueChanged<String> onPick, String title) async {
    final picked = await showFnOptionSheet<String>(
      context,
      title: title,
      selected: now,
      options: [
        for (final m in GuideSeasonDsScreen.months)
          FnSheetOption<String>(value: m, label: m),
      ],
    );
    if (picked != null) onPick(picked);
  }
}

/// 비교 기준 알약 버튼.
class _BasisPill extends StatelessWidget {
  const _BasisPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? FnDs.coral : FnDs.card,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? FnDs.coral : FnDs.line),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: FnDs.font,
            fontSize: FnDs.fontXs,
            fontWeight: FontWeight.w700,
            color: selected ? FnDs.onCoral : FnDs.sub,
          ),
        ),
      ),
    );
  }
}

/// 선택 기간 매입 — 가운데 정렬 큰 숫자.
class _SeasonTotalCard extends StatelessWidget {
  const _SeasonTotalCard(this.d);

  final _SeasonData d;

  @override
  Widget build(BuildContext context) {
    final badge = d.badge;
    return _SeasonCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Text('선택 기간 매입', style: FnDs.tsSub),
          const SizedBox(height: FnDs.gapXs),
          // 🔴 비교할 작년 자료가 없으면 배지를 아예 안 띄운다.
          //    "전년 대비 +0%" 는 거짓말이다.
          if (badge != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: FnDs.coral,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                badge,
                style: const TextStyle(
                  fontFamily: FnDs.font,
                  fontSize: FnDs.fontXs,
                  fontWeight: FontWeight.w700,
                  color: FnDs.onCoral,
                ),
              ),
            ),
            const SizedBox(height: FnDs.gapXs),
          ],
          Text(_wonText(d.total), style: FnDs.tsAmount),
          const SizedBox(height: FnDs.gapM),
          const Divider(height: 1, thickness: 1, color: FnDs.hair),
          const SizedBox(height: FnDs.gapS),
          if (d.canCompare)
            Row(
              children: [
                Expanded(child: Text(d.basisLabel, style: FnDs.tsBody)),
                Text(
                  _wonText(d.baseTotal),
                  style: const TextStyle(
                    fontFamily: FnDs.font,
                    fontSize: FnDs.fontM,
                    fontWeight: FontWeight.w700,
                    color: FnDs.title,
                  ),
                ),
              ],
            )
          else
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('작년 기록이 쌓이면 비교할 수 있어요',
                  style: FnDs.tsSub),
            ),
        ],
      ),
    );
  }
}

/// 1,234,000원 — 세 자리마다 쉼표.
String _wonText(num v) {
  final n = v.round().abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < n.length; i++) {
    if (i > 0 && (n.length - i) % 3 == 0) b.write(',');
    b.write(n[i]);
  }
  return '${v < 0 ? '-' : ''}$b원';
}

/// 기간 비교 — 달마다 두 개씩 묶음 막대.
///
/// 🔴 그림(CustomPaint)이 아니라 네모를 쌓아 만들었다. 테스트에서 높이를
///    바로 잴 수 있고, 글꼴 크기를 키워도 안 깨진다.
class _SeasonBarsCard extends StatelessWidget {
  const _SeasonBarsCard(this.d);

  final _SeasonData d;

  static const double _h = 120;

  @override
  Widget build(BuildContext context) {
    // 단위 만원. 회색 = 비교 기준(작년 같은 달 또는 올해 월 평균).
    final now = [for (final v in d.cur) v / 10000];
    final base = [for (final v in d.base) v / 10000];
    var top = 0.0;
    for (final v in [...now, ...base]) {
      if (v > top) top = v;
    }
    if (top <= 0) top = 1;

    return _SeasonCard(
      title: '기간 비교',
      subtitle: '${d.year}년 · ${d.basisLabel} · 단위: 만원',
      child: Column(
        children: [
          SizedBox(
            height: _h,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < d.labels.length; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          // 작년 자료가 없으면 회색 막대를 그리지 않는다.
                          if (d.canCompare) ...[
                            _bar(base[i] / top, FnDs.hair),
                            const SizedBox(width: 3),
                          ],
                          _bar(now[i] / top, FnDs.coral),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (final m in d.labels)
                Expanded(
                  child: Text(m,
                      textAlign: TextAlign.center, style: FnDs.tsSub),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _bar(double ratio, Color color) => Expanded(
        child: Container(
          // 값이 0 이어도 막대가 보이도록 최소 높이를 준다.
          height: (_h * ratio).clamp(4.0, _h),
          decoration: BoxDecoration(
            color: color,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
          ),
        ),
      );
}

/// 품목군별 증감.
class _SeasonItemsCard extends StatelessWidget {
  const _SeasonItemsCard(this.d);

  final _SeasonData d;

  @override
  Widget build(BuildContext context) {
    final rows = d.groups;
    return _SeasonCard(
      title: '품목군별 증감',
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const SizedBox(height: FnDs.gapS),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        rows[i].$1,
                        style: const TextStyle(
                          fontFamily: FnDs.font,
                          fontSize: FnDs.fontM,
                          fontWeight: FontWeight.w700,
                          color: FnDs.title,
                        ),
                      ),
                      // 🔴 작년 같은 기간 자료가 있을 때만 증감을 적는다.
                      if (rows[i].$3 > 0) ...[
                        const SizedBox(height: 2),
                        Text(
                          '전년 대비 ${fnDelta(rows[i].$2 - rows[i].$3, rows[i].$3)}',
                          style: FnDs.tsSub,
                        ),
                      ],
                    ],
                  ),
                ),
                Text(
                  _wonText(rows[i].$2),
                  style: const TextStyle(
                    fontFamily: FnDs.font,
                    fontSize: FnDs.fontM,
                    fontWeight: FontWeight.w700,
                    color: FnDs.title,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// 성수기 지도 — 진하기로 달을 비교.
class _SeasonHeatCard extends StatelessWidget {
  const _SeasonHeatCard(this.d);

  final _SeasonData d;

  @override
  Widget build(BuildContext context) {
    var top = 0.0;
    for (final v in d.cur) {
      if (v > top) top = v;
    }

    // 가장 많이 쓰신 달.
    var peak = 0;
    for (var i = 1; i < d.cur.length; i++) {
      if (d.cur[i] > d.cur[peak]) peak = i;
    }

    return _SeasonCard(
      title: '성수기 지도',
      child: Column(
        children: [
          Row(
            children: [
              for (var i = 0; i < d.labels.length; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: Container(
                        decoration: BoxDecoration(
                          // 진할수록 그 달 매입이 많았다는 뜻. 네 단계로 끊어
                          // 눈에 확 들어오게 한다.
                          color: Color.lerp(FnDs.coralFaint, FnDs.coral,
                              _step(top <= 0 ? 0 : d.cur[i] / top)),
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (final m in d.labels)
                Expanded(
                  child: Text(m,
                      textAlign: TextAlign.center, style: FnDs.tsSub),
                ),
            ],
          ),
          const SizedBox(height: FnDs.gapS),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(_note(peak), style: FnDs.tsSub),
          ),
        ],
      ),
    );
  }

  /// 0~1 을 네 단계(0 / 0.33 / 0.66 / 1)로 끊는다.
  double _step(double r) {
    if (r >= 0.75) return 1.0;
    if (r >= 0.5) return 0.66;
    if (r >= 0.25) return 0.33;
    return 0.0;
  }

  /// 셀 수 있는 문장만 잇는다.
  String _note(int peak) {
    final lines = <String>['${d.labels[peak]}이 올해 최대 성수기예요.'];
    // 🔴 작년 같은 달 자료가 있을 때만 비교한다.
    final was = d.basis == 0 && peak < d.base.length ? d.base[peak] : 0.0;
    if (was > 0) {
      final diff = d.cur[peak] - was;
      lines.add('지난해보다 ${fnDelta(diff, was)} '
          '${diff >= 0 ? '많이' : '적게'} 썼어요.');
    }
    final man = (d.cur[peak] / 10000).round();
    lines.add('내년 예산은 $man만원 안팎으로 계획해보세요.');
    return lines.join('\n');
  }
}

/// 월별 매입 추이 — 올해 실선, 전년 점선.
///
/// 🔴 이 화면에서는 **빼 달라는 지시**라 그리지 않는다. 같은 내용을
///    '월별 매입 추이'(TrendDsScreen) 가 이미 보여 드린다.
///    클래스는 지우지 않고 남겨 둔다 — 다시 붙일 때 인자만 넘기면 된다.
// ignore: unused_element
class _SeasonTrendCard extends StatelessWidget {
  const _SeasonTrendCard(this.d);

  final _SeasonData d;

  @override
  Widget build(BuildContext context) {
    return _SeasonCard(
      title: '월별 매입 추이',
      subtitle: d.hasPrev
          ? '${d.year}년 실선 · ${d.year - 1}년 점선'
          : '${d.year}년 실선',
      child: Column(
        children: [
          SizedBox(
            height: 120,
            width: double.infinity,
            child: CustomPaint(
              painter: _SeasonTrendPainter(
                now: d.cur,
                // 작년 자료가 없으면 빈 줄 — 바닥에 점선이 깔리지 않는다.
                prev: d.hasPrev ? d.base : const <double>[],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (final m in d.labels)
                Expanded(
                  child: Text(m,
                      textAlign: TextAlign.center, style: FnDs.tsSub),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 두 줄을 겹쳐 그린다. 올해는 실선, 전년은 점선.
class _SeasonTrendPainter extends CustomPainter {
  const _SeasonTrendPainter({required this.now, required this.prev});

  final List<double> now;
  final List<double> prev;

  @override
  void paint(Canvas canvas, Size size) {
    if (now.isEmpty) return;
    final top = [...now, ...prev].reduce((a, b) => a > b ? a : b);
    if (top <= 0) return;

    Offset at(List<double> v, int i) {
      // 양 끝이 테두리에 붙지 않게 안쪽으로 조금 들인다.
      final dx = now.length == 1
          ? size.width / 2
          : size.width * i / (now.length - 1);
      final dy = size.height - (size.height - 8) * (v[i] / top) - 4;
      return Offset(dx, dy);
    }

    // 전년 — 점선.
    final dashed = Paint()
      ..color = FnDs.hair
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < prev.length - 1; i++) {
      _dashLine(canvas, at(prev, i), at(prev, i + 1), dashed);
    }

    // 올해 — 실선.
    final line = Paint()
      ..color = FnDs.coral
      ..strokeWidth = 2.4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()..moveTo(at(now, 0).dx, at(now, 0).dy);
    for (var i = 1; i < now.length; i++) {
      path.lineTo(at(now, i).dx, at(now, i).dy);
    }
    canvas.drawPath(path, line);

    final dot = Paint()..color = FnDs.coral;
    for (var i = 0; i < now.length; i++) {
      canvas.drawCircle(at(now, i), 2.6, dot);
    }
  }

  void _dashLine(Canvas canvas, Offset a, Offset b, Paint p) {
    const dash = 4.0, gap = 3.0;
    final total = (b - a).distance;
    if (total == 0) return;
    final step = (b - a) / total;
    var done = 0.0;
    while (done < total) {
      final end = (done + dash).clamp(0.0, total);
      canvas.drawLine(a + step * done, a + step * end, p);
      done = end + gap;
    }
  }

  @override
  bool shouldRepaint(_SeasonTrendPainter old) =>
      old.now != now || old.prev != prev;
}

/// 합계 — 올해 / 전년 / 증감.
///
/// 🔴 이 화면에서는 **빼 달라는 지시**라 그리지 않는다. 클래스는 남겨 둔다.
// ignore: unused_element
class _SeasonSumCard extends StatelessWidget {
  const _SeasonSumCard(this.d);

  final _SeasonData d;

  @override
  Widget build(BuildContext context) {
    return _SeasonCard(
      child: Column(
        children: [
          _row('${d.year}년 ${d.labels.first}~${d.labels.last}',
              _wonText(d.total),
              bold: true),
          if (d.canCompare) ...[
            const SizedBox(height: FnDs.gapXs),
            _row(d.basisLabel, _wonText(d.baseTotal)),
            const SizedBox(height: FnDs.gapS),
            const Divider(height: 1, thickness: 1, color: FnDs.hair),
            const SizedBox(height: FnDs.gapS),
            _row('증감', fnDelta(d.diff, d.baseTotal),
                bold: true, valueColor: FnDs.coral),
          ],
        ],
      ),
    );
  }

  Widget _row(String label, String value,
      {bool bold = false, Color? valueColor}) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontFamily: FnDs.font,
              fontSize: FnDs.fontS,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
              color: bold ? FnDs.title : FnDs.body,
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontFamily: FnDs.font,
            fontSize: FnDs.fontM,
            fontWeight: FontWeight.w700,
            color: valueColor ?? FnDs.title,
          ),
        ),
      ],
    );
  }
}

/// 데이터 분석 — 문장으로 풀어 준다.
///
/// 🔴 이 화면에서는 **빼 달라는 지시**라 그리지 않는다. 같은 분석을
///    '월별 매입 추이'(TrendDsScreen) 가 **실데이터로** 보여 드린다.
///    아래 문장은 예시값이다 — 화면에 나가지 않는다.
// ignore: unused_element
class _SeasonNoteCard extends StatelessWidget {
  const _SeasonNoteCard();

  @override
  Widget build(BuildContext context) {
    return _SeasonCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color: FnDs.coral,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: FnDs.gapXs),
              const Text('데이터 분석', style: FnDs.tsSection),
            ],
          ),
          const SizedBox(height: FnDs.gapS),
          const Text(
            '선택 기간 매입은 전년 동기보다 7.5% 늘었어요.\n'
            '6월 증가폭이 가장 크고(+18%), 4월 지출은 8% 줄었어요.\n'
            '기간 중 한 달 평균 매입은 3,984,286원이에요.',
            style: FnDs.tsBody,
          ),
          const SizedBox(height: FnDs.gapS),
          const Text(
            '최근 3개월은 감소세예요.\n'
            '재고가 부족하지 않은지 함께 확인해 보세요.',
            style: FnDs.tsBody,
          ),
          const SizedBox(height: FnDs.gapS),
          const Text(
            '품목군 중 기타의 변동이 +43%로 가장 컸어요.',
            style: FnDs.tsBody,
          ),
        ],
      ),
    );
  }
}

/// 원가 계산기 — 한 단을 쪼개 쓰는 셈. (#178 · #213 · #214 · #215)
///
/// ## 배치
///
/// ```
///   [←] 원가 계산기                              [새로 계산]
///   ┌ 꽃          N개 품목 · 금액 ┐ _CostLinesCard
///   │  [ 장미(레드) ]          12,000원  ⊖
///   │  1단 [ 8,000 ]원 · 10대 ✎
///   │  사용 [ 15 ]대
///   ┌ 부자재      N개 품목 · 금액 ┐
///   ┌ 로스 · 제작 시간 · 판매 배수                ┐ _CostExtraCard
///   ┌ 원가 구성 — 꽃/부자재/로스/인건비/총원가    ┐ _CostBreakdownCard
///   ┌ 권장 판매가 / 반올림 단위 / 마진율 / 남는 돈 ┐ _CostPriceCard
///   ┌ 가격대 제안 — 배수마다 한 줄                ┐ _CostTiersCard
///   [ 권장 판매가 ○원 · 남는 돈 ○원        ⌃ ]   _CostStickyBar
/// ```
///
/// ## 셈 (#213 사장님 확정 — 그대로 둔다)
///
/// ```
///   품목 금액 = 묶음 가격 ÷ 묶음 개수 × 사용 개수
///   로스     = 꽃값 ÷ (1 − 로스율) − 꽃값      ← 꽃에만
///   인건비   = 시급 10,320원 × 제작 시간(분) ÷ 60
///   재료비   = 꽃 + 로스 + 부자재
///   총원가   = 재료비 + 인건비
///   판매가   = 재료비 × 배수 + 인건비          ← 고른 단위로 반올림
///   남는 돈  = 판매가 − 총원가
///   마진율   = 남는 돈 ÷ 판매가
/// ```
///
/// 🔴 인건비에는 배수를 곱하지 않는다. 내 품삯은 이미 받은 돈이지
///    되팔아 남길 밑천이 아니다. 재료비에만 배수를 매긴다.
///
/// 🔴 #215 제작 시간은 **기본값을 두지 않는다.** 빈칸이면 인건비를 0원으로
///    치지 않고 결과 자리에 `제작 시간을 넣어주세요` 라고 적는다. 0분짜리
///    꽃다발은 없는데 0원으로 세면 판매가가 조용히 낮아진다.
class GuideCostDsScreen extends StatefulWidget {
  const GuideCostDsScreen({super.key, this.priceBook});

  /// 영수증에서 뽑은 품목별 최근 단가.
  ///
  /// 🔴 비워 두면 화면이 스스로 `ReceiptProvider` 에서 만든다. 테스트에서
  ///    Provider 없이 띄울 수 있게 하려고 받을 수 있게 열어 두었다.
  final PriceBook? priceBook;

  /// 2026년 최저임금. 인건비의 바탕이 된다. (#213)
  static const double hourlyWage = 10320;

  @override
  State<GuideCostDsScreen> createState() => _GuideCostDsScreenState();
}

/// 한 번 계산한 결과. (#213 · #215)
@immutable
class _CostOut {
  const _CostOut({
    required this.flower,
    required this.supplies,
    required this.loss,
    required this.labor,
    required this.material,
    required this.totalCost,
    required this.price,
    required this.profit,
    required this.rate,
    required this.roundUnit,
  });

  final double flower;
  final double supplies;
  final double loss;
  final double labor;

  /// 재료비 = 꽃 + 로스 + 부자재.
  final double material;

  final double totalCost;
  final double price;
  final double profit;
  final double rate;

  /// 판매가를 어느 단위로 맞췄는가. 100 · 1,000 · 5,000 (#215)
  final int roundUnit;

  /// 이 아래로 팔면 손해. 총원가를 고른 단위로 **올린다.**
  double get floorPrice => (totalCost / roundUnit).ceil() * roundUnit.toDouble();
}

/// 고른 단위로 반올림. (#215)
double _roundTo(double v, int unit) {
  if (v <= 0) return 0;
  final u = unit <= 0 ? 100 : unit;
  return (v / u).round() * u.toDouble();
}

/// 판매가 한 건. 배수를 바꿔 가며 부른다.
_CostOut _costRun({
  required double flower,
  required double supplies,
  required double lossRate,
  required double minutes,
  required double multiplier,
  required int roundUnit,
}) {
  // 로스는 꽃에만. 포장지가 시들지는 않는다.
  final r = (lossRate / 100).clamp(0.0, 0.9);
  final loss = r <= 0 ? 0.0 : flower / (1 - r) - flower;
  final labor = GuideCostDsScreen.hourlyWage * minutes / 60;
  final material = flower + loss + supplies;
  final total = material + labor;
  final price = _roundTo(material * multiplier + labor, roundUnit);
  final profit = price - total;
  return _CostOut(
    flower: flower,
    supplies: supplies,
    loss: loss,
    labor: labor,
    material: material,
    totalCost: total,
    price: price,
    profit: profit,
    rate: price <= 0 ? 0 : profit / price,
    roundUnit: roundUnit,
  );
}

/// 원가 계산기가 기억해 두는 것. (#213 · #214 · #215)
///
/// 🔴 **계정마다 따로** 둔다.
///    · `fn_cost_per_v1_<uid>`   — 품목별 묶음 개수
///    · `fn_cost_unit_v1_<uid>`  — 품목별 사는 단위
///    · `fn_cost_round_v1_<uid>` — 판매가 반올림 단위
///    · `fn_cost_last_v1_<uid>`  — 마지막 계산 구성
///    이름 붙여 저장하는 목록은 만들지 않았다(사장님 지시).
class FnCostStore {
  FnCostStore._();
  static final FnCostStore instance = FnCostStore._();

  static const String _kPer = 'fn_cost_per_v1';
  static const String _kUnit = 'fn_cost_unit_v1';
  static const String _kRound = 'fn_cost_round_v1';
  static const String _kLast = 'fn_cost_last_v1';

  Map<String, double> _per = <String, double>{};

  /// 품목마다 **어떻게 사는가**(묶음·롤·박스·장·개). (#214)
  Map<String, String> _unit = <String, String>{};

  /// 판매가를 어느 단위로 맞출까. 처음에는 1,000원. (#215)
  int _round = 1000;

  Map<String, dynamic>? _last;
  bool _ready = false;

  bool get isReady => _ready;

  static String get _who {
    try {
      final uid = AuthService.instance.currentUser?.uid;
      return (uid == null || uid.isEmpty) ? 'guest' : uid;
    } catch (_) {
      return 'guest';
    }
  }

  String get _perKey => '${_kPer}_$_who';
  String get _unitKey => '${_kUnit}_$_who';
  String get _roundKey => '${_kRound}_$_who';
  String get _lastKey => '${_kLast}_$_who';

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final rawPer = p.getString(_perKey);
      if (rawPer != null) {
        final m = jsonDecode(rawPer) as Map<String, dynamic>;
        _per = m.map((k, v) => MapEntry(k, (v as num).toDouble()));
      }
      final rawUnit = p.getString(_unitKey);
      if (rawUnit != null) {
        final m = jsonDecode(rawUnit) as Map<String, dynamic>;
        _unit = m.map((k, v) => MapEntry(k, v.toString()));
      }
      final r = p.getInt(_roundKey);
      if (r != null && r > 0) _round = r;
      final rawLast = p.getString(_lastKey);
      _last =
          rawLast == null ? null : jsonDecode(rawLast) as Map<String, dynamic>;
    } catch (_) {
      // 저장소를 못 열어도 계산은 그대로 된다.
    }
    _ready = true;
  }

  /// 이 품목은 묶음 하나에 몇 개인가. 넣어 둔 적이 없으면 null.
  double? perUnitOf(String name) {
    final k = fnPriceKey(name);
    return k.isEmpty ? null : _per[k];
  }

  Future<void> rememberPerUnit(String name, double v) async {
    final k = fnPriceKey(name);
    if (k.isEmpty || v <= 0) return;
    _per[k] = v;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_perKey, jsonEncode(_per));
    } catch (_) {}
  }

  /// 이 품목은 어떻게 사는가. 넣어 둔 적이 없으면 null. (#214)
  ///
  /// 🔴 글자로 주고받는다. 바깥에 비공개 타입을 내보내지 않으려는 것이다.
  String? unitOf(String name) {
    final k = fnPriceKey(name);
    return k.isEmpty ? null : _unit[k];
  }

  Future<void> rememberUnit(String name, String unitName) async {
    final k = fnPriceKey(name);
    if (k.isEmpty || unitName.isEmpty) return;
    _unit[k] = unitName;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_unitKey, jsonEncode(_unit));
    } catch (_) {}
  }

  int get roundUnit => _round;

  Future<void> rememberRound(int v) async {
    if (v <= 0) return;
    _round = v;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt(_roundKey, v);
    } catch (_) {}
  }

  Map<String, dynamic>? get last => _last;

  Future<void> saveLast(Map<String, dynamic> snap) async {
    _last = snap;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_lastKey, jsonEncode(snap));
    } catch (_) {}
  }

  Future<void> clearLast() async {
    _last = null;
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove(_lastKey);
    } catch (_) {}
  }

  double? get lastPrice {
    final v = _last?['price'];
    return (v is num && v > 0) ? v.toDouble() : null;
  }
}

/// 마지막 계산의 **권장 판매가**. 계산한 적이 없으면 null. (#213)
///
/// 🔴 허브 카드가 꺼내 쓰라고 만들어 둔 입구다. 화면을 띄우지 않고도
///    저장된 값만 읽는다.
Future<double?> fnLastCostPrice() async {
  final s = FnCostStore.instance;
  if (!s.isReady) await s.load();
  return s.lastPrice;
}

/// 품목을 **어떤 묶음으로 사는가.** (#214 · #215)
///
/// 🔴 단위를 모를 때 '개' 로 채우지 않는다. 15대를 15단으로 세는
///    사고가 거기서 난다. 묶음 개수는 줄 안에서 직접 여쭙는다.
enum _CostUnit {
  bunch('단', '대', '1단에 몇 대예요?'),
  pack('묶음', '개', '1묶음에 몇 개예요?'),
  roll('롤', '번', '1롤로 몇 번 포장해요?'),
  box('박스', '개', '1박스에 몇 개예요?'),
  sheet('장', '', ''),
  piece('개', '', '');

  const _CostUnit(this.big, this.sub, this.ask);

  /// 사는 단위. `단` · `묶음` · `롤` · `박스` · `장` · `개`
  final String big;

  /// 쪼갠 단위. 비어 있으면 쪼개지 않는다(장·개).
  final String sub;

  /// 묶음 개수를 여쭙는 말.
  final String ask;

  /// 쪼개 쓰는 묶음인가. 장·개는 한 장이 곧 한 번이다.
  bool get splits => sub.isNotEmpty;

  /// 화면에서 셀 때 쓰는 단위.
  String get count => splits ? sub : big;

  /// 부자재 줄에서 고를 수 있는 단위. 기본값은 맨 앞 `묶음`. (#215)
  static const List<_CostUnit> supplyChoices = [pack, roll, box, sheet, piece];

  static _CostUnit? parse(String? raw) {
    final s = (raw ?? '').trim();
    if (s.isEmpty) return null;
    for (final u in _CostUnit.values) {
      if (u.name == s || u.big == s) return u;
    }
    // 영수증에 적힌 말이 조금 달라도 알아본다.
    if (s == '속') return _CostUnit.bunch;
    if (s == '봉' || s == '팩' || s == '봉지') return _CostUnit.pack;
    if (s == '박') return _CostUnit.box;
    if (s == '매' || s == '장당') return _CostUnit.sheet;
    return null;
  }
}

/// 품목 한 줄이 들고 있는 값. (#213 · #214 · #215)
class _CostItem {
  _CostItem({required this.onChanged, required this.isFlower}) {
    name.addListener(onChanged);
    use.addListener(onChanged);
    price.addListener(onChanged);
    // 꽃은 '단 → 대', 부자재는 '묶음 → 개'로 시작한다. (#215)
    unit = isFlower ? _CostUnit.bunch : _CostUnit.pack;
  }

  final VoidCallback onChanged;

  /// 꽃 칸인가. 예시 문구와 기본 단위를 가른다.
  final bool isFlower;

  final TextEditingController name = TextEditingController();

  /// 사용 개수.
  final TextEditingController use = TextEditingController(text: '1');

  /// 묶음 하나 값. 줄 안에서 바로 고칠 수 있다. (#214)
  final TextEditingController price = TextEditingController();

  final FocusNode nameFocus = FocusNode();

  /// 어떻게 사는가.
  _CostUnit unit = _CostUnit.bunch;

  /// 묶음 하나에 몇 개. 아직 모르면 0.
  double perUnit = 0;

  /// 그 개수를 아는가.
  bool perKnown = false;

  _CostUnit get u => unit;

  String get bigUnit => u.big;
  String get countUnit => u.count;

  /// 묶음 값.
  double get bunchPrice => fnNum(price.text);

  /// 쪼갠 하나 값.
  double get each {
    if (!u.splits) return bunchPrice;
    return perUnit <= 0 ? 0 : bunchPrice / perUnit;
  }

  /// 아직 물어볼 것이 남았는가. 남았으면 **금액을 세지 않는다.**
  ///
  /// 🔴 기본값 1 로 계산하지 않는다. 15대가 15단이 되어 열 배 넘게
  ///    틀어진다. 고르기 전까지는 0 으로 두고 골라 달라고 적는다.
  bool get needsPer => u.splits && !perKnown;
  bool get ready => !needsPer;

  double get amount => ready ? each * fnNum(use.text) : 0;

  Map<String, dynamic> toJson() => {
        'name': name.text,
        'use': use.text,
        'price': price.text,
        'per': perUnit,
        'known': perKnown,
        'unit': unit.name,
      };

  void fromJson(Map<String, dynamic> m) {
    name.text = (m['name'] as String?) ?? '';
    use.text = (m['use'] as String?) ?? '1';
    price.text = (m['price'] as String?) ?? '';
    perUnit = (m['per'] as num?)?.toDouble() ?? 0;
    perKnown = (m['known'] as bool?) ?? false;
    unit = _CostUnit.parse(m['unit'] as String?) ??
        (isFlower ? _CostUnit.bunch : _CostUnit.pack);
  }

  void dispose() {
    name
      ..removeListener(onChanged)
      ..dispose();
    use
      ..removeListener(onChanged)
      ..dispose();
    price
      ..removeListener(onChanged)
      ..dispose();
    nameFocus.dispose();
  }
}

/// 로스 — 퍼센트 대신 **버려 본 대수**로 여쭙는다. (#214)
const List<(String, double)> _lossChoices = [
  ('거의 안 버림', 5),
  ('1대', 10),
  ('2대', 20),
  ('3대 이상', 30),
];

/// 제작 시간 빠른 버튼. 누르면 칸을 채워 준다. (#215)
///
/// 🔴 처음에는 **아무것도 켜 두지 않는다.** 30분이 미리 들어가 있으면
///    사장님이 보지도 않고 지나쳐 남의 품삯이 섞인 판매가가 나온다.
const List<int> _minuteChoices = [10, 20, 30, 60];

/// 판매가를 어느 단위로 맞출까. (#215)
const List<int> _roundChoices = [100, 1000, 5000];

/// 세 자리 쉼표를 **적는 동안** 넣어 주는 조각. (#215)
///
/// 🔴 숫자만 남기고 다시 쉼표를 찍는다. 커서는 늘 글 끝으로 보낸다.
///    가운데를 고치다 커서가 튀는 것보다, 끝에서 지우고 다시 적는 편이
///    사장님께 덜 거슬린다.
class _CommaInput extends TextInputFormatter {
  const _CommaInput();

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue old, TextEditingValue now) {
    final digits = now.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) {
      return const TextEditingValue(text: '');
    }
    // 앞의 0 은 떼고 센다. `015` 를 그대로 두면 쉼표 자리가 어긋난다.
    final n = int.tryParse(digits);
    if (n == null) return old;
    final s = CostCalc.comma(n.toDouble());
    return TextEditingValue(
      text: s,
      selection: TextSelection.collapsed(offset: s.length),
    );
  }
}

class _GuideCostDsScreenState extends State<GuideCostDsScreen> {
  /// 고른 판매 배수. 처음에는 ×2.5.
  int _mult = 1;

  /// 고른 로스. 처음에는 '1대'(10%).
  int _lossPick = 1;

  /// 판매가 반올림 단위. 처음에는 1,000원. (#215)
  int _round = 1000;

  final List<_CostItem> _flowers = [];
  final List<_CostItem> _supplies = [];

  /// 제작 시간(분). **빈칸으로 시작하고 기억하지 않는다.** (#215)
  final _minutes = TextEditingController();

  /// 결과 영역으로 밀어 올리는 데 쓴다.
  final _scroll = ScrollController();
  final _resultKey = GlobalKey();

  /// 결과 카드가 지금 화면에 보이는가. 보이면 아래 띠를 접는다. (#215)
  bool _resultSeen = false;

  /// 저장된 구성을 되살렸는가.
  bool _restored = false;

  /// 되살린 뒤 단가를 한 번 다시 끌어왔는가.
  bool _repriced = false;

  @override
  void initState() {
    super.initState();
    // 🔴 #214 빈 줄을 미리 깔지 않는다. `예) 장미 0원 · 1개 1원` 같은
    //    빈 껍데기가 먼저 보이면 무엇을 해야 할지 더 헷갈린다.
    _minutes.addListener(_onEdit);
    _scroll.addListener(_checkResultSeen);
    unawaited(_restore());
  }

  @override
  void dispose() {
    for (final l in [..._flowers, ..._supplies]) {
      l.dispose();
    }
    _minutes
      ..removeListener(_onEdit)
      ..dispose();
    _scroll
      ..removeListener(_checkResultSeen)
      ..dispose();
    super.dispose();
  }

  /// 마지막 구성을 되살린다. (#213)
  ///
  /// 🔴 단가는 되살리지 않는다. 다시 열었을 때 **그때의 영수증 최근
  ///    단가**로 새로 끌어온다 — 한 달 전 값으로 오늘 값을 매기면 안 된다.
  /// 🔴 제작 시간도 되살리지 않는다(#215). 상품마다 걸리는 시간이 다르다.
  Future<void> _restore() async {
    final store = FnCostStore.instance;
    if (!store.isReady) await store.load();
    final snap = store.last;
    if (!mounted) return;
    if (snap == null) {
      setState(() {
        _round = store.roundUnit;
        _restored = true;
      });
      return;
    }

    void fill(List<_CostItem> dst, String key, bool flower) {
      final raw = snap[key];
      if (raw is! List) return;
      for (final l in dst) {
        l.dispose();
      }
      dst.clear();
      for (final e in raw) {
        if (e is! Map) continue;
        final it = _newItem(flower);
        it.fromJson(Map<String, dynamic>.from(e));
        dst.add(it);
      }
    }

    setState(() {
      _mult = (snap['mult'] as num?)?.toInt() ?? 1;
      _lossPick = (snap['lossPick'] as num?)?.toInt() ?? 1;
      _round = store.roundUnit;
      fill(_flowers, 'flowers', true);
      fill(_supplies, 'supplies', false);
      _restored = true;
    });
  }

  /// 처음부터 다시. (#213)
  void _reset() {
    setState(() {
      for (final l in [..._flowers, ..._supplies]) {
        l.dispose();
      }
      _flowers.clear();
      _supplies.clear();
      _mult = 1;
      _lossPick = 1;
      _minutes.clear();
      _repriced = true;
    });
    unawaited(FnCostStore.instance.clearLast());
  }

  _CostItem _newItem(bool flower) =>
      _CostItem(onChanged: _onEdit, isFlower: flower);

  /// 어느 칸이든 바뀌면 다시 그린다 → 아래 띠까지 따라 바뀐다.
  void _onEdit() {
    if (mounted) setState(() {});
  }

  /// 지금 쓰는 로스율(%).
  double get _lossRate => _lossChoices[_lossPick].$2;

  /// 적어 주신 제작 시간(분). 비어 있으면 0.
  double get _minuteValue => fnNum(_minutes.text);

  /// 제작 시간을 적어 주셨는가. 비었으면 셈을 **멈춘다.** (#215)
  bool get _hasMinutes => _minuteValue > 0;

  void _remember(_CostOut out) {
    if (!_restored) return;
    unawaited(FnCostStore.instance.saveLast({
      'mult': _mult,
      'lossPick': _lossPick,
      'flowers': [for (final l in _flowers) l.toJson()],
      'supplies': [for (final l in _supplies) l.toJson()],
      'price': out.price,
    }));
  }

  PriceBook _book() {
    final given = widget.priceBook;
    if (given != null) return given;
    try {
      // Provider 가 없는 자리(테스트 등)에서는 빈 장부로 둔다.
      return PriceBook.fromReceipts(
          context.watch<ReceiptProvider>().allReceipts);
    } catch (_) {
      return PriceBook.empty;
    }
  }

  /// 되살린 줄의 묶음 가격을 **오늘의 최근 단가**로 다시 채운다.
  void _reprice(PriceBook book) {
    if (!_restored || _repriced) return;
    _repriced = true;
    for (final l in [..._flowers, ..._supplies]) {
      final e = book.lookup(l.name.text);
      if (e == null) continue;
      l.price.text = CostCalc.comma(e.unitPrice);
    }
  }

  double _sum(List<_CostItem> src) =>
      src.fold<double>(0, (acc, e) => acc + e.amount);

  /// 아래 띠를 누르면 결과 영역으로 밀어 올린다.
  void _toResult() {
    final ctx = _resultKey.currentContext;
    if (ctx == null) return;
    unawaited(Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
    ));
  }

  /// 결과 카드가 화면에 들어왔는지 본다. (#215)
  ///
  /// 🔴 결과가 눈앞에 있는데 같은 숫자를 아래에 또 띄울 이유가 없다.
  ///    카드 윗머리가 화면 안으로 들어오면 띠를 접는다.
  void _checkResultSeen() {
    if (!mounted) return;
    final ctx = _resultKey.currentContext;
    var seen = false;
    if (ctx != null) {
      final box = ctx.findRenderObject();
      if (box is RenderBox && box.hasSize) {
        final top = box.localToGlobal(Offset.zero).dy;
        final h = MediaQuery.of(context).size.height;
        seen = top < h - 76;
      }
    }
    if (seen != _resultSeen) setState(() => _resultSeen = seen);
  }

  void _setRound(int v) {
    setState(() => _round = v);
    unawaited(FnCostStore.instance.rememberRound(v));
  }

  @override
  Widget build(BuildContext context) {
    final book = _book();
    _reprice(book);

    final flower = _sum(_flowers);
    final supplies = _sum(_supplies);

    _CostOut at(double m) => _costRun(
          flower: flower,
          supplies: supplies,
          lossRate: _lossRate,
          minutes: _minuteValue,
          multiplier: m,
          roundUnit: _round,
        );

    final out = at(CostCalc.multipliers[_mult]);
    _remember(out);

    final hasItems = flower > 0 || supplies > 0;
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _checkResultSeen());

    return FnShell(
      navTitle: '원가 계산기',
      bg: FnDs.bg,
      onBack: () => Navigator.of(context).pop(),
      trailing: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _reset,
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Center(
              child: Text(
                '새로 계산',
                style: TextStyle(
                  fontFamily: FnDs.font,
                  fontSize: FnDs.fontS,
                  fontWeight: FontWeight.w700,
                  color: FnDs.coral,
                ),
              ),
            ),
          ),
        ),
      ],
      child: ColoredBox(
        color: FnDs.bg,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(
                    // 🔴 아래 띠가 마지막 카드를 가리지 않게 넉넉히 비운다.
                    FnDs.pagePad, 14, FnDs.pagePad, 96),
                children: [
                  const Text(
                    '영수증의 묶음 가격을 낱개로 쪼개\n'
                    '로스와 인건비를 더해 판매가를 계산해요.',
                    style: FnDs.tsSub,
                  ),
                  const SizedBox(height: FnDs.gapM),
                  _CostLinesCard(
                    title: '꽃',
                    addLabel: '꽃 추가',
                    hint: '예) 장미',
                    lines: _flowers,
                    book: book,
                    emptyHint: '꽃을 한 가지 이상 추가해 주세요.',
                    onAdd: () =>
                        setState(() => _flowers.add(_newItem(true))),
                    onRemove: (i) =>
                        setState(() => _flowers.removeAt(i).dispose()),
                    onChanged: _onEdit,
                  ),
                  const SizedBox(height: FnDs.gapS),
                  _CostLinesCard(
                    title: '부자재',
                    addLabel: '부자재 추가',
                    hint: '예) 포장지',
                    lines: _supplies,
                    book: book,
                    emptyHint: '포장지·리본 같은 부자재도 추가해 주세요.',
                    onAdd: () =>
                        setState(() => _supplies.add(_newItem(false))),
                    onRemove: (i) =>
                        setState(() => _supplies.removeAt(i).dispose()),
                    onChanged: _onEdit,
                  ),
                  const SizedBox(height: FnDs.gapS),
                  _CostExtraCard(
                    minutes: _minutes,
                    minuteValue: _minuteValue,
                    hasMinutes: _hasMinutes,
                    lossPick: _lossPick,
                    onLossPick: (i) => setState(() => _lossPick = i),
                    mult: _mult,
                    onMult: (i) => setState(() => _mult = i),
                  ),
                  const SizedBox(height: FnDs.gapS),
                  _CostBreakdownCard(
                    key: _resultKey,
                    out: out,
                    hasMinutes: _hasMinutes,
                  ),
                  const SizedBox(height: FnDs.gapS),
                  _CostPriceCard(
                    out: out,
                    multiplier: CostCalc.multipliers[_mult],
                    hasMinutes: _hasMinutes,
                    round: _round,
                    onRound: _setRound,
                  ),
                  const SizedBox(height: FnDs.gapS),
                  _CostTiersCard(
                    at: at,
                    selected: _mult,
                    hasMinutes: _hasMinutes,
                  ),
                  const SizedBox(height: FnDs.gapS),
                  const Text(
                    '고정비·부가세·카드 수수료 빼기 전 금액이에요.',
                    style: FnDs.tsSub,
                  ),
                ],
              ),
            ),
            // 🔴 셀 품목이 없거나, 결과 카드를 이미 보고 있으면 접는다.
            if (hasItems && !_resultSeen)
              _CostStickyBar(
                out: out,
                hasMinutes: _hasMinutes,
                onTap: _toResult,
              ),
          ],
        ),
      ),
    );
  }
}

/// 화면 맨 아래 붙어 있는 결과 띠. (#214 · #215)
///
/// 🔴 품목·사용 개수·로스·시간·배수 어느 것을 건드려도 **바로** 바뀐다.
///    셀 품목이 없거나 결과 카드가 이미 눈앞에 있으면 아예 띄우지 않는다
///    — 그 판단은 부모가 한다.
class _CostStickyBar extends StatelessWidget {
  const _CostStickyBar({
    required this.out,
    required this.hasMinutes,
    required this.onTap,
  });

  final _CostOut out;

  /// 제작 시간을 적어 주셨는가.
  final bool hasMinutes;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: FnDs.card,
        boxShadow: FnDs.cardShadow,
      ),
      child: SafeArea(
        top: false,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
                FnDs.pagePad, FnDs.gapS, FnDs.pagePad, FnDs.gapS),
            child: Row(
              children: [
                Expanded(
                  child: hasMinutes
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              crossAxisAlignment:
                                  CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                const Text('권장 판매가 ', style: FnDs.tsSub),
                                Text(
                                  CostCalc.won(out.price),
                                  style: const TextStyle(
                                    fontFamily: FnDs.font,
                                    fontSize: FnDs.fontL,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.3,
                                    color: FnDs.coral,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '남는 돈 ${CostCalc.won(out.profit)}',
                              style: FnDs.tsSub,
                            ),
                          ],
                        )
                      : const Text(
                          '제작 시간을 넣어주세요',
                          style: TextStyle(
                            fontFamily: FnDs.font,
                            fontSize: FnDs.fontM,
                            fontWeight: FontWeight.w700,
                            color: FnDs.coral,
                          ),
                        ),
                ),
                const Icon(Icons.keyboard_arrow_up_rounded,
                    size: 22, color: FnDs.sub),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 꽃 / 부자재 카드.
class _CostLinesCard extends StatelessWidget {
  const _CostLinesCard({
    required this.title,
    required this.addLabel,
    required this.hint,
    required this.lines,
    required this.book,
    required this.emptyHint,
    required this.onAdd,
    required this.onRemove,
    required this.onChanged,
  });

  final String title;

  /// `꽃 추가` · `부자재 추가`
  final String addLabel;

  /// 품목명 칸 예시. 꽃은 `예) 장미`, 부자재는 `예) 포장지`.
  final String hint;

  final List<_CostItem> lines;
  final PriceBook book;

  /// 아직 아무것도 못 적었을 때 보여줄 안내.
  final String emptyHint;

  final VoidCallback onAdd;
  final ValueChanged<int> onRemove;
  final VoidCallback onChanged;

  /// 값이 들어 있는 줄만 센다.
  int get _filled => lines.where((e) => e.amount > 0).length;

  double get _sum => lines.fold<double>(0, (acc, e) => acc + e.amount);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(FnDs.cardPad),
      decoration: FnDs.cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: FnDs.tsSection)),
              if (lines.isNotEmpty)
                Text(
                  '$_filled개 품목 · ${CostCalc.won(_sum)}',
                  style: const TextStyle(
                    fontFamily: FnDs.font,
                    fontSize: FnDs.fontS,
                    fontWeight: FontWeight.w700,
                    color: FnDs.title,
                  ),
                ),
            ],
          ),
          if (lines.isEmpty) ...[
            const SizedBox(height: FnDs.gapXs),
            Text(emptyHint, style: FnDs.tsSub),
          ],
          for (var i = 0; i < lines.length; i++) ...[
            const SizedBox(height: FnDs.gapM),
            if (i > 0) ...[
              const Divider(height: 1, thickness: 1, color: FnDs.hair),
              const SizedBox(height: FnDs.gapM),
            ],
            _CostItemRow(
              key: ObjectKey(lines[i]),
              item: lines[i],
              book: book,
              hint: hint,
              onRemove: () => onRemove(i),
              onChanged: onChanged,
            ),
          ],
          const SizedBox(height: FnDs.gapM),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onAdd,
            child: SizedBox(
              height: 32,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.add_rounded, size: 16, color: FnDs.coral),
                  const SizedBox(width: 4),
                  Text(
                    addLabel,
                    style: const TextStyle(
                      fontFamily: FnDs.font,
                      fontSize: FnDs.fontS,
                      fontWeight: FontWeight.w700,
                      color: FnDs.coral,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 줄 안에서 바로 고르는 작은 알약. (#214)
class _AskChip extends StatelessWidget {
  const _AskChip({required this.label, required this.onTap, this.on = false});

  final String label;
  final VoidCallback onTap;
  final bool on;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: on ? FnDs.coral : FnDs.coralFaint,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: FnDs.font,
            fontSize: FnDs.fontXs,
            fontWeight: FontWeight.w700,
            color: on ? FnDs.onCoral : FnDs.coral,
          ),
        ),
      ),
    );
  }
}

/// 숫자 한 칸. 테두리는 **한 겹**, 숫자 키보드, 세 자리 쉼표. (#214 · #215)
class _NumBox extends StatelessWidget {
  const _NumBox({
    required this.controller,
    required this.width,
    this.comma = true,
  });

  final TextEditingController controller;
  final double width;

  /// 적는 동안 쉼표를 넣을까. 사용 개수처럼 작은 수는 그냥 둔다.
  final bool comma;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: 38,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: FnDs.card,
          borderRadius: BorderRadius.circular(FnDs.inputRadius),
          border: Border.all(color: FnDs.line, width: FnDs.inputBorderW),
        ),
        child: Center(
          child: TextField(
            controller: controller,
            maxLines: 1,
            textAlign: TextAlign.right,
            keyboardType: const TextInputType.numberWithOptions(decimal: false),
            inputFormatters: comma
                ? const [_CommaInput()]
                : <TextInputFormatter>[
                    FilteringTextInputFormatter.digitsOnly,
                  ],
            cursorColor: FnDs.coral,
            style: const TextStyle(
              fontFamily: FnDs.font,
              fontSize: FnDs.inputFont,
              fontWeight: FontWeight.w700,
              color: FnDs.title,
            ),
            decoration: const InputDecoration(
              isDense: true,
              border: InputBorder.none,
              focusedBorder: InputBorder.none,
              enabledBorder: InputBorder.none,
              contentPadding: EdgeInsets.zero,
              hintText: '0',
              hintStyle: TextStyle(
                fontFamily: FnDs.font,
                fontSize: FnDs.inputFont,
                color: FnDs.inputHint,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 품목 한 줄. (#213 · #214 · #215)
///
/// ```
///   [ 장미(레드) ]              12,000원  ⊖
///   1단 [ 8,000 ]원 · 10대 ✎
///   사용 [ 15 ]대
/// ```
class _CostItemRow extends StatefulWidget {
  const _CostItemRow({
    super.key,
    required this.item,
    required this.book,
    required this.hint,
    required this.onRemove,
    required this.onChanged,
  });

  final _CostItem item;
  final PriceBook book;

  /// 품목명 칸 예시 문구.
  final String hint;

  final VoidCallback onRemove;
  final VoidCallback onChanged;

  @override
  State<_CostItemRow> createState() => _CostItemRowState();
}

class _CostItemRowState extends State<_CostItemRow> {
  /// 자동완성 목록을 펼칠지.
  bool _open = false;

  @override
  void initState() {
    super.initState();
    widget.item.name.addListener(_onType);
    widget.item.nameFocus.addListener(_onFocus);
  }

  @override
  void dispose() {
    widget.item.name.removeListener(_onType);
    widget.item.nameFocus.removeListener(_onFocus);
    super.dispose();
  }

  void _onType() {
    if (mounted) setState(() => _open = widget.item.nameFocus.hasFocus);
  }

  void _onFocus() {
    if (mounted) setState(() => _open = widget.item.nameFocus.hasFocus);
  }

  /// 자동완성에서 골랐다 — 가격은 영수증 최근 단가, 단위·개수는 기억한 값.
  void _pick(PriceBookEntry e) {
    final l = widget.item;
    l.name.text = e.name;
    l.price.text = CostCalc.comma(e.unitPrice);
    // 영수증에 단위가 적혀 있으면 그대로 골라 둔다.
    l.unit = _CostUnit.parse(e.unit) ??
        _CostUnit.parse(FnCostStore.instance.unitOf(e.name)) ??
        (l.isFlower ? _CostUnit.bunch : _CostUnit.pack);
    final per = FnCostStore.instance.perUnitOf(e.name);
    l.perUnit = per ?? 0;
    l.perKnown = per != null;
    if (!l.u.splits) {
      l.perUnit = 1;
      l.perKnown = true;
    }
    l.nameFocus.unfocus();
    setState(() => _open = false);
    widget.onChanged();
  }

  void _setUnit(_CostUnit u) {
    final l = widget.item;
    setState(() {
      l.unit = u;
      // 쪼개지 않는 단위(장·개)는 더 물어볼 것이 없다.
      if (!u.splits) {
        l.perUnit = 1;
        l.perKnown = true;
      } else {
        l.perKnown = false;
        l.perUnit = 0;
      }
    });
    unawaited(FnCostStore.instance.rememberUnit(l.name.text, u.name));
    widget.onChanged();
  }

  void _setPer(double v) {
    if (v <= 0) return;
    final l = widget.item;
    setState(() {
      l.perUnit = v;
      l.perKnown = true;
    });
    unawaited(FnCostStore.instance.rememberPerUnit(l.name.text, v));
    widget.onChanged();
  }

  /// `직접` · ✎ — 단위와 묶음 개수를 나중에 바꾼다.
  Future<void> _askPer() async {
    final l = widget.item;
    final per = TextEditingController(
        text: l.perUnit > 0 ? CostCalc.comma(l.perUnit) : '');

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: FnDs.card,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => Padding(
        padding: EdgeInsets.fromLTRB(
          FnDs.pagePad,
          FnDs.gapM,
          FnDs.pagePad,
          FnDs.gapM + MediaQuery.viewInsetsOf(sheetCtx).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l.name.text.trim().isEmpty ? '묶음 기준' : l.name.text.trim(),
              style: FnDs.tsSection,
            ),
            const SizedBox(height: FnDs.gapM),
            // 어떻게 사는지도 여기서 바꿀 수 있다.
            const Text('어떻게 사나요?', style: FnDs.tsSub),
            const SizedBox(height: 6),
            StatefulBuilder(
              builder: (_, setSheet) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final u in _CostUnit.values)
                        _AskChip(
                          label: u.big,
                          on: l.unit == u,
                          onTap: () {
                            setSheet(() => l.unit = u);
                            setState(() {});
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: FnDs.gapS),
                  if (l.u.splits)
                    FnNamedField(
                      label: l.u.ask,
                      controller: per,
                      hint: '0',
                      numeric: true,
                      suffix: l.u.sub,
                    ),
                ],
              ),
            ),
            const SizedBox(height: FnDs.gapXs),
            const Text(
              '한 번 넣어 두면 다음에 같은 품목을 고를 때 자동으로 들어가요.',
              style: FnDs.tsSub,
            ),
            const SizedBox(height: FnDs.gapM),
            FnPrimaryButton(
              label: '확인',
              onTap: () => Navigator.of(sheetCtx).pop(),
            ),
          ],
        ),
      ),
    );

    final v = fnNum(per.text);
    per.dispose();
    if (!mounted) return;

    if (!l.u.splits) {
      setState(() {
        l.perUnit = 1;
        l.perKnown = true;
      });
    } else if (v > 0) {
      _setPer(v);
    } else {
      setState(() {});
    }
    unawaited(FnCostStore.instance.rememberUnit(l.name.text, l.u.name));
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.item;
    final hits =
        _open ? widget.book.suggest(l.name.text) : const <PriceBookEntry>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ① 품목명 입력 칸 + 이 품목 금액
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: l.name,
                focusNode: l.nameFocus,
                maxLines: 1,
                cursorColor: FnDs.coral,
                style: const TextStyle(
                  fontFamily: FnDs.font,
                  fontSize: FnDs.fontM,
                  fontWeight: FontWeight.w700,
                  color: FnDs.title,
                ),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                  hintText: widget.hint,
                  hintStyle: const TextStyle(
                    fontFamily: FnDs.font,
                    fontSize: FnDs.fontM,
                    fontWeight: FontWeight.w400,
                    color: FnDs.inputHint,
                  ),
                ),
              ),
            ),
            const SizedBox(width: FnDs.gapXs),
            if (l.ready)
              Text(
                CostCalc.won(l.amount),
                style: const TextStyle(
                  fontFamily: FnDs.font,
                  fontSize: FnDs.fontM,
                  fontWeight: FontWeight.w800,
                  color: FnDs.title,
                ),
              ),
            const SizedBox(width: 4),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onRemove,
              child: const SizedBox(
                height: 28,
                width: 26,
                child: Icon(Icons.remove_circle_outline_rounded,
                    size: 18, color: FnDs.sub),
              ),
            ),
          ],
        ),
        // 자동완성. 적은 글자가 들어간 **내 영수증 품목**만 나온다.
        if (hits.isNotEmpty) ...[
          const SizedBox(height: 6),
          Container(
            decoration: BoxDecoration(
              color: FnDs.card,
              borderRadius: BorderRadius.circular(FnDs.inputRadius),
              border: Border.all(color: FnDs.line),
            ),
            child: Column(
              children: [
                for (final e in hits)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _pick(e),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: FnDs.inputPadH, vertical: 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              e.name,
                              style: const TextStyle(
                                fontFamily: FnDs.font,
                                fontSize: FnDs.fontS,
                                fontWeight: FontWeight.w600,
                                color: FnDs.title,
                              ),
                            ),
                          ),
                          Text(e.label, style: FnDs.tsSub),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: FnDs.gapXs),

        // ② 묶음 가격 — 줄 안에서 바로 고친다.
        Row(
          children: [
            Text('1${l.bigUnit}', style: FnDs.tsSub),
            const SizedBox(width: 6),
            _NumBox(controller: l.price, width: 104),
            const SizedBox(width: 6),
            const Text('원', style: FnDs.tsSub),
            if (l.u.splits && l.perKnown) ...[
              const SizedBox(width: FnDs.gapXs),
              Flexible(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => unawaited(_askPer()),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          '· ${CostCalc.comma(l.perUnit)}${l.u.sub}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: FnDs.tsSub,
                        ),
                      ),
                      const SizedBox(width: 3),
                      const Icon(Icons.edit_outlined,
                          size: 13, color: FnDs.sub),
                    ],
                  ),
                ),
              ),
            ],
            if (!l.u.splits) ...[
              const SizedBox(width: FnDs.gapXs),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => unawaited(_askPer()),
                child: const Icon(Icons.edit_outlined,
                    size: 13, color: FnDs.sub),
              ),
            ],
          ],
        ),

        // ③ 어떻게 사는지 — 부자재는 줄 안에서 바로 고른다. (#215 기본 묶음)
        if (!l.isFlower) ...[
          const SizedBox(height: FnDs.gapXs),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final u in _CostUnit.supplyChoices)
                _AskChip(
                  label: u.big,
                  on: l.unit == u,
                  onTap: () => _setUnit(u),
                ),
            ],
          ),
        ],

        // ④ 묶음 개수를 아직 모른다 — 줄 안에서 바로 여쭙는다.
        if (l.needsPer) ...[
          const SizedBox(height: FnDs.gapXs),
          Text(
            l.u.ask,
            style: const TextStyle(
              fontFamily: FnDs.font,
              fontSize: FnDs.fontS,
              fontWeight: FontWeight.w700,
              color: FnDs.title,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final n in const [5.0, 10.0, 20.0])
                _AskChip(
                  label: '${n.toInt()}${l.u.sub}',
                  onTap: () => _setPer(n),
                ),
              _AskChip(label: '직접', onTap: () => unawaited(_askPer())),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '몇 ${l.u.sub}인지 골라주세요',
            style: const TextStyle(
              fontFamily: FnDs.font,
              fontSize: FnDs.fontXs,
              fontWeight: FontWeight.w700,
              color: FnDs.coral,
            ),
          ),
        ] else ...[
          // ⑤ 사용 개수
          const SizedBox(height: FnDs.gapXs),
          Row(
            children: [
              const Text('사용', style: FnDs.tsSub),
              const SizedBox(width: FnDs.gapXs),
              _NumBox(controller: l.use, width: 80, comma: false),
              const SizedBox(width: 6),
              Text(
                l.countUnit,
                style: const TextStyle(
                  fontFamily: FnDs.font,
                  fontSize: FnDs.fontS,
                  fontWeight: FontWeight.w600,
                  color: FnDs.body,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// 로스 · 제작 시간 · 판매 배수. (#214 · #215)
class _CostExtraCard extends StatelessWidget {
  const _CostExtraCard({
    required this.minutes,
    required this.minuteValue,
    required this.hasMinutes,
    required this.lossPick,
    required this.onLossPick,
    required this.mult,
    required this.onMult,
  });

  final TextEditingController minutes;
  final double minuteValue;

  /// 제작 시간을 적어 주셨는가.
  final bool hasMinutes;

  final int lossPick;
  final ValueChanged<int> onLossPick;
  final int mult;
  final ValueChanged<int> onMult;

  @override
  Widget build(BuildContext context) {
    final wage = GuideCostDsScreen.hourlyWage;
    final labor = wage * minuteValue / 60;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(FnDs.cardPad),
      decoration: FnDs.cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── 로스 ──────────────────────────────────────────
          const Text(
            '꽃 10대 사면 몇 대쯤 버리세요?',
            style: TextStyle(
              fontFamily: FnDs.font,
              fontSize: FnDs.fontS,
              fontWeight: FontWeight.w700,
              color: FnDs.title,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var i = 0; i < _lossChoices.length; i++)
                _AskChip(
                  label: _lossChoices[i].$1,
                  on: i == lossPick,
                  onTap: () => onLossPick(i),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '로스율 ${_lossChoices[lossPick].$2.toInt()}% · 꽃마다 금액 기준으로 적용',
            style: FnDs.tsSub,
          ),
          const SizedBox(height: FnDs.gapM),

          // ── 제작 시간 ─────────────────────────────────────
          // 🔴 #215 기본값을 두지 않는다. 늘 빈칸에서 시작한다.
          const Text(
            '몇 분 걸려요?',
            style: TextStyle(
              fontFamily: FnDs.font,
              fontSize: FnDs.fontS,
              fontWeight: FontWeight.w700,
              color: FnDs.title,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              _NumBox(controller: minutes, width: 92, comma: false),
              const SizedBox(width: 6),
              const Text('분', style: FnDs.tsSub),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final m in _minuteChoices)
                _AskChip(
                  label: m >= 60 ? '${m ~/ 60}시간' : '$m분',
                  on: hasMinutes && minuteValue.round() == m,
                  onTap: () => minutes.text = '$m',
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            hasMinutes
                ? '시급 ${CostCalc.won(wage)} × ${minuteValue.round()}분 '
                    '= ${CostCalc.won(labor)}'
                : '제작 시간을 넣어주세요',
            style: hasMinutes
                ? FnDs.tsSub
                : const TextStyle(
                    fontFamily: FnDs.font,
                    fontSize: FnDs.fontXs,
                    fontWeight: FontWeight.w700,
                    color: FnDs.coral,
                  ),
          ),
          const SizedBox(height: FnDs.gapM),

          // ── 판매 배수 ─────────────────────────────────────
          const Text('판매 배수', style: FnDs.tsSub),
          const SizedBox(height: 6),
          Row(
            children: [
              for (var i = 0; i < CostCalc.multipliers.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: SizedBox(
                    height: 32,
                    child: FnPill(
                      label:
                          CostCalc.multiplierLabel(CostCalc.multipliers[i]),
                      selected: i == mult,
                      onTap: () => onMult(i),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// 원가 구성 — 네 줄 + 총원가.
class _CostBreakdownCard extends StatelessWidget {
  const _CostBreakdownCard({
    super.key,
    required this.out,
    required this.hasMinutes,
  });

  final _CostOut out;

  /// 제작 시간을 적어 주셨는가. 비었으면 인건비·총원가 자리를 비워 둔다.
  final bool hasMinutes;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(FnDs.cardPad),
      decoration: FnDs.cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('원가 구성', style: FnDs.tsSection),
          const SizedBox(height: FnDs.gapM),
          _CostRow(label: '꽃', value: CostCalc.won(out.flower)),
          const SizedBox(height: FnDs.gapS),
          _CostRow(label: '부자재', value: CostCalc.won(out.supplies)),
          const SizedBox(height: FnDs.gapS),
          _CostRow(label: '로스', value: CostCalc.won(out.loss)),
          const SizedBox(height: FnDs.gapS),
          _CostRow(
            label: '인건비',
            value: hasMinutes ? CostCalc.won(out.labor) : '제작 시간을 넣어주세요',
            muted: !hasMinutes,
          ),
          const SizedBox(height: FnDs.gapS),
          const Divider(height: 1, thickness: 1, color: FnDs.hair),
          const SizedBox(height: FnDs.gapS),
          _CostRow(
            label: '총원가',
            value: hasMinutes ? CostCalc.won(out.totalCost) : '제작 시간을 넣어주세요',
            strong: true,
            muted: !hasMinutes,
          ),
        ],
      ),
    );
  }
}

/// 왼쪽 이름 · 오른쪽 금액 한 줄.
class _CostRow extends StatelessWidget {
  const _CostRow({
    required this.label,
    required this.value,
    this.strong = false,
    this.muted = false,
  });

  final String label;
  final String value;
  final bool strong;

  /// 아직 셀 수 없어 안내만 적는 줄. 작고 코랄로 적는다.
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontFamily: FnDs.font,
              fontSize: FnDs.fontS,
              fontWeight: strong ? FontWeight.w700 : FontWeight.w400,
              color: strong ? FnDs.title : FnDs.body,
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontFamily: FnDs.font,
            fontSize: muted ? FnDs.fontXs : FnDs.fontM,
            fontWeight: FontWeight.w700,
            color: muted ? FnDs.coral : FnDs.title,
          ),
        ),
      ],
    );
  }
}

/// 권장 판매가 — 가운데 큰 숫자 + 반올림 단위. (#215)
class _CostPriceCard extends StatelessWidget {
  const _CostPriceCard({
    required this.out,
    required this.multiplier,
    required this.hasMinutes,
    required this.round,
    required this.onRound,
  });

  final _CostOut out;
  final double multiplier;
  final bool hasMinutes;

  /// 고른 반올림 단위.
  final int round;
  final ValueChanged<int> onRound;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(FnDs.cardPad),
      decoration: BoxDecoration(
        // 가장 중요한 숫자라 바탕을 연한 코랄로 깔았다.
        color: FnDs.coralFaint,
        borderRadius: BorderRadius.circular(FnDs.cardRadius),
      ),
      child: Column(
        children: [
          // ── 반올림 단위 ───────────────────────────────────
          Row(
            children: [
              const Text('판매가 단위', style: FnDs.tsSub),
              const Spacer(),
              for (final v in _roundChoices) ...[
                if (v != _roundChoices.first) const SizedBox(width: 6),
                _AskChip(
                  label: '${CostCalc.comma(v.toDouble())}원',
                  on: v == round,
                  onTap: () => onRound(v),
                ),
              ],
            ],
          ),
          const SizedBox(height: FnDs.gapS),
          if (!hasMinutes)
            const Text(
              '제작 시간을 넣어주세요',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: FnDs.font,
                fontSize: FnDs.fontM,
                fontWeight: FontWeight.w800,
                color: FnDs.coral,
              ),
            )
          else ...[
            Text(
              '최소 판매가 ${CostCalc.won(out.floorPrice)} · 이 아래로 팔면 손해',
              textAlign: TextAlign.center,
              style: FnDs.tsSub,
            ),
            const SizedBox(height: FnDs.gapS),
            const Text('권장 판매가', style: FnDs.tsSub),
            const SizedBox(height: FnDs.gap2xs),
            Text(
              CostCalc.won(out.price),
              style: const TextStyle(
                fontFamily: FnDs.font,
                fontSize: FnDs.font2xl,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: FnDs.coral,
              ),
            ),
            const SizedBox(height: FnDs.gap2xs),
            Text(
              '재료비 ${CostCalc.multiplierLabel(multiplier)} + 인건비 '
              '· ${CostCalc.comma(round.toDouble())}원 단위 반올림',
              textAlign: TextAlign.center,
              style: FnDs.tsSub,
            ),
            const SizedBox(height: FnDs.gapM),
            const Divider(height: 1, thickness: 1, color: FnDs.hair),
            const SizedBox(height: FnDs.gapS),
            _CostRow(label: '마진율', value: CostCalc.pct(out.rate)),
            const SizedBox(height: FnDs.gapXs),
            _CostRow(label: '남는 돈', value: CostCalc.won(out.profit)),
          ],
        ],
      ),
    );
  }
}

/// 가격대 제안 — 고를 수 있는 배수마다 한 줄.
///
/// 🔴 배수 목록을 따로 적어 두지 않고 [CostCalc.multipliers] 를 그대로 쓴다.
///    두 군데 적어 두면 배수를 바꿀 때 한쪽만 고치게 된다.
class _CostTiersCard extends StatelessWidget {
  const _CostTiersCard({
    required this.at,
    required this.selected,
    required this.hasMinutes,
  });

  /// 배수 하나로 다시 셈한다. 화면에서 또 나누면 위 카드와 어긋난다.
  final _CostOut Function(double) at;

  /// 지금 고른 배수. 이 줄만 코랄로 칠한다.
  final int selected;

  final bool hasMinutes;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(FnDs.cardPad),
      decoration: FnDs.cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('가격대 제안', style: FnDs.tsSection),
          const SizedBox(height: FnDs.gapM),
          if (!hasMinutes)
            const Text(
              '제작 시간을 넣어주세요',
              style: TextStyle(
                fontFamily: FnDs.font,
                fontSize: FnDs.fontS,
                fontWeight: FontWeight.w700,
                color: FnDs.coral,
              ),
            )
          else
            for (var i = 0; i < CostCalc.multipliers.length; i++) ...[
              if (i > 0) const SizedBox(height: FnDs.gapS),
              Builder(builder: (_) {
                final m = CostCalc.multipliers[i];
                final o = at(m);
                final on = i == selected;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            CostCalc.multiplierLabel(m),
                            style: TextStyle(
                              fontFamily: FnDs.font,
                              fontSize: FnDs.fontM,
                              fontWeight: FontWeight.w700,
                              color: on ? FnDs.coral : FnDs.title,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '남는 돈 ${CostCalc.won(o.profit)} · '
                            '마진 ${CostCalc.pct(o.rate)}',
                            style: FnDs.tsSub,
                          ),
                        ],
                      ),
                    ),
                    Text(
                      CostCalc.won(o.price),
                      style: TextStyle(
                        fontFamily: FnDs.font,
                        fontSize: FnDs.fontM,
                        fontWeight: FontWeight.w700,
                        // 지금 고른 배수만 눈에 띄게 한다.
                        color: on ? FnDs.coral : FnDs.title,
                      ),
                    ),
                  ],
                );
              }),
            ],
        ],
      ),
    );
  }
}

/// 예산 검토 — 시장 **전날** 사입 리스트를 적는 화면. (시안 #179)
///
/// ## 배치 (시안 순서)
///
/// ```
///   [←] 예산 검토
///   사입 목록을 적으면 직전 영수증 단가로 예상 예산을 계산해요.
///   이번 사입 한도와 비교해 남은 금액도 확인하세요.
///   ┌ 날짜 [2026.07.24 (금)]  목적 [주말 부케 3건 대비]  ┐ _BudgetHeadCard
///   ( 자주 산 품목 6개 )                                   _BudgetFreqRow
///   ┌ 사입 리스트 — 품목명/수량/단가 … + 항목 추가        ┐ _BudgetItemsCard
///   ┌ 예상 사입 예산  274,000원                           ┐ _BudgetTotalCard
///   ┌ 이번 사입 한도 [400,000원] ▇▇▇░ 남은 예산 126,000원 ┐ _BudgetCapCard
///   [ 사입 리스트 저장 ]
/// ```
///
/// ## 어디까지 되나
///
/// * 적는 즉시 **예상 예산·남은 예산이 다시 계산된다.**
/// * 품목명을 적으면 내 영수증 품목이 자동완성으로 뜨고, 고르면 **가장 최근
///   단가**와 그 **영수증 날짜**(`10/24 기준`)가 함께 채워진다.
/// * 한도를 넘으면 빨간 글씨로 **얼마나 넘었는지** 알려 준다.
/// * 저장하면 [PurchaseList] 한 건이 된다. 같은 것을 사입 메모장이 이어 쓴다.
///
/// 🔴 입력칸·자동완성·항목 추가는 원가 계산기와 **같은 조각**을 쓴다
///    (`fn_purchase_parts.dart`). 사장님 지시: "원가 계산기 컴포넌트 그대로".
class GuideBudgetDsScreen extends StatefulWidget {
  const GuideBudgetDsScreen({
    super.key,
    this.priceBook,
    this.initial,
    this.frequent,
  });

  /// 영수증에서 뽑은 품목별 최근 단가.
  ///
  /// 🔴 비워 두면 화면이 스스로 `ReceiptProvider` 에서 만든다. 테스트에서
  ///    Provider 없이 띄울 수 있게 열어 두었다. (원가 계산기와 같은 방식)
  final PriceBook? priceBook;

  /// 이어서 고칠 리스트. 없으면 새로 만든다.
  /// ("이 리스트로 새로 만들기" 가 복사본을 넘겨 준다)
  final PurchaseList? initial;

  /// 자주 산 품목. 비워 두면 영수증에서 뽑는다.
  final List<PriceBookEntry>? frequent;

  @override
  State<GuideBudgetDsScreen> createState() => _GuideBudgetDsScreenState();
}

class _GuideBudgetDsScreenState extends State<GuideBudgetDsScreen> {
  late PurchaseList _list;

  final List<FnLineCtrl> _lines = [];
  final _purpose = TextEditingController();

  DateTime _date = DateTime.now();

  @override
  void initState() {
    super.initState();
    final given = widget.initial;
    // 🔴 #217 정한 적 없는 기본 한도(40만 원)를 끼워 넣지 않는다.
    //    한도는 `FnBudgetCapStore` 한 곳에서만 읽고 쓴다 — 허브와 같은 값이다.
    _list = given ?? PurchaseListService.instance.draft();
    _date = _list.date;
    _purpose.text = _list.purpose;

    if (_list.items.isEmpty) {
      _lines.add(_newLine());
    } else {
      for (final it in _list.items) {
        final c = _newLine();
        c.fill(
          itemName: it.name,
          quantity: it.qty,
          unitPrice: it.unitPrice,
          unitLabel: it.unit,
          basis: it.basisDate,
        );
        _lines.add(c);
      }
    }
    _purpose.addListener(_redraw);
    // 🔴 한도가 바뀜면 바로 다시 그린다. 허브와 같은 값을 본다.
    FnBudgetCapStore.instance.addListener(_redraw);
    unawaited(FnBudgetCapStore.instance.ensureLoaded());
  }

  @override
  void dispose() {
    for (final l in _lines) {
      l.dispose();
    }
    _purpose
      ..removeListener(_redraw)
      ..dispose();
    FnBudgetCapStore.instance.removeListener(_redraw);
    super.dispose();
  }

  void _redraw() {
    if (mounted) setState(() {});
  }

  FnLineCtrl _newLine() => FnLineCtrl(onChanged: _redraw);

  PriceBook _book() {
    final given = widget.priceBook;
    if (given != null) return given;
    try {
      return PriceBook.fromReceipts(
          context.watch<ReceiptProvider>().allReceipts);
    } catch (_) {
      return PriceBook.empty;
    }
  }

  /// 자주 산 품목 — 최근 3개월에 **많이 산 순**으로 여섯 개.
  List<PriceBookEntry> _frequent() {
    final given = widget.frequent;
    if (given != null) return given;
    try {
      return PurchaseListService.frequentItems(
          context.watch<ReceiptProvider>().allReceipts);
    } catch (_) {
      return const <PriceBookEntry>[];
    }
  }

  double get _planned =>
      _lines.fold<double>(0, (acc, e) => acc + e.amount);

  /// 이번 사입 한도. 정한 적이 없으면 0. (#217)
  double get _capValue => FnBudgetCapStore.instance.cap;

  /// 값이 들어 있는 줄만 센다. 빈 줄은 품목이 아니다.
  int get _filled => _lines.where((e) => e.amount > 0).length;

  /// 자주 산 품목을 눌렀을 때 — 한 줄을 더한다.
  ///
  /// 🔴 이미 적어 둔 품목을 또 누르면 **줄을 늘리지 않고** 그 줄로 안내한다.
  ///    같은 품목이 두 줄이 되면 합계가 두 번 더해진다.
  void _addFrequent(PriceBookEntry e) {
    final already = _lines.indexWhere(
        (l) => l.name.text.trim() == e.name);
    if (already >= 0) {
      showFnToast(context, '이미 적어 두셨어요.');
      return;
    }
    // 빈 줄이 있으면 그 줄을 채운다. 없으면 새로 만든다.
    final blank = _lines.indexWhere(
        (l) => l.name.text.trim().isEmpty && l.amount == 0);
    final target = blank >= 0 ? _lines[blank] : _newLine();
    target.fill(
      itemName: e.name,
      unitPrice: e.unitPrice,
      unitLabel: e.unit,
      basis: e.date,
    );
    setState(() {
      if (blank < 0) _lines.add(target);
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      // 지난 사입을 뒤늦게 적을 수도 있어서 과거도 연다.
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2),
      locale: const Locale('ko'),
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  /// 적은 것을 [PurchaseList] 에 옮겨 담는다.
  PurchaseList _collect() {
    _list
      ..date = _date
      ..purpose = _purpose.text.trim()
      ..budgetCap = _capValue
      ..items = [
        for (final l in _lines)
          if (l.name.text.trim().isNotEmpty || l.amount > 0)
            PurchaseItem(
              name: l.name.text.trim(),
              qty: fnNum(l.qty.text),
              unitPrice: fnNum(l.price.text),
              unit: l.unit,
              basisDate: l.basisDate,
            ),
      ];
    return _list;
  }

  /// 저장하는 동안 버튼을 돌린다. 두 번 눌러 두 건이 되는 걸 막는다.
  bool _saving = false;

  Future<void> _save() async {
    if (_saving) return;
    final list = _collect();
    if (list.items.isEmpty) {
      showFnToast(context, '살 꽃을 한 가지 이상 적어 주세요.',
          type: FnToastType.warning);
      return;
    }

    setState(() => _saving = true);
    // 🔴 자동 저장(4초)을 기다리지 않고 **지금** 쓴다. 사장님 지시(#188):
    //    "저장이 끝날 때까지 기다렸다가 이동".
    final ok = await PurchaseListService.instance.saveNow(list);
    if (!mounted) return;
    setState(() => _saving = false);

    if (!ok) {
      // 🔴 실패하면 **이동하지 않는다.** 예전에는 저장이 조용히 실패해도
      //    넘어가서, 빈 목록을 보고서야 사라진 걸 알았다(#188 버그).
      showFnToast(context, '저장하지 못했어요. 다시 눌러 주세요',
          type: FnToastType.error);
      return;
    }

    showFnToast(context, '저장했어요', type: FnToastType.success);
    _openSaved(list);
  }

  /// 저장된 사입 리스트로 넘어간다. 방금 저장한 것이 펼쳐진 채 맨 위에 온다.
  ///
  /// 🔴 `pushReplacement` 다. 뒤로 가기를 눌렀을 때 방금 저장한 입력
  ///    화면으로 돌아가면, 또 저장해서 같은 리스트가 둘이 된다.
  ///
  /// 🔴 사입 메모장 연동은 다음 작업이다. (사장님 지시 #187)
  void _openSaved(PurchaseList list) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => SavedListsDsScreen(openId: list.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final book = _book();
    final freq = _frequent();
    final planned = _planned;
    final cap = _capValue;
    final left = cap - planned;
    final over = cap > 0 && planned > cap;

    return FnShell(
      navTitle: '예산 검토',
      bg: FnDs.bg,
      onBack: () {
        // 나가기 전에 적어 둔 것을 올린다. 꽃시장에서 다시 켜도 남아 있게.
        unawaited(PurchaseListService.instance.flush());
        Navigator.of(context).pop();
      },
      child: ColoredBox(
        color: FnDs.bg,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
              FnDs.pagePad, 14, FnDs.pagePad, FnDs.gapXl),
          children: [
            const Text(
              '사입 목록을 적으면 직전 영수증 단가로 예상 예산을 계산해요.\n'
              '이번 사입 한도와 비교해 남은 금액도 확인하세요.',
              style: FnDs.tsSub,
            ),
            const SizedBox(height: FnDs.gapM),
            _BudgetHeadCard(
              date: _date,
              purpose: _purpose,
              onPickDate: _pickDate,
            ),
            if (freq.isNotEmpty) ...[
              const SizedBox(height: FnDs.gapS),
              _BudgetFreqRow(items: freq, onTap: _addFrequent),
            ],
            const SizedBox(height: FnDs.gapS),
            _BudgetItemsCard(
              lines: _lines,
              book: book,
              filled: _filled,
              total: planned,
              onAdd: () => setState(() => _lines.add(_newLine())),
              onRemove: (i) => setState(() => _lines.removeAt(i).dispose()),
              onChanged: _redraw,
            ),
            const SizedBox(height: FnDs.gapS),
            _BudgetTotalCard(total: planned, count: _filled),
            const SizedBox(height: FnDs.gapS),
            _BudgetCapCard(
              capValue: cap,
              planned: planned,
              left: left,
              over: over,
              onEditCap: () => unawaited(fnEditBudgetCap(context)),
            ),
            const SizedBox(height: FnDs.gapM),
            FnPrimaryButton(
              label: '사입 리스트 저장',
              busy: _saving,
              // 🔴 품목이 하나도 없으면 흐리게. 사장님 지시(#188).
              //    눌리는데 아무 일도 안 나는 버튼이 제일 답답하다.
              onTap: _filled == 0 ? null : _save,
            ),
            if (_filled == 0) ...[
              const SizedBox(height: FnDs.gapXs),
              const Text(
                '살 꽃을 한 가지 이상 적어 주세요',
                textAlign: TextAlign.center,
                style: FnDs.tsSub,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 날짜 + 목적.
class _BudgetHeadCard extends StatelessWidget {
  const _BudgetHeadCard({
    required this.date,
    required this.purpose,
    required this.onPickDate,
  });

  final DateTime date;
  final TextEditingController purpose;
  final VoidCallback onPickDate;

  static const _dow = ['월', '화', '수', '목', '금', '토', '일'];

  String get _label =>
      '${date.year}.${date.month.toString().padLeft(2, '0')}.'
      '${date.day.toString().padLeft(2, '0')} '
      '(${_dow[date.weekday - 1]})';

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(FnDs.cardPad),
      decoration: FnDs.cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('사입 날짜', style: FnDs.tsSub),
          const SizedBox(height: 6),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onPickDate,
            child: Container(
              height: FnDs.inputH,
              padding:
                  const EdgeInsets.symmetric(horizontal: FnDs.inputPadH),
              decoration: BoxDecoration(
                color: FnDs.card,
                borderRadius: BorderRadius.circular(FnDs.inputRadius),
                border:
                    Border.all(color: FnDs.line, width: FnDs.inputBorderW),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _label,
                      style: const TextStyle(
                        fontFamily: FnDs.font,
                        fontSize: FnDs.inputFont,
                        color: FnDs.title,
                      ),
                    ),
                  ),
                  const Icon(Icons.calendar_today_outlined,
                      size: 16, color: FnDs.sub),
                ],
              ),
            ),
          ),
          const SizedBox(height: FnDs.gapS),
          FnNamedField(
            label: '목적',
            controller: purpose,
            hint: '예) 주말 부케 3건 대비',
          ),
        ],
      ),
    );
  }
}

/// 자주 산 품목 — 눌러서 한 줄 추가.
class _BudgetFreqRow extends StatelessWidget {
  const _BudgetFreqRow({required this.items, required this.onTap});

  final List<PriceBookEntry> items;
  final ValueChanged<PriceBookEntry> onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('자주 산 품목', style: FnDs.tsSub),
        const SizedBox(height: 6),
        SizedBox(
          height: 34,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(width: FnDs.gapXs),
            itemBuilder: (_, i) => FnPill(
              label: items[i].name,
              // 고르는 버튼이지 켜고 끄는 버튼이 아니라 항상 꺼진 모양이다.
              selected: false,
              icon: Icons.add_rounded,
              onTap: () => onTap(items[i]),
            ),
          ),
        ),
      ],
    );
  }
}

/// 사입 리스트 — 품목 줄과 항목 추가.
class _BudgetItemsCard extends StatelessWidget {
  const _BudgetItemsCard({
    required this.lines,
    required this.book,
    required this.filled,
    required this.total,
    required this.onAdd,
    required this.onRemove,
    required this.onChanged,
  });

  final List<FnLineCtrl> lines;
  final PriceBook book;
  final int filled;
  final double total;
  final VoidCallback onAdd;
  final ValueChanged<int> onRemove;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(FnDs.cardPad),
      decoration: FnDs.cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: Text('사입 리스트', style: FnDs.tsSection)),
              Text(
                '$filled개 품목 · ${CostCalc.won(total)}',
                style: const TextStyle(
                  fontFamily: FnDs.font,
                  fontSize: FnDs.fontS,
                  fontWeight: FontWeight.w700,
                  color: FnDs.title,
                ),
              ),
            ],
          ),
          if (filled == 0) ...[
            const SizedBox(height: FnDs.gapXs),
            const Text('살 꽃을 한 가지 이상 적어 주세요.', style: FnDs.tsSub),
          ],
          const SizedBox(height: FnDs.gapM),
          for (var i = 0; i < lines.length; i++) ...[
            if (i > 0) ...[
              const SizedBox(height: FnDs.gapM),
              const Divider(height: 1, thickness: 1, color: FnDs.hair),
              const SizedBox(height: FnDs.gapM),
            ],
            // 🔴 예산 검토만 큰 칸(높이 56·글자 L)을 쓴다. 원가 계산기는
            //    `FnItemLineRow` 그대로다. (사장님 지시 #187)
            FnBigItemLineRow(
              line: lines[i],
              book: book,
              // 줄이 하나뿐이면 지우지 못하게 한다. 빈 카드가 되면
              // 무엇을 해야 할지 알 수 없다.
              onRemove: lines.length > 1 ? () => onRemove(i) : null,
              onChanged: onChanged,
            ),
          ],
          const SizedBox(height: FnDs.gapM),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onAdd,
            child: const SizedBox(
              height: 32,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_rounded, size: 16, color: FnDs.coral),
                  SizedBox(width: 4),
                  Text(
                    '항목 추가',
                    style: TextStyle(
                      fontFamily: FnDs.font,
                      fontSize: FnDs.fontS,
                      fontWeight: FontWeight.w700,
                      color: FnDs.coral,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 예상 사입 예산 — 가운데 큰 숫자.
class _BudgetTotalCard extends StatelessWidget {
  const _BudgetTotalCard({required this.total, required this.count});

  final double total;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(FnDs.cardPad),
      decoration: BoxDecoration(
        color: FnDs.coralFaint,
        borderRadius: BorderRadius.circular(FnDs.cardRadius),
      ),
      child: Column(
        children: [
          const Text('예상 사입 예산', style: FnDs.tsSub),
          const SizedBox(height: FnDs.gap2xs),
          Text(
            CostCalc.won(total),
            style: const TextStyle(
              fontFamily: FnDs.font,
              fontSize: FnDs.font2xl,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              color: FnDs.coral,
            ),
          ),
          const SizedBox(height: FnDs.gap2xs),
          Text('$count개 품목 · 직전 영수증 단가 기준', style: FnDs.tsSub),
        ],
      ),
    );
  }
}

/// 이번 사입 한도 + 남은 예산. (#217 글자를 눌러 바로 고친다)
///
/// 🔴 입력칸을 없앴다. 전에는 칸에 `400,000` 이 미리 박혀 있어서,
///    한도 하나 바꾸려면 0 을 세어 가며 지우고 다시 쳐야 했다. 이제는
///    한도 글자를 누르면 작은 창이 올라와 만 원 단위로 적는다.
class _BudgetCapCard extends StatelessWidget {
  const _BudgetCapCard({
    required this.capValue,
    required this.planned,
    required this.left,
    required this.over,
    required this.onEditCap,
  });

  final double capValue;
  final double planned;
  final double left;
  final bool over;

  /// 한도 글자를 눌렀을 때.
  final VoidCallback onEditCap;

  bool get _hasCap => capValue > 0;

  @override
  Widget build(BuildContext context) {
    // 막대 비율. 한도가 0 이면 안 그린다(0 으로 나눌 수 없다).
    final ratio = _hasCap ? (planned / capValue).clamp(0.0, 1.0) : 0.0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(FnDs.cardPad),
      decoration: FnDs.cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onEditCap,
            child: Row(
              children: [
                const Expanded(
                  child: Text('이번 사입 한도', style: FnDs.tsSub),
                ),
                if (_hasCap)
                  Text(
                    CostCalc.won(capValue),
                    style: const TextStyle(
                      fontFamily: FnDs.font,
                      fontSize: FnDs.fontM,
                      fontWeight: FontWeight.w700,
                      color: FnDs.title,
                    ),
                  )
                else
                  const Text(
                    '한도 정하기',
                    style: TextStyle(
                      fontFamily: FnDs.font,
                      fontSize: FnDs.fontS,
                      fontWeight: FontWeight.w700,
                      color: FnDs.coral,
                    ),
                  ),
                const SizedBox(width: 2),
                const Icon(Icons.chevron_right_rounded,
                    size: 16, color: FnDs.chevron),
              ],
            ),
          ),
          // 🔴 한도를 안 정하셨으면 여기서 끝낸다. 0 을 바탕으로 그린
          //    막대는 늘 꽉 차 보여서 "넘었다" 는 착각을 준다(#217).
          if (_hasCap) ...[
            const SizedBox(height: FnDs.gapM),
            _guideBar(ratio.toDouble(), 8,
                color: over ? FnDs.negative : FnDs.coral),
            const SizedBox(height: FnDs.gapS),
            Row(
              children: [
                Expanded(
                  child: Text(
                    over ? '한도 초과' : '남은 예산',
                    style: const TextStyle(
                      fontFamily: FnDs.font,
                      fontSize: FnDs.fontM,
                      fontWeight: FontWeight.w700,
                      color: FnDs.title,
                    ),
                  ),
                ),
                Text(
                  CostCalc.won(left.abs()),
                  style: TextStyle(
                    fontFamily: FnDs.font,
                    fontSize: FnDs.fontM,
                    fontWeight: FontWeight.w700,
                    // 넘겼으면 빨간색. 사장님 지시.
                    color: over ? FnDs.negative : FnDs.coral,
                  ),
                ),
              ],
            ),
            if (over) ...[
              const SizedBox(height: FnDs.gapXs),
              Text(
                '한도보다 ${CostCalc.won(left.abs())} 많아요',
                style: const TextStyle(
                  fontFamily: FnDs.font,
                  fontSize: FnDs.fontS,
                  fontWeight: FontWeight.w600,
                  color: FnDs.negative,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════
// 공통 소품
// ═══════════════════════════════════════════════════════════════════════
/// 🔴 #209 에서 시세 트래커를 '구매한 꽃값 추이' 로 바꾸면서 부르는
///    곳이 없어졌다. Pro 안내 모양을 다시 쓸 자리가 있어 남겨 둔다.
// ignore: unused_element
class _Pro extends StatelessWidget {
  const _Pro({required this.title, required this.desc});
  final String title;
  final String desc;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: FnCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title,
                  textAlign: TextAlign.center,
                  style: _t15.copyWith(
                      fontSize: 18, fontWeight: FontWeight.w700, height: 1.4)),
              const SizedBox(height: 12),
              Text(desc,
                  textAlign: TextAlign.center,
                  style: _t14.copyWith(
                      color: FnColors.labelAlternative, height: 1.6)),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: FnColors.primaryNormal,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('닫기'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const _t13 = TextStyle(
    fontFamily: 'Pretendard', fontSize: 13, color: FnColors.labelNormal);
const _t14 = TextStyle(
    fontFamily: 'Pretendard', fontSize: 14, color: FnColors.labelNormal);
const _t15 = TextStyle(
    fontFamily: 'Pretendard', fontSize: 15, color: FnColors.labelNormal);

// ═══════════════════════════════════════════════════════════════════════
// item-spend — 품목별 지출 분석 (#184)
// ═══════════════════════════════════════════════════════════════════════
/// 품목별 지출 분석 — 한 달 매입을 품목군과 절화 품목으로 쪼개 본다.
///
/// ## 배치 (시안 순서)
///
/// ```
///   [←] 품목별 지출 분석
///   ┌ ‹ 2026년 7월 ›                              ┐ _ItemGroupCard
///   │        ◯ 총 지출 305만원                    │
///   │ 절화(꽃)  면세 · 68.0%        2,074,000원    │
///   │ 부자재    과세 · 20.0%          610,000원    │
///   └ …                                           ┘
///   ┌ 절화(꽃) 품목별 매입                         ┐ _CutFlowerCard
///   │ 7월 2,074,000원 · 지난달 대비 +17.0%          │
///   │ 장미(레드)              720,000원            │
///   │ 90단 · +29.0%   ▇▇▇▇▇▇▇▇▇▇                  │
///   └ …                                           ┘
///   ┌ ■ 데이터 분석                                ┐ _ItemNoteCard
///   └ 정해진 문장 틀 + 계산값                       ┘
///   면세·과세 표시는 품목 분류 기준 참고용이에요…
/// ```
///
/// 🔴 셈은 이 파일에서 하지 않는다. [ItemSpend] 가 한다. 화면에서 또
///    나누면 도넛의 68.0% 와 문장 속 68.0% 가 어긋난다.
///
/// 🔴 데이터 분석 문장은 **AI 가 쓰지 않는다.** 정해진 네 가지 틀에
///    계산값만 끼워 넣는다. 사장님 지시(#184).
class ItemSpendDsScreen extends StatefulWidget {
  const ItemSpendDsScreen({super.key, this.receipts, this.now});

  /// 미리 넣어 줄 영수증. 비워 두면 내 영수증을 쓴다.
  ///
  /// 🔴 테스트에서 Provider 없이 띄우려고 열어 두었다. (월별 인사이트와 같은 방식)
  final List<ReceiptModel>? receipts;

  /// '오늘'을 바꿔 끼울 수 있게 둔다. 테스트에서 달을 고정한다.
  final DateTime? now;

  @override
  State<ItemSpendDsScreen> createState() => _ItemSpendDsScreenState();
}

class _ItemSpendDsScreenState extends State<ItemSpendDsScreen> {
  /// 보고 있는 달. null 이면 이번 달.
  DateTime? _month;

  /// 도넛에서 누른 칸.
  int? _slice;

  List<ReceiptModel> _receipts() {
    final given = widget.receipts;
    if (given != null) return given;
    try {
      return context.watch<ReceiptProvider>().allReceipts;
    } catch (_) {
      // Provider 가 없는 자리(테스트 등)에서는 빈 목록으로 본다.
      return const [];
    }
  }

  void _step(int delta) {
    final n = widget.now ?? DateTime.now();
    final cur = _month ?? DateTime(n.year, n.month);
    final next = DateTime(cur.year, cur.month + delta);
    // 아직 오지 않은 달은 볼 게 없다.
    if (next.isAfter(DateTime(n.year, n.month))) return;
    setState(() {
      _month = next;
      _slice = null;
    });
  }

  /// 루트로 나간 뒤 스캔 탭을 연다. (#113 과 같은 방식)
  void _goScan() {
    FnTabIntent.request('scan');
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.now ?? DateTime.now();
    final rep = ItemSpend.build(
      _receipts(),
      month: _month,
      now: widget.now,
    );
    final atNow = rep.month.year == n.year && rep.month.month == n.month;

    return FnShell(
      navTitle: '품목별 지출 분석',
      bg: FnDs.bg,
      onBack: () => Navigator.of(context).pop(),
      child: ColoredBox(
        color: FnDs.bg,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
              FnDs.pagePad, 14, FnDs.pagePad, FnDs.gapXl),
          children: [
            _ItemGroupCard(
              report: rep,
              activeSlice: _slice,
              canNext: !atNow,
              onPrev: () => _step(-1),
              onNext: () => _step(1),
              onSlice: (i) => setState(() => _slice = _slice == i ? null : i),
            ),
            if (rep.isEmpty) ...[
              const SizedBox(height: FnDs.gapM),
              FnPrimaryButton(label: '영수증 스캔하기', onTap: _goScan),
            ] else ...[
              if (rep.rows.isNotEmpty) ...[
                const SizedBox(height: FnDs.gapM),
                _CutFlowerCard(report: rep),
              ],
              if (rep.notes.isNotEmpty) ...[
                const SizedBox(height: FnDs.gapM),
                _ItemNoteCard(notes: rep.notes),
              ],
            ],
            const SizedBox(height: FnDs.gapM),
            const Text(
              ItemSpendReport.taxNote,
              textAlign: TextAlign.center,
              style: FnDs.tsSub,
            ),
          ],
        ),
      ),
    );
  }
}

/// 품목군 네 가지 색. 도넛과 그 아래 줄이 **같은 순서**로 쓴다.
///
/// 🔴 품목군 순서(절화·부자재·화분·식물·기타)에 맞춰 고정한다. 금액 순으로
///    색을 돌리면 달이 바뀔 때마다 절화 색이 달라져서 못 알아본다.
const Map<ItemGroup, Color> _groupColor = {
  ItemGroup.cutFlower: FnDs.coral,
  ItemGroup.supply: Color(0xFFFFB9A3),
  ItemGroup.plant: Color(0xFFF2C75C),
  ItemGroup.etc: Color(0xFFC2A271),
};

/// 카드 1 — 달 고르기 + 품목군 도넛 + 네 줄.
class _ItemGroupCard extends StatelessWidget {
  const _ItemGroupCard({
    required this.report,
    required this.canNext,
    required this.onPrev,
    required this.onNext,
    required this.onSlice,
    this.activeSlice,
  });

  final ItemSpendReport report;
  final bool canNext;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final ValueChanged<int> onSlice;
  final int? activeSlice;

  @override
  Widget build(BuildContext context) {
    final note = report.periodNote;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(FnDs.cardPad),
      decoration: FnDs.cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _MonthArrow(
                icon: Icons.chevron_left_rounded,
                onTap: onPrev,
                semantic: '이전 달',
              ),
              const SizedBox(width: FnDs.gap2xs),
              Text(
                report.monthLabel,
                style: const TextStyle(
                  fontFamily: FnDs.font,
                  fontSize: FnDs.fontS,
                  fontWeight: FontWeight.w700,
                  color: FnDs.title,
                ),
              ),
              const SizedBox(width: FnDs.gap2xs),
              _MonthArrow(
                icon: Icons.chevron_right_rounded,
                onTap: canNext ? onNext : null,
                semantic: '다음 달',
              ),
            ],
          ),
          if (note != null) ...[
            const SizedBox(height: 2),
            Text(note, style: FnDs.tsSub),
          ],
          if (report.isEmpty) ...[
            const SizedBox(height: FnDs.gapL),
            const Center(
              child: Text(
                ItemSpendReport.emptyNote,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: FnDs.font,
                  fontSize: FnDs.fontS,
                  height: 1.5,
                  color: FnDs.sub,
                ),
              ),
            ),
            const SizedBox(height: FnDs.gapL),
          ] else ...[
            const SizedBox(height: FnDs.gapM),
            Center(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  FnDonut(
                    data: [
                      for (final s in report.slices)
                        FnChartDatum(
                          label: s.label,
                          value: s.amount,
                          color: _groupColor[s.group],
                        ),
                    ],
                    size: 168,
                    thickness: 30,
                    activeIndex: activeSlice,
                    onSlice: onSlice,
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('총 지출', style: FnDs.tsSub),
                      const SizedBox(height: 2),
                      Text(
                        InsightFmt.manwon(report.total),
                        style: const TextStyle(
                          fontFamily: FnDs.font,
                          fontSize: FnDs.font2xl,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                          color: FnDs.title,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: FnDs.gapM),
            for (var i = 0; i < report.slices.length; i++) ...[
              if (i > 0) const SizedBox(height: FnDs.gapS),
              _GroupRow(
                slice: report.slices[i],
                active: activeSlice == i,
                onTap: () => onSlice(i),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// 달을 넘기는 작은 화살표. [onTap] 이 null 이면 흐리게 두고 안 눌린다.
class _MonthArrow extends StatelessWidget {
  const _MonthArrow({
    required this.icon,
    required this.semantic,
    this.onTap,
  });

  final IconData icon;
  final String semantic;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final on = onTap != null;
    return Semantics(
      button: true,
      label: semantic,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 28,
          height: 28,
          child: Icon(
            icon,
            size: 20,
            color: on ? FnDs.body : FnDs.hair,
          ),
        ),
      ),
    );
  }
}

/// 품목군 한 줄. `절화(꽃) / 면세 · 68.0%` ... `2,074,000원`
class _GroupRow extends StatelessWidget {
  const _GroupRow({
    required this.slice,
    required this.active,
    required this.onTap,
  });

  final GroupSlice slice;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: active ? FnDs.coralFaint : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: _groupColor[slice.group],
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: FnDs.gapXs),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    slice.label,
                    style: const TextStyle(
                      fontFamily: FnDs.font,
                      fontSize: FnDs.fontS,
                      fontWeight: FontWeight.w700,
                      color: FnDs.title,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(slice.sub, style: FnDs.tsSub),
                ],
              ),
            ),
            const SizedBox(width: FnDs.gapXs),
            Text(
              InsightFmt.won(slice.amount),
              style: const TextStyle(
                fontFamily: FnDs.font,
                fontSize: FnDs.fontS,
                fontWeight: FontWeight.w700,
                color: FnDs.title,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 카드 2 — 절화 품목별 매입.
class _CutFlowerCard extends StatelessWidget {
  const _CutFlowerCard({required this.report});

  final ItemSpendReport report;

  @override
  Widget build(BuildContext context) {
    final top = report.topAmount;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(FnDs.cardPad),
      decoration: FnDs.cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('절화(꽃) 품목별 매입', style: FnDs.tsSection),
          const SizedBox(height: FnDs.gapXs),
          Text(report.cutFlowerHead, style: FnDs.tsSub),
          const SizedBox(height: FnDs.gapM),
          for (var i = 0; i < report.rows.length; i++) ...[
            if (i > 0) const SizedBox(height: FnDs.gapS),
            _ItemRow(row: report.rows[i], topAmount: top),
          ],
        ],
      ),
    );
  }
}

/// 절화 한 줄 — 이름·금액·수량/증감·막대.
class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.row, required this.topAmount});

  final ItemSpendRow row;

  /// 1위 금액. 막대 길이의 기준이다.
  final double topAmount;

  @override
  Widget build(BuildContext context) {
    // 1위가 꽉 찬 막대가 되고 나머지는 그 비율만큼.
    final frac = topAmount <= 0 ? 0.0 : (row.amount / topAmount).clamp(0.0, 1.0);
    final sub = row.sub;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                row.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: FnDs.font,
                  fontSize: FnDs.fontS,
                  fontWeight: FontWeight.w700,
                  color: FnDs.title,
                ),
              ),
            ),
            const SizedBox(width: FnDs.gapXs),
            Text(
              InsightFmt.won(row.amount),
              style: const TextStyle(
                fontFamily: FnDs.font,
                fontSize: FnDs.fontS,
                fontWeight: FontWeight.w700,
                color: FnDs.title,
              ),
            ),
          ],
        ),
        if (sub.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(sub, style: FnDs.tsSub),
        ],
        const SizedBox(height: 6),
        // 막대. 연한 띠 위에 코랄 띠를 비율만큼 올린다.
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: Stack(
            children: [
              Container(height: 6, color: FnDs.coralFaint),
              FractionallySizedBox(
                widthFactor: frac == 0 ? 0.01 : frac,
                child: Container(height: 6, color: FnDs.coral),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 카드 3 — 데이터 분석. 정해진 문장 틀에 계산값만 넣는다.
class _ItemNoteCard extends StatelessWidget {
  const _ItemNoteCard({required this.notes});

  final List<String> notes;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(FnDs.cardPad),
      decoration: FnDs.cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color: FnDs.coral,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: FnDs.gapXs),
              const Text('데이터 분석', style: FnDs.tsSection),
            ],
          ),
          const SizedBox(height: FnDs.gapS),
          for (var i = 0; i < notes.length; i++) ...[
            if (i > 0) const SizedBox(height: FnDs.gapXs),
            Text(notes[i], style: FnDs.tsBody),
          ],
        ],
      ),
    );
  }
}
