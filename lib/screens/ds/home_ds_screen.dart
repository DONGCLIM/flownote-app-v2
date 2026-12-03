import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../design/fn_tokens.dart';
import '../../design/fn_shell.dart';
import '../../design/fn_card.dart';
import '../../design/fn_icons.dart';
import '../../design/fn_button.dart';
import '../../design/fn_home_tokens.dart';
import '../../design/fn_tab_intent.dart';
import '../../providers/receipt_provider.dart';
import '../../services/subscription_service.dart';
import '../../services/guest_service.dart';
import '../../widgets/fn_signup_sheet.dart';
import 'fn_data.dart';
import '../../services/cost_calc.dart';
import '../../services/monthly_insight.dart';
import '../../services/home_tips.dart';
import 'insight_ds_screens.dart';
import 'purchase_memo_ds_screen.dart';
import 'saved_lists_ds_screen.dart';

/// 홈 화면 — #135 시안(PNG) 기준으로 톤앤톤/컬러를 다시 맞춘 버전.
///
/// 시안을 그림으로 붙이지 않고 전부 위젯으로 다시 그렸다. 데이터는 예전과
/// 똑같이 `FnDemo.resolve(ReceiptProvider)` 에서 오고, 누르면 열리던 화면도
/// 하나도 빼지 않았다.
///
/// | 시안 블록            | 눌렀을 때            | 예전 위치           |
/// |----------------------|---------------------|---------------------|
/// | 이번 달 총 지출(코랄) | TrendDsScreen       | _totalCard          |
/// | 지출 추이 막대        | TrendDsScreen       | _chartsCard 왼쪽     |
/// | 품목 비중 / 상세 분석 | DonutDsScreen (Pro) | _chartsCard 오른쪽   |
/// | 구매한 꽃값 추이      | PriceDsScreen       | _priceTrendCard     |
/// | 스마트 사입 가이드    | GuideDsScreen (Pro) | _guideCard          |
/// | 여름철 팁 / 시세      | PriceDsScreen       | _priceCard          |
/// | 맞춤 사입 리포트 보기 | InsightsDsScreen(Pro)| _insightCard 더보기 |
/// | 알림 카드의 인사이트  | _openInsight(첫 항목)| _insightCard 본문   |
class HomeDsScreen extends StatefulWidget {
  const HomeDsScreen({super.key});

  @override
  State<HomeDsScreen> createState() => _HomeDsScreenState();
}

class _HomeDsScreenState extends State<HomeDsScreen> {
  /// 오늘 보여줄 팁. 화면이 떠 있는 동안에는 바뀌지 않는다.
  ///
  /// 🔴 `build()` 안에서 고르지 않는다. build 는 스크롤만 해도 여러 번
  ///    불리는데, 그때마다 "봤다" 를 적으면 30일 규칙이 하루 만에 다
  ///    소모된다.
  HomeTip? _tip;

  @override
  void initState() {
    super.initState();
    _tip = HomeTipStore.instance.today();
    final t = _tip;
    // 본 것으로 적어 둔다. 같은 날 두 번 적지는 않는다.
    if (t != null) unawaited(HomeTipStore.instance.markSeen(t.id));
  }

  int? _activeSlice;

  bool get _isPro => SubscriptionService.instance.isPro;

  void _proModal(String title, String desc) {
    showDialog<void>(
      context: context,
      builder: (_) => _ProModal(title: title, desc: desc),
    );
  }

  @override
  Widget build(BuildContext context) {
    // 실제 데이터가 있으면 사용, 없으면 시안 데모 데이터로 렌더
    final rp = context.watch<ReceiptProvider>();
    final d = FnDemo.resolve(rp);

    return Container(
      color: FnHome.bg,
      child: FnColumn(
        gap: FnHome.gap,
        padding: const EdgeInsets.fromLTRB(
          FnHome.pagePad,
          8,
          FnHome.pagePad,
          20,
        ),
        children: [
          _noticeCard(d),
          _totalCard(d),
          _trendCard(d),
          _mixCard(d),
          // 🔴 #209 품목 비중 바로 아래, 스마트 사입 가이드 바로 위.
          _priceTrendCard(),
          _guideSection(d),
          _ctaButton(d),
        ],
      ),
    );
  }

  /// 홈의 금액 표기. `3,050,000원` 꼴이다. (#183 사장님 지시)
  ///
  /// 🔴 `FnDemo.won` 은 `₩3,050,000` 을 돌려준다. 그 함수는 캘린더·내역·
  ///    스캔 등 서른 곳이 같이 쓰므로 건드리지 않고, **홈에서만** 이걸 쓴다.
  static String _won(num n) => '${FnDemo.won(n).replaceFirst('₩', '')}원';

  /// 지출 추이 막대 개수 — 최대 6개, 데이터가 적으면 있는 만큼.
  int _tailCount(FnDemoData d) {
    final n = d.months.length < d.spend.length ? d.months.length : d.spend.length;
    return n < 6 ? n : 6;
  }

  /// 시안 막대 라벨은 퍼센트다. 최댓값을 100 으로 두고 환산한다.
  List<({String label, double pct, double value})> _bars(FnDemoData d) {
    final n = _tailCount(d);
    if (n == 0) return const [];
    final from = d.spend.length - n;
    final vals = d.spend.sublist(from);
    final labels = d.months.sublist(d.months.length - n);
    var max = 0.0;
    for (final v in vals) {
      if (v > max) max = v;
    }
    // 시안의 마지막 막대가 76% 였다. 최댓값을 76% 에 맞춰야 같은 인상이 된다.
    const topPct = 76.0;
    return List.generate(n, (i) {
      final pct = max <= 0 ? 0.0 : vals[i] / max * topPct;
      return (label: labels[i], pct: pct, value: vals[i]);
    });
  }

