import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../design/fn_feedback.dart';
import '../../design/fn_receipt_illust.dart';
import '../../design/fn_shell.dart';
import '../../design/fn_signup_tokens.dart';
import '../../providers/auth_provider.dart';
import '../../services/business_ocr_service.dart';
import '../../services/gallery_intake.dart';
import 'onboarding_ds_screens.dart' show FnBiz;
import 'scan_camera_ds_screen.dart';
import 'signup_parts.dart';

/// 🔴 #157 — 가입 완료 → '사업자등록증 등록하러 가기' 로 이어지는 5단계.
///
/// 사장님 시안 5장을 왼쪽→오른쪽 순서로 구현했다.
///
/// | # | 화면 | 앱바 제목 |
/// |---|---|---|
/// | 1 | [BizIntroDsScreen]   | 사업자 정보 |
/// | 2 | 촬영 (기존 카메라 재사용) | 사업자등록증 촬영 |
/// | 3 | [BizReadingDsScreen] | 사업자등록증 인식 중 |
/// | 4 | [BizConfirmDsScreen] | 사업자 정보 확인 |
/// | 5 | [BizFinishDsScreen]  | 가입 완료 |
///
/// ## 🔴 기존 `onboarding_ds_screens.dart` 와의 관계
/// 거기에도 사업자 화면 4개가 있지만 **시안과 다르다**(앱바 제목 없음,
/// 원형 아이콘, 다른 문구, 다른 배치). 기존 화면은 예전 온보딩 경로가
/// 아직 쓰고 있으므로 건드리지 않고, 시안용으로 이 파일을 새로 만들었다.
/// 데이터 홀더 [FnBiz] 만 그대로 재사용한다.
///
/// ⚠️ 두 벌이 공존하므로, 시안을 고칠 때 **이 파일**을 고쳐야 한다.

// ════════════════════════════════════════════════════════════
// 1. 안내 — '사업자등록증을 촬영해주세요'
// ════════════════════════════════════════════════════════════

class BizIntroDsScreen extends StatelessWidget {
  const BizIntroDsScreen({super.key, this.fromProfile = false});

  /// 프로필 > 사업자 정보에서 들어왔는가. (#197 ④)
  ///
  /// 🔴 가입 흐름과 **화면은 똑같이 쓰고** 끝만 달라진다.
  ///    · 전화번호·이메일을 기존 저장값으로 미리 채운다
  ///    · 버튼 문구가 '저장하기'
  ///    · 저장 뒤 가입 완료 화면이 아니라 프로필로 돌아간다
  final bool fromProfile;

