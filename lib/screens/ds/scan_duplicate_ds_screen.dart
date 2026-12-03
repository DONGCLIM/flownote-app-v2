import 'package:flutter/material.dart';

import '../../design/fn_shell.dart';
import '../../services/receipt_duplicate_service.dart';
import '../../theme/fn_ds.dart';
import '../../widgets/fn_inquiry_parts.dart';
import 'fn_data.dart';

/// 중복 영수증 확인 화면 (#118)
///
/// ## 왜 만들었는가
///
/// 지금까지 `addReceipt` 는 그냥 `_box.put(id, receipt)` 였다. id 는
/// 저장할 때마다 새 UUID 라, **같은 가게의 같은 영수증을 두 번 찍으면
/// 두 건이 그대로 쌓였다.** 매입 합계가 부풀고 정산서가 틀어진다.
///
/// ## 어떻게 판단하는가
///
/// 사진 해시도, OCR 원문 해시도 쓰지 않는다. 이유는
/// `ReceiptDuplicateService` 주석에 적어 두었다. 사람이 눈으로 볼 때
/// 쓰는 값 — **매입처 · 날짜 · 금액 · 품목** — 으로 지문을 만들어 견준다.
///
/// - `확실` : 넷이 전부 같다 → 기본으로 **저장 제외**해 둔다.
/// - `의심` : 매입처 · 날짜가 같고 금액이나 품목 중 하나가 같다
///            → 기본으로 **저장**한다. 같은 날 두 번 사는 일이 실제로 있다.
///
/// 🔴 어느 쪽도 저장을 **막지는** 않는다. 사장님이 고르신다.
class ScanDuplicateDsScreen extends StatefulWidget {
  const ScanDuplicateDsScreen({
    super.key,
    required this.hits,
    required this.totalCount,
    required this.onContinue,
  });

  /// 찾아낸 중복들
  final List<DuplicateHit> hits;

  /// 이번에 저장하려던 전체 건수 (중복이 아닌 것 포함)
  final int totalCount;

  /// 사장님이 고른 **제외할 draft id 목록**을 받아 저장을 이어간다.
  final void Function(Set<String> skipIds) onContinue;

  @override
  State<ScanDuplicateDsScreen> createState() => _ScanDuplicateDsScreenState();
}

class _ScanDuplicateDsScreenState extends State<ScanDuplicateDsScreen> {
  late Set<String> _skip =
      ReceiptDuplicateService.defaultSkipIds(widget.hits);

  /// 저장을 시작했는가. (#211)
  ///
  /// 🔴 버튼을 누르는 **즉시** 켜서 '저장 중…' 으로 바꾸고 다시 못 누르게
  ///    한다. 예전에는 누른 뒤에도 버튼이 그대로라, 저장이 끝날 때까지
  ///    아무 반응이 없어 한 번 더 누르게 됐다.
  bool _saving = false;

  int get _saveCount => widget.totalCount - _skip.length;

  void _toggle(String id) {
    if (_saving) return;
    setState(() {
      if (!_skip.remove(id)) _skip.add(id);
    });
  }

  void _start() {
    // 🔴 두 번 눌려도 저장은 한 번만 간다.
    if (_saving || _saveCount <= 0) return;
    setState(() => _saving = true);
    widget.onContinue(_skip);
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.hits.length;
    final skipped = _skip.length;

    return FnShell(
      navTitle: '중복 영수증 확인',
      bg: FnDs.bg,
      onBack: _saving ? null : () => Navigator.pop(context),
      child: ColoredBox(
        color: FnDs.bg,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                    FnDs.pagePad, 14, FnDs.pagePad, FnDs.gapS),
                children: [
                  _NoticeCard(count: n),
                  const SizedBox(height: FnDs.gapS),
                  for (final h in widget.hits) ...[
                    _HitCard(
                      hit: h,
                      on: !_skip.contains(h.draft.id),
                      onToggle: () => _toggle(h.draft.id),
                    ),
                    const SizedBox(height: FnDs.gapS),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  FnDs.pagePad, 0, FnDs.pagePad, FnDs.gapM),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    skipped > 0
                        ? '중복된 $skipped건만 빼고 저장돼요'
                        : '찍은 영수증이 모두 저장돼요',
                    textAlign: TextAlign.center,
                    style: FnDs.tsSub,
                  ),
                  const SizedBox(height: FnDs.gapXs),
                  FnPrimaryButton(
                    label: _saveCount > 0
                        ? '$_saveCount건 저장하기'
                        : '저장할 영수증이 없어요',
                    busy: _saving,
                    onTap: (_saveCount <= 0 || _saving) ? null : _start,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 맨 위 안내 카드. 홈의 '이번 달 영수증 정리 완료!' 카드와 같은 모양이다.
class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(FnDs.cardPad),
      decoration: FnDs.cardDeco(),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: FnDs.coralFaint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.copy_all_rounded,
                size: 20, color: FnDs.coral),
          ),
          const SizedBox(width: FnDs.gapS),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '이미 저장된 영수증이 $count건 있어요',
                    maxLines: 1,
                    style: const TextStyle(
                      fontFamily: FnDs.font,
                      fontSize: FnDs.fontM,
                      fontWeight: FontWeight.w700,
                      color: FnDs.title,
                    ),
                  ),
                ),
                const SizedBox(height: FnDs.gap2xs),
                const FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '두 번 저장하면 계산서 금액이 틀어져요',
                    maxLines: 1,
                    style: FnDs.tsSub,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 중복 한 건 카드 — 위: 이번에 찍은 것 / 아래: 겹친 상대 / 맨 아래: 체크 줄.