  // ── 1 : 알림 카드 ─────────────────────────────────────────────────
  /// 시안의 "이번 달 영수증 정리 완료!" 줄. 책 아이콘 + 두 줄 글.
  /// 누르면 예전 `_insightCard` 본문과 똑같이 첫 인사이트로 간다.
  ///
  /// 🔴 #183 에서 문구를 **이번 달 영수증 상태에 따라** 바꿨다.
  ///    영수증이 0건인데 "정리 완료!" 라고 하면 거짓말이 된다.
  /// 알림 카드 아래 줄. (#210)
  ///
  /// 🔴 퍼센트를 쓰지 않는다. 전달에 조금 샀던 품목은 비율이 +967%
  ///    처럼 튀어서 아무 뜻이 없다. **얼마가 움직였는지**를 적는다.
  ///    셈은 `fnItemTrends()` 한 곳에서만 한다(#209) — 꽃값 추이 카드와
  ///    같은 함수라 두 곳의 숫자가 어긋나지 않는다.
  String? _noticeMoveLine() {
    final rs = context.watch<ReceiptProvider>().allReceipts;
    FnItemTrend? top;
    for (final t in fnItemTrends(rs)) {
      if (t.isFirst || t.diff == 0) continue;
      if (top == null || t.diff.abs() > top.diff.abs()) top = t;
    }
    if (top == null) return null;
    final moved = fnMoneyShort(top.diff.abs());
    return '${top.name} 단가가 전월보다 $moved '
        '${top.diff > 0 ? '올랐어요' : '내렸어요'}';
  }