  /// 프로필에서 열기. 저장했으면 true 를 돌려준다.
  static Future<bool> openFromProfile(BuildContext context) async {
    final r = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => const BizIntroDsScreen(fromProfile: true),
      ),
    );
    return r ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return FnShell(
      navTitle: '사업자 정보',
      bg: FnSignup.bg,
      onBack: () => Navigator.of(context).maybePop(),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: FnSignup.pagePad),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 🔴 #160 — 사장님: "두번째 화면에서도 똑같이 텍스트 위에
            //    같이 보일 수 있게 해줘."
            //    5번(가입 완료) 화면과 **같은 그림 · 같은 간격(30dp)** 을 쓴다.
            //    세로 여유 확인: 아이폰 SE(667) 에서도 일러스트를 넣고
            //    167dp 가 남는다 → 넘치지 않는다.
            const Center(child: FnReceiptIllust()),
            const SizedBox(height: 30),
            const SignupHeadline('사업자등록증을\n촬영해주세요', center: true),
            const SizedBox(height: FnSignup.gapHeadlineToSub),
            const SignupSubtitle(
              '사업자등록증 내용은 자동으로 인식돼요.\n일부 정보는 따로 기재해주세요.',
              center: true,
            ),
            const SizedBox(height: FnSignup.gapSubToVerifyButton),
            SignupButton(
              label: '사업자등록증 촬영하기',
              onTap: () => _shoot(context),
            ),
            const SizedBox(height: FnSignup.gapBetweenButtons),
            // 이미 찍어 둔 사진이나 캡처해 둔 등록증을 그대로 쓴다.
            SignupButton(
              label: '갤러리에서 불러오기',
              style: SignupButtonStyle.outlined,
              onTap: () => _fromGallery(context),
            ),
            const SizedBox(height: FnSignup.gapBetweenButtons),
            SignupButton(
              label: '직접 입력할게요',
              style: SignupButtonStyle.outlined,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => BizConfirmDsScreen(
                    biz: FnBiz(),
                    recognized: false,
                    fromProfile: fromProfile,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 🔴 촬영은 **기존 카메라 화면을 그대로 쓴다.**
  ///
  /// #148~#154 에서 화각·세로 프레임을 어렵게 맞춰 놓았다. 여기서 카메라를
  /// 새로 만들면 그 고생이 전부 날아가므로 `navTitle` 과 배지만 바꿔 쓴다.
  Future<void> _shoot(BuildContext context) async {
    // 결과 타입을 적지 않는다. 카메라는 List<XFile> 을 주지만 여기서는
    // "찍고 돌아왔는지" 만 알면 되고, XFile 을 쓰려면 image_picker 를
    // 끌어와야 해서 의존만 늘어난다.
    final shots = await Navigator.of(context).push<Object?>(
      MaterialPageRoute(
        builder: (_) => const ScanCameraDsScreen(
          mode: 'single',
          navTitle: '사업자등록증 촬영',
          badgeLabel: '사업자등록증',
          frameHint: '사업자등록증을 프레임 안에 맞춰주세요',
          maxShots: 1,
        ),
      ),
    );
    if (!context.mounted) return;
    if (shots == null) return;
    if (shots is! List || shots.isEmpty) return;
    // 🔴 찍은 사진을 **인식 화면으로 넘긴다.** 예전에는 "찍고
    //    돌아왔는지" 만 보고 사진을 버렸다 — 그래서 인식할 게
    //    없어 고정 예시값이 띄웠다. (#197 ③ 진짜 원인)
    final shot = shots.first;
    _toReading(context, shot is XFile ? shot : null);
  }

  /// 갤러리에서 등록증 사진을 고른다. (한 장만)
  ///
  /// 🔴 사진을 고르는 일은 스캔 탭이 쓰는 [GalleryIntake] 를
  ///    **그대로 재사용**한다. 웹에서 image_picker 를 직접 부르면
  ///    blob URL 이 사라져 "됐다 안 됐다" 하는 문제가 또 생긴다.
  Future<void> _fromGallery(BuildContext context) async {
    final intake = await GalleryIntake.pickAndPrepare(multiple: false);
    if (!context.mounted || intake == null) return;   // 취소

    if (intake.usable.isEmpty) {
      showFnToast(
        context,
        '사진 파일을 읽을 수 없어요. 갤러리에서 한 번 열어 내려받은 뒤 다시 골라주세요',
        type: FnToastType.error,
        duration: const Duration(seconds: 5),
      );
      return;
    }
    _toReading(context, intake.usable.first);
  }

  /// 찍은 것이든 고른 것이든 **같은 인식 화면**으로 보낸다.
  void _toReading(BuildContext context, XFile? shot) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BizReadingDsScreen(
          shot: shot,
          fromProfile: fromProfile,
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════
// 2. 인식 중 — 진행바 + '인식 결과 확인하기'
// ════════════════════════════════════════════════════════════

class BizReadingDsScreen extends StatefulWidget {
  const BizReadingDsScreen({super.key, this.shot, this.fromProfile = false});

  /// 방금 찍은 사업자등록증 사진.
  ///
  /// 🔴 null 이면 인식할 것이 없으므로 **빈 칸**으로 넘긴다.
  ///    예전에는 여기서 `FnBiz.recognized()` 라는 고정 예시값을
  ///    넘겨서, 무엇을 찍든 '플로우노트 김사장 꽃집' 이 떴다.
  final XFile? shot;

  /// 프로필에서 들어왔는가. 확인 화면으로 그대로 전달된다.
  final bool fromProfile;

  @override
  State<BizReadingDsScreen> createState() => BizReadingDsScreenState();
}

class BizReadingDsScreenState extends State<BizReadingDsScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  /// 서버가 돌려준 결과. 아직 안 왔으면 null.
  BusinessInfoResult? _result;

  /// 사진이 없거나 인식이 끝난 상태인가.
  bool _ocrDone = false;

  @override
  void initState() {
    super.initState();
    // 시안은 80% 지점을 보여준다. 0 -> 100% 를 2.4초에 걷는다.
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..forward();

    // 사진이 없으면 부를 곳이 없다. 아직 트리에 붙기 전이라
    // setState 를 부르지 않고 값만 바꾼다 — 첫 빌드가 알아서 그린다.
    // 막대가 다 차면 그때 넘어갈지 본다. (서버 답이 먼저 와 있을 수도 있다)
    _c.addStatusListener((st) {
      if (st == AnimationStatus.completed) _goIfReady();
    });

    if (widget.shot == null) {
      _ocrDone = true;
    } else {
      _recognize();
    }
  }

  /// 막대도 다 차고 서버 답도 왔으면 **스스로** 결과 화면으로 넘어간다.
  ///
  /// 🔴 사장님 지시(2026-12-01) — 버튼을 또 누르게 하지 않는다.
  ///    둘 중 늦게 끝나는 쪽이 이 함수를 부르고, `_moved` 로 한 번만 넘긴다.
  bool _moved = false;
  void _goIfReady() {
    if (_moved || !mounted || !_done) return;
    _moved = true;
    _goNext();
  }

  @override
  void dispose() {
    // 🔴 이 두 줄이 빠져 있었다. 막대를 버리지 않으니 화면이
    //    사라진 뒤에도 프레임을 계속 달라고 했다.
    _c.stop();      // 먼저 멈추고
    _c.dispose();   // 그 다음 버린다
    super.dispose();
  }

  /// 🔴 진짜 인식. 막대가 차는 동안 동시에 돌린다.
  ///
  /// 실패해도 화면을 막지 않는다 — 읽힌 칸만 들고 다음으로 간다.
  Future<void> _recognize() async {
    final shot = widget.shot;
    if (shot == null) return;          // 부르는 쪽이 이미 걸러 낸다
    final r = await BusinessOcrService().recognize(xFile: shot);
    if (!mounted) return;
    setState(() {
      _result = r;
      _ocrDone = true;
    });
    _goIfReady();          // 막대가 이미 다 찼다면 여기서 바로 넘어간다
  }

  /// 0.0 ~ 1.0
  double get progress => _c.value;

  /// 막대도 차고 인식도 끝나야 누를 수 있다.
  bool get _done => _c.value >= 1.0 && _ocrDone;

  void _goNext() {
    final r = _result;
    // 🔴 읽힌 칸만 채운다. 못 읽은 칸은 비워 두고 사장님께
    //    직접 채우시게 한다. 지어내면 그걸 믿고 저장하신다.
    final biz = FnBiz(
      shop: r?.businessName ?? '',
      regNo: r?.businessNumber ?? '',
      owner: r?.ownerName ?? '',
      addr: r?.businessAddress ?? '',
    );
    // 네 칸이 전부 차야 "자동 인식 완료" 다. 한 칸이라도 비면
    //    '일부 정보를 못 읽었어요' 로 알리고 [다시 찍기] 를 드린다.
    //    (등록번호 체크섬이 틀려도 서비스가 그 칸을 비워서 돌려준다)
    final full = biz.shop.isNotEmpty &&
        biz.regNo.isNotEmpty &&
        biz.owner.isNotEmpty &&
        biz.addr.isNotEmpty;

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => BizConfirmDsScreen(
          biz: biz,
          recognized: full,
          partial: !full,
          fromProfile: widget.fromProfile,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FnShell(
      navTitle: '사업자등록증 인식 중',
      bg: FnSignup.bg,
      onBack: () => Navigator.of(context).maybePop(),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: FnSignup.pagePad),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 🔴 #160 — 2번 화면과 같은 처리. 세로 여유 167dp 확인함.
            const Center(child: FnReceiptIllust()),
            const SizedBox(height: 30),
            const SignupHeadline('사업자등록증을\n읽고 있어요', center: true),
            const SizedBox(height: FnSignup.gapHeadlineToSub),
            const SignupSubtitle(
              '상호명, 사업자번호, 대표자와 소재지를\n자동으로 찾고 있어요.',
              center: true,
            ),
            const SizedBox(height: FnSignup.gapSubToVerifyButton),
            _progressCard(),
            const SizedBox(height: FnSignup.gapBetweenButtons),
            // 다 읽으면 알아서 넘어간다. 누를 것이 없으므로 버튼 대신
            // 기다려 달라는 한 줄만 둔다.
            const Center(
              child: Text(
                '읽기가 끝나면 바로 보여 드릴게요.',
                style: TextStyle(
                  fontFamily: 'Pretendard',
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: FnSignup.subtle,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _progressCard() {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(FnSignup.cardRadius),
        boxShadow: FnSignup.cardShadow,
      ),
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) {
          final pct = (progress * 100).round();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    '인식 진행 중',
                    style: TextStyle(
                      fontFamily: 'Pretendard',
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: FnSignup.headline,
                    ),
                  ),
                  Text(
                    '$pct%',
                    style: const TextStyle(
                      fontFamily: 'Pretendard',
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: FnSignup.headline,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius:
                    BorderRadius.circular(FnSignup.progressHeight / 2),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: FnSignup.progressHeight,
                  backgroundColor: FnSignup.progressTrack,
                  valueColor:
                      const AlwaysStoppedAnimation(FnSignup.coral),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════
// 3. 정보 확인 — 인식 결과 + 직접 입력 항목
// ════════════════════════════════════════════════════════════

/// 🔴 시안 b4 만 폭이 388px 이다(나머지 473px). 배율 388/375 = 1.03467 로
///    환산하니 입력창 47.4dp / 버튼 49.3dp 로 다른 화면과 정확히 맞았다.
///
/// 시안에서 **전화번호와 이메일 주소는 비어 있고 `*` 가 붙어 있다.**
/// 즉 OCR 로 못 찾는 항목이라 사용자가 반드시 직접 채워야 한다.
class BizConfirmDsScreen extends StatefulWidget {
  const BizConfirmDsScreen({
    super.key,
    required this.biz,
    required this.recognized,
    this.partial = false,
    this.fromProfile = false,
  });

  final FnBiz biz;

  /// 촬영·인식을 거쳐 왔는지. false 면 '직접 입력할게요' 로 들어온 것이고
  /// 시안 상단의 '자동 인식이 완료되었어요' 배지를 띄우지 않는다.
  final bool recognized;

  /// 일부만 읽혔는가. (네 칸 중 하나라도 비거나 체크섬이 틀렸다)
  ///
  /// 🔴 true 면 제목을 '일부 정보를 못 읽었어요' 로 바꾸고
  ///    [다시 찍기] 를 드린다. 읽힌 칸은 그대로 채워 둔다.
  final bool partial;

  /// 프로필 > 사업자 정보에서 들어왔는가. (#197 ④)
  final bool fromProfile;

  @override
  State<BizConfirmDsScreen> createState() => BizConfirmDsScreenState();
}

class BizConfirmDsScreenState extends State<BizConfirmDsScreen> {
  late final TextEditingController _shop;
  late final TextEditingController _regNo;
  late final TextEditingController _owner;
  late final TextEditingController _addr;
  late final TextEditingController _tel;
  late final TextEditingController _email;

  bool _busy = false;

  /// [_submit] 을 한 번이라도 눌렀는가. 빨간 안내를 그때부터 보인다.
  bool _tried = false;

  @override
  void initState() {
    super.initState();
    final b = widget.biz;
    _shop = TextEditingController(text: b.shop);
    _regNo = TextEditingController(text: b.regNo);
    _owner = TextEditingController(text: b.owner);
    _addr = TextEditingController(text: b.addr);
    // 🔴 가입 흐름에서는 시안대로 비워 둔다(OCR 로 못 찾는 칸).
    //    프로필에서 들어오셨으면 이미 저장해 둔 값을 미리 채운다.
    _tel = TextEditingController(text: widget.fromProfile ? b.tel : '');
    _email = TextEditingController(text: widget.fromProfile ? b.email : '');
    for (final c in [_shop, _regNo, _owner, _addr, _tel, _email]) {
      c.addListener(() => setState(() {}));
    }
    // 계정 이메일이 있으면 미리 채운다. 사장님이 또 치지 않으시게.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _email.text.trim().isNotEmpty) return;
      final mail = context.read<AuthProvider>().currentUser?.email ?? '';
      if (mail.isNotEmpty) _email.text = mail;
    });
  }

  // ── 칸별 검사 ────────────────────────────────

  /// 사업자등록번호 안내. 비었거나 형식·체크섬이 틀리면 한 줄.
  ///
  /// 🔴 비워 두셔도 저장은 된다(필수가 아니다). 다만 써 넣으셨는데
  ///    숫자가 틀리면 정산서가 무효가 되므로 반드시 알려 드린다.
  String? get regNoError {
    final v = _regNo.text.trim();
    if (v.isEmpty) return null;
    if (!BusinessOcrService.isValidBizNumber(v)) {
      return '사업자등록번호 10자리를 다시 확인해 주세요.';
    }
    return null;
  }

  /// 전화번호 안내. 필수다.
  String? get telError {
    if (!_tried) return null;
    final v = _tel.text.trim();
    if (v.isEmpty) return '전화번호를 입력해 주세요.';
    if (v.replaceAll(RegExp(r'[^0-9]'), '').length < 9) {
      return '전화번호 형식을 확인해 주세요.';
    }
    return null;
  }

  /// 이메일 안내. 필수다.
  String? get emailError {
    if (!_tried) return null;
    final v = _email.text.trim();
    if (v.isEmpty) return '이메일 주소를 입력해 주세요.';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v)) {
      return '이메일 형식을 확인해 주세요.';
    }
    return null;
  }

  @override
  void dispose() {
    for (final c in [_shop, _regNo, _owner, _addr, _tel, _email]) {
      c.dispose();
    }
    super.dispose();
  }

  /// 필수(`*`) 두 칸이 모두 채워져야 넘어간다.
  bool get canSubmit =>
      _tel.text.trim().isNotEmpty && _email.text.trim().isNotEmpty;

  Future<void> _submit() async {
    if (!canSubmit || _busy) return;
    // 🔴 형식이 틀리면 저장하지 않고 칸 아래에 빨간 줄만 띄운다.
    setState(() => _tried = true);
    if (telError != null || emailError != null || regNoError != null) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);

    final b = widget.biz
      ..shop = _shop.text.trim()
      ..regNo = _regNo.text.trim()
      ..owner = _owner.text.trim()
      ..addr = _addr.text.trim()
      ..tel = _tel.text.trim()
      ..email = _email.text.trim();

    // 🔴 `updateBusinessInfo` 는 `Future<void>` 라 성공/실패를 돌려주지
    //    않는다. 반환값을 받아 `if (!ok)` 로 쓰면 컴파일 오류가 난다.
    //
    // 🔴 그리고 `UserModel` 에는 **사업장 연락 이메일 칸이 없다.**
    //    계정 이메일(`email`)과 섞으면 로그인 주소가 덮여버리므로
    //    지금은 저장하지 않고 화면에서만 받는다.
    //    사장님께 필드를 새로 팔지 여쭌 뒤 연결한다.
    final auth = context.read<AuthProvider>();
    await auth.updateBusinessInfo(
      businessName: b.shop,
      businessNumber: b.regNo,
      ownerName: b.owner,
      businessAddress: b.addr,
      phoneNumber: b.tel,
    );
    if (!mounted) return;
    setState(() => _busy = false);

    if (auth.error != null) {
      final msg = auth.error!;
      auth.clearError();
      showFnToast(context, msg, type: FnToastType.error);
      return;
    }

    // 🔴 프로필에서 들어오셨으면 가입 완료 화면이 아니라 제자리로
    //    돌아간다. 이미 회원이신 분께 "가입 완료" 를 드리면 이상하다.
    if (widget.fromProfile) {
      Navigator.of(context).pop(true);
      return;
    }

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const BizFinishDsScreen()),
    );
  }

  /// [다시 찍기] — 촬영 화면까지 돌아간다.
  void _retake() => Navigator.of(context).maybePop();

  /// 라벨 + 입력칸 한 묶음. `required` 면 라벨 뒤에 코랄 `*` 를 붙인다.
  Widget _group(
    String label,
    TextEditingController c, {
    bool required = false,
    String? hint,
    TextInputType? keyboard,
    List<TextInputFormatter>? formatters,
    String? error,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (required)
          Row(
            children: [
              SignupFieldLabel(label),
              const Text(
                ' *',
                style: TextStyle(
                  fontFamily: 'Pretendard',
                  fontSize: FnSignup.labelSize,
                  fontWeight: FontWeight.w700,
                  color: FnSignup.requiredMark,
                ),
              ),
            ],
          )
        else
          SignupFieldLabel(label),
        const SizedBox(height: FnSignup.gapLabelToField),
        SignupField(
          controller: c,
          hint: hint ?? '직접 입력해주세요',
          keyboardType: keyboard,
          inputFormatters: formatters,
          textInputAction: TextInputAction.next,
          error: error != null,
        ),
        // 칸 아래 빨간 안내 한 줄. 틀린 지점을 바로 알려 드린다.
        if (error != null) ...[
          const SizedBox(height: 6),
          Text(
            error,
            style: const TextStyle(
              fontFamily: 'Pretendard',
              fontSize: FnSignup.errorSize,
              fontWeight: FontWeight.w500,
              color: FnSignup.requiredMark,
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return FnShell(
      navTitle: '사업자 정보 확인',
      bg: FnSignup.bg,
      onBack: () => Navigator.of(context).maybePop(),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
            FnSignup.pagePad, 8, FnSignup.pagePad, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.recognized) ...[
              const _SuccessBadge(),
              const SizedBox(height: 12),
              const Center(
                child: Text(
                  '자동 인식이 완료되었어요',
                  style: TextStyle(
                    fontFamily: 'Pretendard',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: FnSignup.headline,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              const Center(child: SignupSubtitle('입력된 정보를 확인해주세요.')),
              const SizedBox(height: 22),
            ] else if (widget.partial) ...[
              // 🔴 일부만 읽혔다. 읽힌 칸은 그대로 두고, 못 읽은 칸만
              //    비워 둔 채 알려 드린다. 다시 찍으셔도 되고 손으로
              //    채우셔도 된다.
              const SizedBox(height: 12),
              const Center(
                child: Text(
                  '일부 정보를 못 읽었어요',
                  style: TextStyle(
                    fontFamily: 'Pretendard',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: FnSignup.headline,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              const Center(
                child: SignupSubtitle('빈 칸은 직접 채우셔도 되고, 다시 찍으셔도 돼요.'),
              ),
              const SizedBox(height: 14),
              SignupButton(
                label: '다시 찍기',
                style: SignupButtonStyle.outlined,
                onTap: _retake,
              ),
              const SizedBox(height: 22),
            ] else
              const SizedBox(height: 12),
            _group('상호명', _shop),
            const SizedBox(height: FnSignup.gapBetweenFieldGroups),
            _group('사업자등록번호', _regNo,
                keyboard: TextInputType.number,
                error: regNoError,
                formatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9-]')),
                  LengthLimitingTextInputFormatter(12),
                ]),
            const SizedBox(height: FnSignup.gapBetweenFieldGroups),
            _group('대표자', _owner),
            const SizedBox(height: FnSignup.gapBetweenFieldGroups),
            _group('사업장 소재지', _addr),
            const SizedBox(height: FnSignup.gapBetweenFieldGroups),
            _group('전화번호', _tel,
                required: true,
                keyboard: TextInputType.phone,
                error: telError,
                formatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9-]')),
                  LengthLimitingTextInputFormatter(14),
                ]),
            const SizedBox(height: FnSignup.gapBetweenFieldGroups),
            _group('이메일 주소', _email,
                required: true,
                keyboard: TextInputType.emailAddress,
                error: emailError),
            const SizedBox(height: 14),
            const Text(
              '* 표시 항목은 직접 입력해 주셔야 하는 정보예요.',
              style: TextStyle(
                fontFamily: 'Pretendard',
                fontSize: FnSignup.errorSize,
                fontWeight: FontWeight.w500,
                color: FnSignup.requiredMark,
              ),
            ),
            const SizedBox(height: 16),
            SignupButton(
              // 프로필에서 들어오신 분께는 '시작' 이 아니라 '저장' 이다.
              label: widget.fromProfile ? '저장하기' : '확인하고 시작하기',
              busy: _busy,
              onTap: canSubmit ? _submit : null,
            ),
            const SizedBox(height: FnSignup.gapBetweenButtons),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(FnSignup.cardRadius),
                boxShadow: FnSignup.cardShadow,
              ),
              child: const Text(
                '입력하신 사업자 정보는\n매입 내역 정산서에 자동 반영돼요.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Pretendard',
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  height: 1.5,
                  color: FnSignup.subtle,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 시안 상단의 코랄 원형 체크 배지.
class _SuccessBadge extends StatelessWidget {
  const _SuccessBadge();

  @override
  Widget build(BuildContext context) => const Center(
        child: SizedBox(
          width: 44,
          height: 44,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: FnSignup.coral,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.check_rounded, size: 24, color: Colors.white),
          ),
        ),
      );
}

// ════════════════════════════════════════════════════════════
// 4. 가입 완료 — 체크 목록 + '영수증 찍어보기'
// ════════════════════════════════════════════════════════════

class BizFinishDsScreen extends StatelessWidget {
  const BizFinishDsScreen({super.key});

  static const _items = [
    '가입 완료',
    '사업자등록증 자동 인식 완료',
    '상호명·사업자번호·대표자·이메일 등록',
    '정산서 내보내기 준비 완료',
  ];

  @override
  Widget build(BuildContext context) {
    return FnShell(
      navTitle: '가입 완료',
      bg: FnSignup.bg,
      onBack: () => Navigator.of(context).maybePop(),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
            FnSignup.pagePad, 0, FnSignup.pagePad, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 🔴 #158 여기가 비어 있었다. 시안에는 영수증 세 장 그림이 있다.
            //    (#157 에서 SizedBox 로 공간만 두고 그림을 안 그렸다)
            //    시안 일러스트 top 248px -> 196.6dp. 앱바(56) 를 빼면 141dp.
            const SizedBox(height: 56),
            const Center(child: FnReceiptIllust()),
            // 일러스트 아래(443px=351dp) ~ 헤드라인(492px=390dp) = 39dp
            const SizedBox(height: 30),
            const SignupHeadline('1분 만에 준비가 끝났어요', center: true),
            const SizedBox(height: FnSignup.gapHeadlineToSub),
            const SignupSubtitle(
              '이제 영수증만 찍으면\n매입 내역이 자동으로 쌓여요',
              center: true,
            ),
            const SizedBox(height: 26),
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: FnSignup.cardPadH, vertical: 20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(FnSignup.cardRadius),
                boxShadow: FnSignup.cardShadow,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < _items.length; i++) ...[
                    if (i > 0) const SizedBox(height: FnSignup.checkRowGap),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.check_rounded,
                            size: FnSignup.checkIconSize,
                            color: FnSignup.coral),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _items[i],
                            style: const TextStyle(
                              fontFamily: 'Pretendard',
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: FnSignup.subtle,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 22),
            SignupButton(
              label: '영수증 찍어보기',
              // 가입 흐름을 모두 닫고 홈으로 돌아간다.
              onTap: () => Navigator.of(context).popUntil((r) => r.isFirst),
            ),
          ],
        ),
      ),
    );
  }
}