class _HitCard extends StatelessWidget {
  const _HitCard({
    required this.hit,
    required this.on,
    required this.onToggle,
  });

  final DuplicateHit hit;

  /// 저장할 것으로 체크돼 있는가.
  final bool on;

  final VoidCallback onToggle;

  static String _ymd(DateTime d) => '${d.year}.'
      '${d.month.toString().padLeft(2, '0')}.'
      '${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final d = hit.draft;
    final store =
        d.storeName.trim().isEmpty ? '매입처 미확인' : d.storeName.trim();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(FnDs.cardPad),
      decoration: FnDs.cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  store,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: FnDs.font,
                    fontSize: FnDs.fontL,
                    fontWeight: FontWeight.w700,
                    color: on ? FnDs.title : FnDs.sub,
                  ),
                ),
              ),
              const SizedBox(width: FnDs.gapXs),
              Text(
                FnDemo.won(d.total),
                style: TextStyle(
                  fontFamily: FnDs.font,
                  fontSize: FnDs.fontL,
                  fontWeight: FontWeight.w800,
                  decoration: on ? null : TextDecoration.lineThrough,
                  decorationColor: FnDs.sub,
                  color: on ? FnDs.coral : FnDs.sub,
                ),
              ),
            ],
          ),
          const SizedBox(height: FnDs.gapXs),
          Row(
            children: [
              _Tag(exact: hit.isExact),
              const SizedBox(width: FnDs.gapXs),
              Expanded(
                child: Text(
                  '${_ymd(d.date)} · 품목 ${d.items.length}건',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: FnDs.tsSub,
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: FnDs.gapS),
            child: Divider(height: 1, thickness: 1, color: FnDs.hair),
          ),
          _against(),
          const SizedBox(height: FnDs.gapS),
          _checkRow(),
        ],
      ),
    );
  }

  /// `↳ 이미 저장됨 · 날짜 · 금액`
  Widget _against() {
    final saved = hit.saved;
    final sib = hit.sibling;
    final date = saved != null ? saved.date : sib!.date;
    final amount = saved != null ? saved.totalAmount : sib!.total;

    return Row(
      children: [
        const Icon(Icons.subdirectory_arrow_right_rounded,
            size: 15, color: FnDs.sub),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            '${hit.againstLabel} · ${_ymd(date)} · ${FnDemo.won(amount)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: FnDs.tsSub,
          ),
        ),
      ],
    );
  }

  /// 카드 맨 아래 체크 줄. 연한 크림 칸 안에 둔다.
  ///
  /// 🔴 #211 체크박스를 **여기 한 곳**으로 옮겼다. 예전에는 카드 왼쪽에
  ///    있어서 무엇을 체크하는 것인지 글로 적혀 있지 않았다.
  Widget _checkRow() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onToggle,
      child: Container(
        padding: const EdgeInsets.symmetric(
            horizontal: FnDs.gapS, vertical: FnDs.gapXs),
        decoration: BoxDecoration(
          color: FnDs.bg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Semantics(
              checked: on,
              label: '저장',
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: on ? FnDs.coral : Colors.transparent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: on ? FnDs.coral : FnDs.line,
                    width: 1.5,
                  ),
                ),
                child: on
                    ? const Icon(Icons.check_rounded,
                        size: 14, color: FnDs.onCoral)
                    : null,
              ),
            ),
            const SizedBox(width: FnDs.gapXs),
            const Flexible(
              child: Text(
                '같은 날 또 산 영수증이에요',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: FnDs.font,
                  fontSize: FnDs.fontS,
                  fontWeight: FontWeight.w600,
                  color: FnDs.title,
                ),
              ),
            ),
            const SizedBox(width: 4),
            const Text(
              '(체크하면 저장)',
              style: TextStyle(
                fontFamily: FnDs.font,
                fontSize: FnDs.fontXs,
                color: FnDs.sub,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// `중복 확실` / `중복 의심` 알약. 홈의 '최근 6개월' 과 같은 모양이다.
class _Tag extends StatelessWidget {
  const _Tag({required this.exact});

  final bool exact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: exact ? FnDs.coralFaint : FnDs.bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        exact ? '중복 확실' : '중복 의심',
        style: TextStyle(
          fontFamily: FnDs.font,
          fontSize: FnDs.fontXs,
          fontWeight: FontWeight.w700,
          color: exact ? FnDs.coral : FnDs.sub,
        ),
      ),
    );
  }
}