  Widget _noticeCard(FnDemoData d) {
    final none = _empty(d) || d.receiptCount == 0;
    final title =
        none ? '이번 주 영수증을 찍어 주세요' : '이번 달 영수증 ${d.receiptCount}매 정리했어요';
    final sub = none
        ? '찍어 두면 매입액과 품목 비중을 바로 정리해 드려요.'
        : (_noticeMoveLine() ?? '이번 달 매입을 정리하고 있어요.');
    return _Tappable(
      // 2026-11-30 사장님 지시 — 눌러도 아무 화면으로 가지 않는다.
      //    카드 표시는 그대로다. (`_Tappable` 은 onTap 이 null 이면
      //    자식을 그대로 돌려주므로 모양이 한 픽셀도 안 바뀐다)
      onTap: null,
      radius: FnHome.radius,
      // 카드 **안쪽까지** 통째로 터치를 막는다. 바깥 `onTap` 만
      // 지우면 안에 들어있는 글씨·아이콘이 따로 터치를 받아
      // 다른 화면으로 넘어갈 수 있다. 그리는 모양은 그대로다.
      child: IgnorePointer(
        child: Container(
        padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
        decoration: BoxDecoration(
          // 🔴 #146 시안 실측: 카드1 내부색은 순백이 아니라 #FFFDFC 다.
          //    (카드3·4 는 순백 #FFFFFF) 사장님이 "카드마다 컬러가 다르다"고
          //    하신 게 이 차이였다.
          color: FnHome.cardWarm,
          borderRadius: BorderRadius.circular(FnHome.radius),
          border: Border.all(color: FnHome.cardLine),
          // 시안 Δ 9.4 — 다른 카드(19.4)의 절반 수준으로 가장 옅다.
          boxShadow: FnHome.shadowSoft,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 🔴 #146 사장님 지시: "맨 위에 있는 카드에 아이콘은 오른쪽에
            //    있는 아이콘으로 바꿔줘"
            //    전에는 분홍 둥근 사각(38x38, #FFF1EE) 안에
            //    `Icons.menu_book_rounded` 를 넣었다.
            //    시안·원본 아이콘에는 **박스가 없다.** 펼친 책만 떠 있고
            //    주변으로 분홍 글로우가 번진다. 책은 좌/우 페이지가
            //    다른 색인 투톤이다.
            SizedBox(
              width: 38,
              height: 38,
              child: Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: FnHome.bookGlow,
                  ),
                  child: const FnBookIcon(),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontFamily: 'Pretendard',
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: FnHome.title,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    sub,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Pretendard',
                      fontSize: 12.5,
                      height: 1.35,
                      color: FnHome.body,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }

  // ── 2 : 이번 달 총 지출 (코랄 그라디언트) ─────────────────────────
  /// 예전 `_totalCard` 와 같은 수치(총지출/전월/영수증수/변동폭)를 쓰되,
  /// 시안처럼 코랄 그라디언트 카드 + 흰 통계 패널로 그린다.
  Widget _totalCard(FnDemoData d) {
    final up = d.thisMonth >= d.lastMonth;
    // 🔴 #183 영수증이 한 장도 없으면 시안 데모 숫자(305만)를 그리지 않는다.
    //    사장님이 자기 가게 매입으로 오해하신다. 0원으로 적고, 전월·변동폭
    //    처럼 셈이 안 되는 칸은 '-' 로 비워 둔다.
    final none = _empty(d);
    return _Tappable(
      // 🔴 2026-11-30 사장님 지시 — 눌러도 아무 화면으로 가지 않는다.
      //    카드 표시는 그대로다. (`_Tappable` 은 onTap 이 null 이면
      //    자식을 그대로 돌려주므로 모양이 한 픽셀도 안 바뀐다)
      onTap: null,
      radius: FnHome.coralRadius,
      // 🔴 #147 사장님 지적: "두번째 카드에도 데코가 들어가 있거든"
      //    #146 에서 이 데코를 빠뜨렸다. 시안 우상단에 손그림 획
      //    (꼬리 점 + 고리 2개 + 떨어진 점)이 그라데이션 위에 얹혀 있다.
      //
      //    구조: ClipRRect(모서리) > Stack [ 그라데이션+데코, 내용 ]
      //    - 데코 고리 하나가 카드 **위쪽 경계 밖으로 잘려** 있어서
      //      ClipRRect 가 반드시 필요하다.
      //    - 데코는 `IgnorePointer` 로 감싸 터치를 가로막지 않게 한다.
      //      (카드 전체가 `_Tappable` 로 추이 화면으로 가는 버튼이다)
      child: ClipRRect(
        borderRadius: BorderRadius.circular(FnHome.coralRadius),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: FnHome.coralGradient,
            borderRadius: BorderRadius.circular(FnHome.coralRadius),
          ),
          child: Stack(
            children: [
              // 데코는 고정 크기로 우상단에 붙인다(시안 여백 우 6.2 / 상 2.5dp).
              const Positioned(
                top: FnHome.decoTop,
                right: FnHome.decoRight,
                child: IgnorePointer(child: FnCoralDeco()),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: FnHome.coralFaint,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text(
                '이번 달 총 지출',
                style: TextStyle(
                  fontFamily: 'Pretendard',
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: FnHome.coralText,
                ),
              ),
            ),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                none ? '0원' : _won(d.thisMonth),
                style: const TextStyle(
                  fontFamily: 'Pretendard',
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 11),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(13),
              ),
              child: IntrinsicHeight(
                child: Row(
                  children: [
                    _stat('전월 지출', none ? '-' : _won(d.lastMonth),
                        FnHome.title),
                    const _StatDivider(),
                    _stat('영수증', none ? '0매' : '${d.receiptCount}매',
                        FnHome.title),
                    const _StatDivider(),
                    // 🔴 #210 퍼센트 대신 **금액**. 전월 기록이 없으면 '-'.
                    _stat(
                      '전월보다',
                      (none || d.lastMonth <= 0)
                          ? '-'
                          : '${up ? '+' : '−'}'
                              '${fnMoneyShort((d.thisMonth - d.lastMonth).abs())}',
                      up ? FnHome.coralText : FnHome.muted,
                    ),
                  ],
                ),
              ),
            ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stat(String label, String value, Color valueColor) {
    // 🔴 가로 패딩이 없으면 긴 금액(₩2,620,000)의 오른쪽 끝이 구분선에
    //    딱 붙는다. 320/360/390 전부에서 간격이 정확히 0.0px 였다.
    //    시안은 패널 안쪽 여백이 14.8dp 였으므로 좌우 7 씩 둔다.
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7),
        child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'Pretendard',
              fontSize: 11,
              color: FnHome.muted,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontFamily: 'Pretendard',
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: valueColor,
              ),
            ),
          ),
        ],
        ),
      ),
    );
  }

  // ── 3 : 지출 추이 (흰 카드) ───────────────────────────────────────
  /// 최근 6개월 매입 금액 막대. 이번 달만 넓고 코랄로 강조한다.
  ///
  /// 🔴 #183 에서 지출 추이와 품목 비중을 **카드 두 장으로 나눴다.**
  ///    한 카드에 둘이 들어 있으니 "자세히 보기" 를 눌러도 어느 쪽 이야기인지
  ///    알 수 없었다. 카드 틀·간격은 그대로 쓴다.
  Widget _trendCard(FnDemoData d) {
    final bars = _bars(d);

    return _Tappable(
      // 🔴 2026-11-30 사장님 지시 — '자세히 보기' 는 **월별 매입 추이**
      //    화면으로 간다. 예전에는 시즌 매입 비교로 갔는데, 카드 제목과
      //    도착 화면이 달라 어디로 가는지 알 수 없었다.
      onTap: () => _push(const TrendDsScreen()),
      radius: FnHome.radius,
      child: _whiteCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: const [
                _SectionTitle('지출 추이'),
                _MoreLink('자세히 보기'),
              ],
            ),
            const SizedBox(height: 14),
            if (_empty(d))
              const _CardEmpty()
            else
              _BarRow(bars: bars),
            if (_empty(d)) ...[
              const SizedBox(height: 12),
              _scanButton(),
            ],
          ],
        ),
      ),
    );
  }

  // ── 3-2 : 품목 비중 (흰 카드) ─────────────────────────────────────
  /// 이번 달 절화 / 부자재 / 화분·식물 / 기타 비율.
  ///
  /// 누르면 품목별 지출 분석으로 간다. (#184)
  ///
  /// 🔴 #183 에서는 그 화면이 없어 월별 인사이트로 임시 연결해 뒀었다.
  ///    이제 제 화면이 생겼으니 그리로 보낸다.
  Widget _mixCard(FnDemoData d) {
    final parts = _mix(d);

    return _Tappable(
      onTap: () => _push(const ItemSpendDsScreen()),
      radius: FnHome.radius,
      child: _whiteCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: const [
                _SectionTitle('품목 비중'),
                _MoreLink('상세 분석 보기'),
              ],
            ),
            const SizedBox(height: 12),
            if (parts.isEmpty) ...[
              const _CardEmpty(),
              const SizedBox(height: 12),
              _scanButton(),
            ] else ...[
              _StackBar(
                parts: parts,
                onTap: (i) => setState(() => _activeSlice = i),
                activeIndex: _activeSlice,
              ),
              const SizedBox(height: 12),
              _Legend(parts: parts),
            ],
          ],
        ),
      ),
    );
  }

  /// 홈의 흰 카드 틀. 두 카드가 같은 모양이어야 해서 한 곳에 모았다.
  Widget _whiteCard({required Widget child}) => Container(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        decoration: BoxDecoration(
          // 시안 실측 순백. 그림자 Δ 19.4 로 홈에서 가장 진하다.
          color: FnHome.card,
          borderRadius: BorderRadius.circular(FnHome.radius),
          border: Border.all(color: FnHome.cardLine),
          boxShadow: FnHome.shadowCard,
        ),
        child: child,
      );

  /// 영수증이 한 장도 없는가. 카드마다 빈 안내를 보여줄지 가른다.
  bool _empty(FnDemoData d) => d.isDemo;

  /// 빈 카드 안의 스캔 버튼. 루트로 나간 뒤 스캔 탭을 연다. (#113 방식)
  Widget _scanButton() => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          FnTabIntent.request('scan');
          Navigator.of(context).popUntil((r) => r.isFirst);
        },
        child: Container(
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: FnHome.coralFaint,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Text(
            '영수증 스캔하기',
            style: TextStyle(
              fontFamily: 'Pretendard',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: FnHome.coralText,
            ),
          ),
        ),
      );

  /// 품목 비중 — 이번 달 영수증의 품목군별 금액.
  ///
  /// 🔴 분류는 `MonthlyInsight.groupOf()` 를 **그대로 쓴다**(사장님 지시 #183).
  ///    여기서 또 나누면 월별 인사이트와 홈의 비율이 어긋난다.
  ///    영수증에 품목군 칸이 없어 이름으로 짐작하는 값이라, 분류 기준이
  ///    정해지면 그 한 곳만 고치면 홈도 같이 맞는다.
  List<({String label, double value, Color color})> _mix(FnDemoData d) {
    if (_empty(d)) return const [];
    final by = d.itemMix;
    final out = <({String label, double value, Color color})>[];
    // 색은 시안 순서(절화 / 부자재 / 화분·식물 / 기타)에 고정한다.
    const order = [
      ItemGroup.cutFlower,
      ItemGroup.supply,
      ItemGroup.plant,
      ItemGroup.etc,
    ];
    for (var i = 0; i < order.length; i++) {
      final v = by[order[i]] ?? 0;
      if (v <= 0) continue;
      out.add((
        label: order[i] == ItemGroup.cutFlower ? '절화(꽃)' : order[i].label,
        value: v,
        color: FnHome.stack[i],
      ));
    }
    return out;
  }


  // ── 3-3 : 구매한 꽃값 추이 (#209) ────────────────────────────────
  /// 내가 실제로 산 단가가 품목마다 오르내린 흐름.
  ///
  /// 🔴 셈은 `fnItemTrends()` **한 곳**에서만 한다. 추이 화면·허브
  ///    카드와 같은 함수다. 홈에서 또 세면 숫자가 서로 어긋난다.
  ///
  /// 🔴 회원·게스트 공통이다. 게스트는 **자기가 찍은 영수증**으로
  ///    계산되고, 전체 화면으로 갈 때만 `_push` 의 잠금 규칙을 탄다.
  Widget _priceTrendCard() {
    final rs = context.watch<ReceiptProvider>().allReceipts;
    final trends = fnItemTrends(rs);
    final top3 = trends.take(3).toList();

    return _Tappable(
      onTap: () => _push(const PriceDsScreen()),
      radius: FnHome.radius,
      child: _whiteCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _SectionTitle('구매한 꽃값 추이'),
                _MoreLink('전체 보기'),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              '내가 실제로 산 가격 · 내 영수증 기준',
              style: TextStyle(
                fontFamily: 'Pretendard',
                fontSize: 11.5,
                color: FnHome.muted,
              ),
            ),
            const SizedBox(height: 12),
            if (top3.isEmpty) ...[
              const Text(
                '영수증을 찍으면 구매한 꽃값 흐름이 보여요',
                style: TextStyle(
                  fontFamily: 'Pretendard',
                  fontSize: 13,
                  height: 1.5,
                  color: FnHome.muted,
                ),
              ),
              const SizedBox(height: 12),
              _scanButton(),
            ] else
              for (var i = 0; i < top3.length; i++) ...[
                if (i > 0)
                  const Divider(
                      height: 1, thickness: 1, color: FnHome.cardLine),
                _priceRow(top3[i]),
              ],
          ],
        ),
      ),
    );
  }

  /// 꽃값 추이 카드의 품목 한 줄. (#210)
  ///
  /// 🔴 왼쪽에 품목명, 오른쪽 위에 단가, 그 아래 작게 증감 금액.
  ///    홈에서는 **퍼센트를 숨긴다** — 작은 글씨에 괄호까지 들어가면
  ///    한눈에 안 읽힌다. 자세한 비율은 전체 화면에서 본다.
  Widget _priceRow(FnItemTrend t) {
    // 증감에서 퍼센트 괄호를 떼어 낸다. `▲ 1,000원 (+14.3%)` → `▲ 1,000원`
    final delta = t.deltaLabel.replaceFirst(RegExp(r'\s*\(.*\)$'), '');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Text(
              t.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Pretendard',
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: FnHome.body,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${CostCalc.won(t.price)}/${_shortUnit(t.unit)}',
                style: const TextStyle(
                  fontFamily: 'Pretendard',
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: FnHome.title,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                delta,
                style: TextStyle(
                  fontFamily: 'Pretendard',
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: (!t.isFirst && t.diff > 0)
                      ? FnHome.coralText
                      : FnHome.muted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 단위를 짧게. `단(묶음)` → `단` (#210)
  ///
  /// 🔴 영수증에 적힌 괄호 설명은 홈의 좁은 줄에서 자리만 먹는다.
  static String _shortUnit(String u) {
    final cut = u.split(RegExp(r'[(（]')).first.trim();
    return cut.isEmpty ? u.trim() : cut;
  }

  // ── 4 : 스마트 사입 가이드 ─────────────────────────────────────────
  /// 예전 `_guideCard` + `_priceCard` 를 시안의 한 묶음으로 합쳤다.
  /// 제목/부제는 카드 밖, 본문은 흰 카드 안 — 시안과 같은 구성이다.
  ///
  /// 🔴 #183 에서 **안쪽 기능이 보이게** 바꿨다. 카드를 눌러야만 알 수 있던
  ///    하위 화면(예산 검토·원가 계산기 …)을 칩 한 줄로 꺼내 놓았다.
  Widget _guideSection(FnDemoData d) {
    // 🔴 #210 제목·설명·"전체 보기" 를 **카드 안으로** 넣었다.
    //    전에는 카드 밖에 떠 있어서 다른 홈 카드와 모양이 달랐다.
    //
    // 🔴 지운 것: 권장 사입 주기 · 권장 절화 비중(둘 다 '예시' 값이라
    //    사장님 가게 숫자로 오해하기 쉬웠다), 카드 밖에서 잘려 보이던
    //    알약 버튼 줄. 팁 상자는 **모양 그대로** 남긴다.
    return _whiteCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // 제목 줄 — 다른 카드와 같은 자리, 같은 글씨.
          _Tappable(
            onTap: _openGuide,
            radius: 8,
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _SectionTitle('스마트 사입 가이드'),
                _MoreLink('전체 보기'),
              ],
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            '내 영수증으로 사입 계획을 세워요',
            style: TextStyle(
              fontFamily: 'Pretendard',
              fontSize: 11.5,
              color: FnHome.muted,
            ),
          ),
          const SizedBox(height: 12),
          // 오늘의 팁 — 지금 모양 그대로.
          _tipBox(d),
          const SizedBox(height: 14),
          // 바로가기 네 개. 허브 카드와 **같은 아이콘**을 쓴다.
          Row(
            children: [
              for (final it in _guideShortcuts) ...[
                Expanded(
                  child: _GuideShortcut(
                    icon: it.$2,
                    label: it.$3,
                    onTap: () => _openGuideMenu(it.$1),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  /// 가이드 바로가기 네 개. (키, 아이콘, 글자) (#210)
  ///
  /// 🔴 아이콘은 스마트 사입 가이드 허브의 카드와 **같은 것**을 쓴다.
  ///    두 화면에서 같은 기능이 다른 그림이면 다른 기능으로 보인다.
  static const _guideShortcuts = <(String, IconData, String)>[
    ('list', Icons.checklist_rounded, '사입 리스트'),
    ('budget', Icons.account_balance_wallet_outlined, '예산 검토'),
    ('cost', Icons.calculate_outlined, '원가 계산기'),
    ('season', Icons.show_chart_rounded, '시즌 비교'),
  ];


  /// 가이드 바로가기 칩이 가는 곳.
  ///
  /// 🔴 아직 못 만든 화면은 `GuideDsScreen` 으로 보낸다. 눌렀는데 아무 일도
  ///    안 생기면 고장으로 보이고, 빈 화면을 띄우면 더 답답하다.
  void _openGuideMenu(String key) {
    switch (key) {
      case 'budget':
        _push(const GuideBudgetDsScreen());
      case 'cost':
        _push(const GuideCostDsScreen());
      case 'season':
        _push(const GuideSeasonDsScreen());
      case 'memo':
        // 🔴 #185 에서 만들었다. 어느 리스트에 적을지는 화면이 고른다.
        _push(const PurchaseMemoDsScreen());
      case 'list':
        // 🔴 #190 에서 이었다. 전에는 가이드 목록으로 떨어져서, 칩을 눌러도
        //    저장된 리스트가 안 보였다. 거기서 '시장에서 열기' 로 메모장을
        //    열어 체크한다.
        _push(const SavedListsDsScreen());
      default:
        _push(const GuideDsScreen());
    }
  }

  /// 스마트 사입 가이드 열기.
  ///
  /// 제목·부제·카드 어디를 눌러도 같은 곳으로 간다. 분기가 두 군데로
  /// 갈라지면 한쪽만 고쳐 놓고 다른 쪽을 잊게 되므로 함수로 모았다.
  void _openGuide() {
    if (_isPro) {
      _push(const GuideDsScreen());
      return;
    }
    _proModal(
      '🔒 스마트 사입 가이드는\nPro 전용이에요',
      '지난 시즌과 월별 흐름을 분석해\n다음 사입을 더 알뜰하게 준비하도록 도와드려요.',
    );
  }

  /// 날짜에 맞게 바뀌는 팁. (#186)
  ///
  /// 🔴 모양은 그대로 둔다 — 코랄 제목 + 본문, 누르면 이동. 사장님 지시:
  ///    "지금 팁 카드 모양 그대로", "누르면 지금처럼 이동 유지".
  ///    바뀐 것은 **글자가 어디서 오는가** 뿐이다. 예전에는 품목 시세
  ///    한 줄을 지어냈고, 지금은 `kHomeTips` 목록에서 오늘 것을 고른다.
  ///
  /// 🔴 고르는 규칙은 화면이 모른다. [HomeTipStore] 가 안다. 화면에서
  ///    또 고르면 "본 팁" 기록과 어긋난다.
  Widget _tipBox(FnDemoData d) {
    final tip = _tip;
    // 보여줄 팁이 하나도 없을 때만 예전 안내로 돌아간다.
    if (tip == null) {
      return _tipShell(
        title: '오늘의 팁',
        body: '영수증이 쌓이면 품목별 단가 흐름을 알려드려요.',
        onTap: null,
      );
    }
    return _tipShell(
      title: tip.title,
      body: tip.body,
      // 예전처럼 품목 시세로 간다.
      onTap: d.priceData.isEmpty ? null : () => _push(const PriceDsScreen()),
    );
  }

  /// 팁 카드 겉모양. 시안 그대로다.
  Widget _tipShell({
    required String title,
    required String body,
    required VoidCallback? onTap,
  }) {
    return _Tappable(
      onTap: onTap,
      radius: 14,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
        decoration: BoxDecoration(
          color: FnHome.coralFaint,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontFamily: 'Pretendard',
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: FnHome.coralText,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              body,
              style: const TextStyle(
                fontFamily: 'Pretendard',
                fontSize: 12,
                height: 1.5,
                color: FnHome.body,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── 5 : CTA ───────────────────────────────────────────────────────
  /// 시안의 코랄 버튼. 예전 `_insightCard` 의 '더보기' 와 같은 곳으로 간다.
  Widget _ctaButton(FnDemoData d) {
    // 🔴 버튼 글자의 달은 리포트가 실제로 분석할 달과 같아야 한다.
    //    지난달에 영수증이 있으면 지난달, 없으면 이번 달이다(#181).
    //    한 장도 없으면 이번 달로 적어 둔다 — 눌러 들어가면 영수증을
    //    찍어 달라는 안내가 나온다.
    final now = DateTime.now();
    final base = MonthlyInsight.baseMonth(
          context.watch<ReceiptProvider>().allReceipts,
          now: now,
        ) ??
        DateTime(now.year, now.month);
    final month = '${base.month}월 ';
    return _Tappable(
      onTap: () => _isPro
          ? _push(const InsightsDsScreen())
          : _proModal('🔒 전체 인사이트는 Pro 전용이에요',
              '이번 달 모든 인사이트를 확인하려면 Pro 구독이 필요해요'),
      radius: 18,
      child: Container(
        height: 54,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: FnHome.coralGradient,
          borderRadius: BorderRadius.circular(18),
          // 시안 Δ 15.0 이 버튼 아래로 6dp 넘게 길게 깔린다.
          boxShadow: FnHome.shadowCoralBtn,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                '$month맞춤 사입 리포트 보기',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Pretendard',
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.arrow_forward_rounded,
                size: 18, color: Colors.white),
          ],
        ),
      ),
    );
  }

  // 알림 카드 연결을 끄면서 지금은 부르는 곣이 없다. 네 갈래 분기를
  // 지우면 다시 잉기 어려워 그대로 두었다.
  // ignore: unused_element
  void _openInsight(FnInsight it) {
    switch (it.target) {
      case FnInsightTarget.price:
        _push(const PriceDsScreen());
      case FnInsightTarget.compare:
        _push(const CompareDsScreen());
      case FnInsightTarget.donut:
        _push(const DonutDsScreen());
      case FnInsightTarget.trend:
        _push(const TrendDsScreen());
    }
  }

  /// 홈에서 화면을 여는 **단 하나의 문**. (#195)
  ///
  /// 홈의 모든 이동(총 지출·품목 비중·가이드 칩·인사이트 CTA…)이 여기를
  /// 지난다. 그래서 게스트 잠금도 여기 한 곳에만 붙였다. 자리마다 붙이면
  /// 새 화면을 이을 때 잠그는 걸 잊는다.
  ///
  /// 🔴 **게스트일 때만** 갈라진다. 회원은 아래 `Navigator.push` 로 바로
  ///    가며, 코드가 바텀시트 쪽을 아예 지나지 않는다.
  void _push(Widget page) {
    if (GuestService.instance.isGuest) {
      final line = _guestLockLine(page);
      if (line != null) {
        unawaited(showFnSignUpSheet(context, feature: line));
        return;
      }
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  /// 게스트에게 잠긴 화면인가. 잠겼으면 **기능 한 줄 설명**을 준다.
  ///
  /// 🔴 null 을 주면 게스트도 그냥 연다. 지금은 잠글 것만 적어 뒀고, 목록에
  ///    없는 화면(메모장 등)은 체험해 보셔야 가입할 마음이 들기 때문에
  ///    일부러 열어 둔다.
  ///
  /// 🔴 캘린더는 이 문을 지나지 않는다. 홈이 아니라 아래 탭바에서 열려서
  ///    `main_ds_screen.dart` 쪽에 따로 붙여야 한다. (아직 안 붙였다)
  static String? _guestLockLine(Widget page) {
    // ── 사입 리스트 관련만 잠근다 ───────────────────────────────
    //
    // 🔴 2026-11-28 사장님 지시 — **홈 분석 카드는 전부 연다.**
    //    (지출 추이 · 품목 비중 · 월별 인사이트 · 과세/면세 도넛 …)
    //    전부 **게스트 본인이 찍은 영수증**으로만 계산한다. 셈하는 길은
    //    회원과 똑같고, 들어 있는 데이터만 본인 것이라 보여 드려도 된다.
    //    오히려 체험으로 찍은 5장이 숫자로 정리되는 걸 보셔야 이 앱이
    //    무엇을 해 주는지 아신다.
    //
    // 🔴 잠그는 것은 **사입 리스트 묶음**뿐이다. 이쪽은 저장해 두고
    //    다음 사입에 이어 쓰는 기능이라, 계정이 없으면 뜻이 없다.
    if (page is SavedListsDsScreen) {
      return '사입 리스트를 저장해 두고 시장에서 체크하며 쓸 수 있어요';
    }
    if (page is PurchaseMemoDsScreen) {
      return '사입 메모와 부케 스케치를 함께 기록할 수 있어요';
    }
    if (page is GuideCostDsScreen) {
      return '매입가에 마진을 얹은 판매가를 바로 계산해 드려요';
    }
    if (page is GuideBudgetDsScreen) {
      return '정한 예산 안에서 뭘 얼마나 살지 같이 맞춰 드려요';
    }
    if (page is GuideSeasonDsScreen) {
      return '작년 이맘때와 올해 매입을 나란히 비교해 드려요';
    }
    // 🔴 `GuideDsScreen`(스마트 사입 가이드)은 **잠그지 않는다.**
    //    들어가서 목록과 설명은 볼 수 있게 하고, 안쪽 기능 버튼을 누를
    //    때 가입 시트를 띄운다. 그 잠금은
    //    `insight_ds_screens.dart` 의 `_open()` 에 붙어 있다.
    return null;
  }
}

/// 카드 전체를 누를 수 있게 감싸는 공통 래퍼.
/// `FnCard` 는 그림자/테두리를 같이 들고 있어서, 시안처럼 그라디언트나
/// 커스텀 테두리를 쓰는 블록에는 맞지 않는다. 그래서 눌림만 담당한다.
class _Tappable extends StatelessWidget {
  const _Tappable({required this.child, this.onTap, this.radius = 16});
  final Widget child;
  final VoidCallback? onTap;
  final double radius;

  @override
  Widget build(BuildContext context) {
    if (onTap == null) return child;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        // 🔴 글자 사이 빈 곳도 눌리게 한다. 기본값이면 자식 위젯이
        //    있는 자리만 터치를 받아서, 여백을 누르면 아무 일도 안 난다.
        child: Container(color: Colors.transparent, child: child),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: const TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 14.5,
          fontWeight: FontWeight.w700,
          color: FnHome.title,
        ),
      );
}

/// 섹션 제목 오른쪽의 "자세히 보기 >" 꼴 링크.
///
/// 🔴 #183 사장님 지시로 홈의 모든 바로가기 글자를 한 모양으로 통일했다.
///    예전에는 품목 비중만 `상세 분석 보기 >` 였고 나머지는 아예 없었다.
class _MoreLink extends StatelessWidget {
  const _MoreLink(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
        '$text >',
        style: const TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: FnHome.muted,
        ),
      );
}

/// 영수증이 한 장도 없을 때 카드 안에 넣는 안내.
class _CardEmpty extends StatelessWidget {
  const _CardEmpty();

  @override
  Widget build(BuildContext context) => const SizedBox(
        height: 72,
        child: Center(
          child: Text(
            '영수증을 찍으면 여기에 정리돼요',
            style: TextStyle(
              fontFamily: 'Pretendard',
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: FnHome.muted,
            ),
          ),
        ),
      );
}

/// 가이드 카드 안 바로가기 하나 — 둥근 연한 코랄 아이콘 + 글자. (#210)
///
/// 🔴 허브 카드(`_GuideMenuCard`)와 같은 모양새다. 색·모서리는
///    홈 토큰(`FnHome`)을 그대로 쓰고 새 색을 만들지 않았다.
class _GuideShortcut extends StatelessWidget {
  const _GuideShortcut({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: FnHome.coralFaint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 19, color: FnHome.coralText),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Pretendard',
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: FnHome.body,
            ),
          ),
        ],
      ),
    );
  }
}


/// 코랄 카드 안 통계 패널의 세로 구분선. 시안에서 아주 옅은 회색이었다.
class _StatDivider extends StatelessWidget {
  const _StatDivider();

  @override
  Widget build(BuildContext context) => Container(
        width: 1,
        margin: const EdgeInsets.symmetric(vertical: 2),
        color: const Color(0x14000000),
      );
}

/// 시안의 세로 막대 그래프.
///
/// 막대 위에 **그 달 매입액(만원)**, 아래에 월 라벨. 마지막(이번 달)만
/// 폭이 넓고 코랄 그라디언트로 강조된다. 좁은 화면에서는 `Expanded` 로
/// 폭을 나눠 가지므로 6개가 넘쳐 잘리지 않는다.
///
/// 🔴 #183 에서 막대 위 글자를 퍼센트에서 금액으로 바꿨다. 그 퍼센트는
///    '가장 많이 쓴 달을 76%로 둔' 보여주기용 값이라 아무 뜻이 없었다.
///    사장님이 "6월에 얼마 썼더라" 를 보려면 금액이어야 한다.
class _BarRow extends StatelessWidget {
  const _BarRow({required this.bars});
  final List<({String label, double pct, double value})> bars;

  /// `2,620,000` → `262만`. 만원이 안 되면 `0`.
  ///
  /// 막대 폭이 27dp 라 글자가 길면 잘린다. 만원 단위로 줄여 적는다.
  static String _manwon(double v) {
    if (v < 10000) return '0';
    return '${(v / 10000).round()}만';
  }

  @override
  Widget build(BuildContext context) {
    // 🔴 #153 예전에는 여기서 `SizedBox(height: barFull)` 을 돌려줬다.
    //    그러면 아무것도 없는 94dp 빈칸이 카드 안에 남는다(#136 지적).
    //
    //    지금 데이터 경로상 `months`/`spend` 는 항상 12개라 이 분기는
    //    사실상 타지 않는다(직접 확인했다). 하지만 들어오면 **빈칸이
    //    아니라 안내문**을 보여주는 게 맞다. 빈칸은 고장처럼 보인다.
    if (bars.isEmpty) {
      return const SizedBox(
        height: FnHome.barFull,
        child: Center(
          child: Text(
            '아직 지출 기록이 없어요',
            style: TextStyle(
              fontFamily: 'Pretendard',
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: FnHome.muted,
            ),
          ),
        ),
      );
    }
    final last = bars.length - 1;
    return SizedBox(
      height: FnHome.barFull + 40,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(bars.length, (i) {
          final b = bars[i];
          final active = i == last;
          final h = (b.pct / 100 * FnHome.barFull).clamp(6.0, FnHome.barFull);
          return Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _manwon(b.value),
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  style: TextStyle(
                    fontFamily: 'Pretendard',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: active ? FnHome.coralText : FnHome.title,
                  ),
                ),
                const SizedBox(height: 5),
                Container(
                  height: h,
                  width: active ? FnHome.barActiveW : FnHome.barW,
                  decoration: BoxDecoration(
                    color: active ? null : FnHome.peach,
                    gradient: active
                        ? const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [FnHome.coral, FnHome.coralEnd],
                          )
                        : null,
                    borderRadius: BorderRadius.circular(FnHome.barW / 2),
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  b.label,
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  style: TextStyle(
                    fontFamily: 'Pretendard',
                    fontSize: 10.5,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    color: active ? FnHome.coralText : FnHome.axis,
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}

/// 시안의 가로 누적 바 (품목 비중).
/// 예전 도넛과 같은 데이터를 쓰고, 조각을 누르면 같은 콜백이 돈다.
class _StackBar extends StatelessWidget {
  const _StackBar({
    required this.parts,
    required this.onTap,
    this.activeIndex,
  });

  final List<({String label, double value, Color color})> parts;
  final ValueChanged<int> onTap;
  final int? activeIndex;

  @override
  Widget build(BuildContext context) {
    if (parts.isEmpty) return const SizedBox.shrink();
    var total = 0.0;
    for (final p in parts) {
      total += p.value;
    }
    if (total <= 0) return const SizedBox.shrink();

    return ClipRRect(
      borderRadius: BorderRadius.circular(FnHome.stackH / 2),
      child: SizedBox(
        height: FnHome.stackH,
        child: Row(
          children: List.generate(parts.length, (i) {
            final p = parts[i];
            // flex 는 정수라 소수 비율을 1000 배로 키워 정밀도를 지킨다.
            final flex = (p.value / total * 1000).round().clamp(1, 1000);
            return Expanded(
              flex: flex,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onTap(i),
                child: Container(
                  color: p.color,
                  foregroundDecoration: activeIndex == i
                      ? BoxDecoration(
                          border: Border.all(color: FnHome.coralText, width: 2),
                        )
                      : null,
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

/// 누적 바 범례 — 2열. 점 + 이름 + 퍼센트.
class _Legend extends StatelessWidget {
  const _Legend({required this.parts});
  final List<({String label, double value, Color color})> parts;

  @override
  Widget build(BuildContext context) {
    if (parts.isEmpty) return const SizedBox.shrink();
    var total = 0.0;
    for (final p in parts) {
      total += p.value;
    }
    if (total <= 0) return const SizedBox.shrink();

    final rows = <Widget>[];
    for (var i = 0; i < parts.length; i += 2) {
      final left = parts[i];
      final right = i + 1 < parts.length ? parts[i + 1] : null;
      rows.add(Padding(
        padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
        child: Row(
          children: [
            Expanded(child: _item(left, total)),
            const SizedBox(width: 12),
            Expanded(
              child: right == null
                  ? const SizedBox.shrink()
                  : _item(right, total),
            ),
          ],
        ),
      ));
    }
    return Column(mainAxisSize: MainAxisSize.min, children: rows);
  }

  Widget _item(
      ({String label, double value, Color color}) p, double total) {
    return Row(
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: p.color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            p.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Pretendard',
              fontSize: 11.5,
              color: FnHome.body,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          '${(p.value / total * 100).round()}%',
          style: const TextStyle(
            fontFamily: 'Pretendard',
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: FnHome.title,
          ),
        ),
      ],
    );
  }
}

/// 시안 `proModalEl`
/// ```js
/// div absolute inset0 rgba(0,0,0,.4) center padding:24
///   Card maxWidth:320 column gap:12 textAlign:center
///     div 18/700 lh1.4    title (\n → br)
///     div 14 label-alternative lh1.6 pre-line   desc
///     Button size large   '닫기'
/// ```
class _ProModal extends StatelessWidget {
  const _ProModal({required this.title, required this.desc});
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
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Pretendard',
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  height: 1.4,
                  color: FnColors.labelNormal,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                desc,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Pretendard',
                  fontSize: 14,
                  height: 1.6,
                  color: FnColors.labelAlternative,
                ),
              ),
              const SizedBox(height: 12),
              FnButton(
                label: '닫기',
                size: FnButtonSize.large,
                expand: true,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
