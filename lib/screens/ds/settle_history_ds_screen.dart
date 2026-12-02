import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../design/fn_shell.dart';
import '../../design/fn_controls_ds.dart';
import '../../design/fn_feedback.dart';
import '../../providers/receipt_provider.dart';
import '../../theme/fn_ds.dart';
import '../../widgets/fn_purchase_parts.dart';
import 'fn_data.dart';
import 'settle_data_live.dart';
import 'settle_preview_ds_screen.dart';

/// 시안 `AppH2Mvp` → `screen === 'history'` 1:1 포팅.
///
/// ```js
/// const history = [
///   { vendorId:'v1', vendor:'대한꽃도매', period:'2026.07', saved:'07.24', status:'전송완료', color:'positive' },
///   { vendorId:'v2', vendor:'화람원예',   period:'2026.06', saved:'-',     status:'미전송',   color:'negative' },
///   { vendorId:'v3', vendor:'그린플러스', period:'2026.06', saved:'-',     status:'미전송',   color:'negative' },
/// ];
/// Shell({ navTitle:'정산서 내보내기 이력', onBack, tabs, activeTab:'settle' })
///   div padding16 column gap10
///     select  width100% pad'10px 12px' r10 border 1px  → '전체 연월' | period
///     Card bordered (click → preview)
///       row spaceBetween gap8
///         left flex1: row spaceBetween mb6 [vendor 17/600] [ContentBadge color 14 status]
///                     13 alt  `${period} · 전송일 ${saved}`
///         ChevronRight 16 label-assistive
///     filtered.length === 0 → '해당 연월의 내역이 없어요'
///     Button large outlined '구매내역으로 돌아가기'
/// ```
class SettleHistoryDsScreen extends StatefulWidget {
  const SettleHistoryDsScreen({super.key});

  @override
  State<SettleHistoryDsScreen> createState() => _SettleHistoryDsScreenState();
}

/// 시안 `history[]` 한 줄에 대응하는 **실제** 이력 행.
///
/// 시안은 데모 배열이었으나, 여기서는 `SettleHistoryStore` 에 저장된
/// 실제 내보내기 이력(`SettleHistoryEntry`)을 그대로 사용한다.
class _HistoryRow {
  const _HistoryRow(this.entry);

  final SettleHistoryEntry entry;

  /// 시안 `vendor` — 거래처 1곳이면 이름, 여러 곳이면 `'A 외 2곳'`
  String get vendor => entry.vendorLabel;

  /// 시안 `period` — `'2026.07'`
  String get period => entry.period;

  /// 시안 `saved` — `'07.24'`
  String get saved => entry.savedLabel;

  /// 이 이력으로 내보낸 금액. 내보낼 때 적어 둔 값을 그대로 쓴다.
  double get total => entry.total;

  /// 🔴 #208 **상태 배지를 만들지 않는다.** 여기 있는 것은 전부 이미
  ///    내보낸 기록이라, 모든 카드에 똑같은 '전송 완료' 가 붙어 봐야
  ///    눈만 복잡해진다. 사장님 지시: "전송/미전송 구분은 하지 말 것".

  /// 이 이력이 다룬 거래처명 목록 (미리보기 복원에 사용)
  List<String> get vendors => entry.vendors;

  /// 이력에 기록된 연도 (`'2026'`)
  String? get year {
    final parts = entry.month.split('-');
    return parts.isEmpty ? null : parts.first;
  }
}

class _SettleHistoryDsScreenState extends State<SettleHistoryDsScreen> {
  String _period = '전체';

  /// 실제 저장소에서 읽어온 이력
  List<_HistoryRow> _rows = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// `SettleHistoryStore` (레거시와 동일한 SharedPreferences 키) 에서 이력을 읽는다.
  Future<void> _load() async {
    final list = await SettleHistoryStore.load();
    if (!mounted) return;
    setState(() {
      _rows = list.map(_HistoryRow.new).toList();
      _loading = false;
    });
  }

  /// 알약에 올릴 연월. '전체' + **기록이 있는 연월**만. 최근 것이 앞.
  List<String> get _periods {
    final seen = _rows.map((h) => h.period).toSet().toList()
      ..sort((a, b) => b.compareTo(a));
    return ['전체', ...seen];
  }

  List<_HistoryRow> get _filtered => _period == '전체'
      ? _rows
      : _rows.where((h) => h.period == _period).toList();

  /// 고른 연월의 합계. 각 이력에 적어 둔 금액을 더한 것이다. (#208)
  double get _sum =>
      _filtered.fold<double>(0, (acc, h) => acc + h.total);

  /// 이력 행을 눌렀을 때 그 시점의 정산서를 **실제 영수증으로 재구성**해서 보여준다.
  ///
  /// 이력에는 거래처명과 연월만 들어 있으므로, 현재 보유한 영수증에서
  /// 같은 거래처·같은 연도를 다시 집계한다. 영수증이 이미 삭제된 경우에는
  /// 복원할 수 없으므로 안내만 띄운다.
  void _goPreview(_HistoryRow h) {
    final all = context.read<ReceiptProvider>().allReceipts;
    final live = SettleLiveData.build(all, year: h.year);

    FnVendor? v;
    for (final name in h.vendors) {
      final hit = live.vendors.where((x) => x.name == name);
      if (hit.isNotEmpty) {
        v = hit.first;
        break;
      }
    }

    if (v == null) {
      showFnToast(
        context,
        '이 이력의 영수증을 찾을 수 없어요.\n영수증이 삭제되었을 수 있습니다.',
        type: FnToastType.warning,
      );
      return;
    }

    final months =
        FnSettleData.months.where((m) => (v!.months[m] ?? 0) > 0).toList();

    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => SettlePreviewDsScreen(
        vendor: v!,
        selectedMonths: months,
        year: h.year,
        receipts: live.receiptsOf(v.name, months),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;

    return FnShell(
      navTitle: '정산서 내보내기 이력',
      bg: FnDs.bg,
      onBack: () => Navigator.of(context).pop(),
      child: ColoredBox(
        color: FnDs.bg,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
              FnDs.pagePad, 14, FnDs.pagePad, FnDs.gapXl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 🔴 #208 맨 위 요약 한 칸. 고른 연월 기준이다.
              //    분홍 '미전송' 칸은 만들지 않는다 — 여기 있는 것은
              //    전부 이미 내보낸 기록이다.
              _SummaryCard(count: filtered.length, total: _sum),
              const SizedBox(height: FnDs.gapS),
              // 연월 알약. 기록이 있는 연월만 올린다.
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final pd in _periods) ...[
                      FnPill(
                        label: pd == '전체' ? '전체 연월' : pd,
                        selected: _period == pd,
                        onTap: () => setState(() => _period = pd),
                      ),
                      const SizedBox(width: FnDs.gapXs),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: FnDs.gapS),
              for (final h in filtered) ...[
                _HistoryCard(row: h, onTap: () => _goPreview(h)),
                const SizedBox(height: FnDs.gapS),
              ],
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Center(child: FnSpinner()),
                )
              else if (filtered.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    // 이력이 아예 없는 경우와, 필터로 걸러져 없는 경우를 구분한다.
                    _rows.isEmpty
                        ? '아직 내보낸 정산서가 없어요.\n구매내역에서 정산서를 만들어 보세요.'
                        : '해당 연월의 내역이 없어요',
                    textAlign: TextAlign.center,
                    style: FnDs.tsSub,
                  ),
                ),
              const SizedBox(height: FnDs.gapXs),
              FnDsButton(
                label: '구매내역으로 돌아가기',
                expand: true,
                variant: FnDsButtonVariant.outlined,
                color: FnDsButtonColor.neutral,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 맨 위 요약 한 칸 — `전송 완료 N건 · 총 ○원`. (#208)
///
/// 🔴 금액은 **내보낼 때 적어 둔 값**(`SettleHistoryEntry.total`)을
///    더한 것이다. 영수증을 다시 세지 않는다 — 보낸 뒤에 영수증을
///    고치거나 지워도, 그때 보낸 금액은 그대로여야 한다.
class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.count, required this.total});

  final int count;
  final double total;

  static String _won(double v) {
    final n = v.round().toString();
    final b = StringBuffer();
    for (var i = 0; i < n.length; i++) {
      if (i > 0 && (n.length - i) % 3 == 0) b.write(',');
      b.write(n[i]);
    }
    return '$b원';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(FnDs.cardPad),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF5FD),
        borderRadius: BorderRadius.circular(FnDs.cardRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.check_circle_rounded,
                  size: 16, color: Color(0xFF3B82C4)),
              const SizedBox(width: 6),
              Text(
                '전송 완료',
                style: const TextStyle(
                  fontFamily: FnDs.font,
                  fontSize: FnDs.fontS,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF3B82C4),
                ),
              ),
            ],
          ),
          const SizedBox(height: FnDs.gapXs),
          Text(
            '$count건 · 총 ${_won(total)}',
            style: const TextStyle(
              fontFamily: FnDs.font,
              fontSize: FnDs.fontXl,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              color: FnDs.title,
            ),
          ),
        ],
      ),
    );
  }
}

/// 내보낸 기록 한 장. (#208)
///
/// 🔴 상태 배지를 넣지 않는다. 전부 같은 '전송 완료' 라서 눈만
///    복잡해진다. 대신 금액을 오른쪽에 크게 둔다.
class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.row, required this.onTap});

  final _HistoryRow row;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(FnDs.cardPad),
        decoration: FnDs.cardDeco(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    row.vendor,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: FnDs.font,
                      fontSize: FnDs.fontL,
                      fontWeight: FontWeight.w700,
                      color: FnDs.title,
                    ),
                  ),
                ),
                const SizedBox(width: FnDs.gapXs),
                Text(
                  _SummaryCard._won(row.total),
                  style: const TextStyle(
                    fontFamily: FnDs.font,
                    fontSize: FnDs.fontXl,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                    color: FnDs.coral,
                  ),
                ),
              ],
            ),
            const SizedBox(height: FnDs.gap2xs),
            Text(
              '${row.period} · 전송 ${row.saved}'
              ' · 영수증 ${row.entry.receiptCount}건',
              style: FnDs.tsSub,
            ),
            const SizedBox(height: FnDs.gapS),
            const Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  '다시 보내기',
                  style: TextStyle(
                    fontFamily: FnDs.font,
                    fontSize: FnDs.fontS,
                    fontWeight: FontWeight.w600,
                    color: FnDs.sub,
                  ),
                ),
                Icon(Icons.chevron_right_rounded,
                    size: 16, color: FnDs.chevron),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
