import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../design/fn_brand.dart';
import '../../design/fn_feedback.dart';
import '../../design/fn_tab_intent.dart';
import '../../design/fn_fit.dart';
import '../../design/fn_tokens.dart';
import '../../providers/auth_provider.dart';
import '../../providers/receipt_provider.dart';
import 'auth_ds_screens.dart';
import 'signup_email_ds_screen.dart';
import '../../services/firebase_status.dart';
import '../../services/kakao_config.dart';
import '../../services/pwa_install.dart';
import '../../theme/fn_ds.dart';
import '../../services/guest_service.dart';
import '../../widgets/fn_inquiry_parts.dart';
import '../../widgets/fn_signup_sheet.dart';
import 'add_to_home_sheet.dart';
import 'auth_unavailable_banner.dart';
import 'legal_doc_ds_screen.dart';

/// 시안 `AppH4` → `screen === 'splash'` 1:1 포팅 (가입 · 간편 로그인).
///
/// ```js
/// Shell { navTitle: '' }
///   div { height:'100%', column, justifyContent:center, padding:24, gap:16 }
///     div { column, alignItems:center, gap:10, marginBottom:14 }
///       img fnLogo 84x84 r22 shadow '0 6px 18px rgba(238,118,134,.22)' mb14
///     div 33/700 font-brand blue-50 ls-0.03em center 'FlowNote'
///     div 15/400 label-neutral center lh1.5 '꽃집 사장님을 위한 영수증 매입 정산 노트'
///     TextField '이메일'   placeholder 'shop@flownote.kr'
///     TextField '비밀번호' placeholder '••••••••'
///     Button large '가입하기'                       → business
///     div { row, alignItems:center, gap:10, margin:'4px 0' }
///       span flex1 h1 line-normal-neutral
///       span 12 label-assistive 'SNS 계정으로 간편 시작'
///       span flex1 h1 line-normal-neutral
///     div { row, gap:10 } → SNS.map(카드)
/// ```
class SplashDsScreen extends StatefulWidget {
  const SplashDsScreen({super.key});

  @override
  State<SplashDsScreen> createState() => _SplashDsScreenState();
}

/// 시안 `SNS` 배열 (`05fd03e0.js` @8)
/// ```js
/// [ { name:'카카오', bg:'#FEE500', logo:<말풍선 #3C1E1E> },
///   { name:'네이버', bg:'#03C75A', logo:<N #fff> },
///   { name:'구글',   bg:'#fff',   dsIcon:'IconColorLogoGoogleNameLogoGoogle' } ]
/// ```
enum _Sns { kakao, naver, google, apple }

/// 바탕화면 첫 실행 안내를 이미 보여 줬는가. (#182)
const String _kInstalledNoteShown = 'pwa_installed_note_shown';

class _SplashDsScreenState extends State<SplashDsScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;

  /// 바탕화면 설치 상태. (#182)
  ///
  /// 🔴 build 안에서 `pwaState()` 를 부르지 않는다. 설치 프롬프트를 띄우는
  ///    동안에도 화면이 여러 번 다시 그려지는데, 그때마다 값이 바뀌면
  ///    버튼이 깜빡이거나 사라진다.
  late PwaInstallState _pwa = pwaState();

  /// 바탕화면에서 **처음 열었을 때** 한 번만 보여 줄 안내.
  bool _showInstalledNote = false;

  @override
  void initState() {
    super.initState();
    // 🔴 카카오 웹 로그인 리다이렉트가 실패했으면 그 사유를 보여준다.
    //
    // 웹 카카오 로그인은 페이지가 통째로 카카오로 갔다 돌아온다. 실패하면
    // `AuthProvider.init()` 이 `error` 에 사유를 담아두는데, 그 시점엔
    // 화면이 아직 없어서 토스트를 띄울 수 없다. 그래서 로그인 화면이
    // 처음 그려질 때 여기서 꺼내 보여준다.
    //
    // 이걸 안 하면 사장님 입장에서는 "카카오 눌렀는데 아무 일도 없이
    // 로그인 화면으로 되돌아왔다" 로만 보인다 — 원인을 감추는 셈이다.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final auth = context.read<AuthProvider>();
      final msg = auth.error;
      if (msg == null || msg.isEmpty) return;
      showFnToast(context, msg,
          type: FnToastType.error, duration: const Duration(seconds: 6));
      auth.clearError();
    });

    // 🔴 바탕화면 아이콘으로 **처음** 열었을 때 한 번만 알려 준다. (#182)
    //    설치만 하고 로그인을 안 하면 다음에 또 로그인 화면이 뜨는데,
    //    사장님은 "설치가 안 된 건가?" 하고 다시 설치하려 하신다.
    _checkFirstRun();
  }

  /// 설치 후 첫 실행인지 확인한다. 한 번 보여 주면 다시 안 보여 준다.
  Future<void> _checkFirstRun() async {
    if (_pwa.howTo != PwaHowTo.alreadyInstalled) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_kInstalledNoteShown) ?? false) return;
      await prefs.setBool(_kInstalledNoteShown, true);
      if (!mounted) return;
      setState(() => _showInstalledNote = true);
    } catch (_) {
      // 저장이 안 되면 안내를 건너뛴다. 매번 띄우는 것보다 낫다.
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  /// 이 기기에서 보여줄 SNS 목록.
  ///
  /// 애플 로그인은 iOS/macOS 에서만 동작하므로 안드로이드에서는 숨긴다.
  /// (반대로 iOS 에서 소셜 로그인을 제공하면서 애플 로그인이 없으면
  ///  App Store 심사에서 반려된다 — 가이드라인 4.8)
  List<_Sns> get _visibleSns => [
        _Sns.kakao,
        _Sns.naver,
        _Sns.google,
        if (context.read<AuthProvider>().isAppleSignInSupported) _Sns.apple,
      ];

  /// 시안의 SNS 카드.
  /// - 카카오 / 구글 / 애플: 실제 로그인 수행
  /// - 네이버: 아직 키 발급 전이므로 준비 중 안내
  Future<void> _sns(_Sns s) async {
    if (s == _Sns.naver) {
      showFnComingSoon(context, '네이버');
      return;
    }
    // 카카오 키가 주입되지 않은 빌드(개발용 등)에서는 로그인을 시도하지
    // 않는다. 시도하면 카카오 서버가 거절해서 "로그인 실패" 만 뜨는데,
    // 사용자는 자기 계정 문제로 오해한다.
    if (s == _Sns.kakao && !KakaoConfig.isConfigured) {
      // 웹은 네이티브 앱 키가 아니라 JavaScript 키를 써야 한다.
      // (kakao_flutter_sdk_common: `appKey => kIsWeb ? _jsKey : _nativeKey`)
      // 앱에서는 카카오 로그인이 되는데 웹에서만 안 되는 상황이므로,
      // "준비 중" 이라고만 하면 사장님이 앱 쪽도 고장난 줄 오해한다.
      if (KakaoConfig.isWebKeyMissing) {
        showFnToast(
          context,
          '웹에서는 카카오 로그인 준비가 아직 안 됐어요.\n'
          '휴대폰 앱에서는 그대로 쓰실 수 있고,\n'
          '웹에서는 이메일 또는 구글로 시작해 주세요.',
          duration: const Duration(seconds: 5),
        );
        return;
      }
      showFnComingSoon(context, '카카오');
      return;
    }

    if (_busy) return;
    // 서버가 안 붙은 상태에서 구글 계정 선택창까지 띄우면, 계정을 고른 뒤
    // 아무 일도 안 일어나는 것처럼 보인다. 사유를 먼저 알려준다.
    if (AuthUnavailableBanner.blocked) {
      showFnToast(context, FirebaseStatus.userMessage,
          type: FnToastType.error, duration: const Duration(seconds: 5));
      return;
    }
    setState(() => _busy = true);
    final auth = context.read<AuthProvider>();

    // 🔴 #195 ⑤-d — 체험 중일 때만, 로그인 **시작 전에** 체험 계정의 ID
    //    토큰을 맡아 둔다. 카카오는 커스텀 토큰이라 로그인하는 순간 uid 가
    //    바뀌어, 그 뒤에는 체험 계정을 증명할 길이 없다.
    //
    //    가입하신 분은 `fnRememberGuest()` 가 맡아 두는 것 없이 그냥
    //    돌아오므로, 아래 로그인 줄은 **지금과 똑같이** 돈다.
    final wasGuest = GuestService.instance.isGuest;
    if (wasGuest) await fnRememberGuest();

    // 🔴 구글·애플은 체험 중이면 **연결(link)** 한다. uid 가 그대로라
    //    찍어 둔 영수증이 그 자리에 남는다 — 옮길 필요조차 없다.
    //    (카카오는 커스텀 토큰이라 붙일 수 없어 로그인 뒤 서버가 옮긴다)
    if (wasGuest && (s == _Sns.google || s == _Sns.apple)) {
      final method =
          s == _Sns.google ? GuestLinkMethod.google : GuestLinkMethod.apple;
      final r = await auth.linkGuestTo(method);
      if (!mounted) return;
      setState(() => _busy = false);

      switch (r) {
        case GuestLinkResult.ok:
          final n = context.read<ReceiptProvider>().allReceipts.length;
          GuestService.instance.clearAfterSignUp();   // 띠가 바로 사라진다
          GuestService.instance.raiseSavedNotice(n);  // 0장이면 안 뜬다
          _leaveAfterSuccess();
        case GuestLinkResult.conflict:
          // 이미 그 구글 계정으로 가입하신 적이 있다. 말없이 로그인하지
          // 않고 여쭌 뒤, 고르시면 기존 회원으로 들어간다.
          await fnLinkGuestAccount(context, method);
        case GuestLinkResult.cancelled:
          break;
        case GuestLinkResult.failed:
          final msg = auth.error;
          if (msg != null) {
            showFnToast(context, msg, type: FnToastType.error);
            auth.clearError();
          }
      }
      return;
    }

    final ok = switch (s) {
      _Sns.kakao => await auth.signInWithKakao(),
      _Sns.apple => await auth.signInWithApple(),
      _ => await auth.signInWithGoogle(),
    };
    if (!mounted) return;
    setState(() => _busy = false);

    if (!ok) {
      final msg = auth.error;
      if (msg != null) {
        showFnToast(context, msg, type: FnToastType.error);
        auth.clearError();
      }
      return;
    }

    // 🔴 로그인 **끝난 뒤에** 옮긴다. 맡아 둔 것이 없으면(=회원이었다면)
    //    첫 줄에서 조용히 돌아간다.
    if (wasGuest) {
      await fnRunGuestMigration(context);
      if (!mounted) return;
    }

    _leaveAfterSuccess();
    // 성공 → `_AppEntry` 가 MainDsScreen 으로 자동 전환.
    // 사업자 정보가 없으면 홈에서 온보딩 배너로 안내한다.
  }

  /// '로그인 없이 먼저 써보기' — 체험으로 시작해 스캔 화면을 연다. (#192)
  ///
  /// 🔴 **이미 체험 중이면 새로 만들지 않는다.** `enterAsGuest()` 가
  ///    `currentUser != null` 이면 그대로 돌아오므로, 찍어 두신 영수증과
  ///    남은 장수가 그대로 유지된다. (5장을 새로 드리지 않는다)
  Future<void> _startGuest() async {
    if (_busy) return;
    if (AuthUnavailableBanner.blocked) {
      showFnToast(context, FirebaseStatus.userMessage,
          type: FnToastType.error, duration: const Duration(seconds: 5));
      return;
    }
    setState(() => _busy = true);
    var ok = false;
    try {
      ok = await GuestService.instance.enterAsGuest();
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      showFnToast(context, '지금은 체험을 시작할 수 없어요. 잠시 뒤 다시 시도해 주세요.',
          type: FnToastType.error);
      return;
    }
    // 체험은 스캔 화면에서 시작한다.
    FnTabIntent.request('scan');
    // 루트(`_AppEntry`)가 게스트 상태를 보고 MainDsScreen 으로 바꾼다.
    _leaveAfterSuccess();
  }

  /// 스플래시의 '가입하기' → 회원가입 **이메일 단계** 화면.
  ///
  /// 🔴 #155 사장님 시안은 이메일부터 따로 묻는다. 예전처럼 곧바로
  ///    `SignUpDsScreen`(이름·비번·약관 한 판)으로 보내면 시안 1~4번
  ///    화면이 아예 안 나온다.
  void _signUp() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SignupEmailDsScreen(
          initialEmail: _email.text.trim(),
        ),
      ),
    );
  }

  /// 로그인 — 스플래시의 주(主) 동작.
  ///
  /// 입력칸이 비어 있으면 로그인 전용 화면으로 보내지 않고 바로 안내한다.
  /// (예전에는 화면 이동을 시켜서 "왜 가입만 되냐"는 혼란을 만들었다)
  Future<void> _signIn() async {
    FocusScope.of(context).unfocus();
    final email = _email.text.trim();
    if (email.isEmpty || _password.text.isEmpty) {
      showFnToast(context, '이메일과 비밀번호를 입력해 주세요.', type: FnToastType.error);
      return;
    }

    if (_busy) return;
    setState(() => _busy = true);
    final auth = context.read<AuthProvider>();
    final ok = await auth.signIn(email: email, password: _password.text);
    if (!mounted) return;
    setState(() => _busy = false);

    if (!ok) {
      showFnToast(context, auth.error ?? '로그인에 실패했습니다.',
          type: FnToastType.error);
      auth.clearError();
      return;
    }
    _leaveAfterSuccess();
  }

  /// 🔴 #125 시안에 새로 생긴 '비밀번호를 잊으셨나요?'
  ///
  /// `AuthProvider.sendPasswordReset` 은 이미 있었는데 화면에서 닿을
  /// 길이 없었다. 시안이 자리를 만들어 줬으니 연결한다.
  ///
  /// 이메일 칸이 비어 있으면 보낼 곳이 없다. 메일을 받을 주소를
  /// 먼저 적어 달라고 안내한다. (조용히 아무 일도 안 하면 고장으로 보인다)
  Future<void> _resetPassword() async {
    FocusScope.of(context).unfocus();
    final email = _email.text.trim();
    if (email.isEmpty) {
      showFnToast(context, '비밀번호를 재설정할 이메일을 먼저 입력해 주세요.',
          type: FnToastType.warning);
      return;
    }
    if (AuthUnavailableBanner.blocked) {
      showFnToast(context, FirebaseStatus.userMessage,
          type: FnToastType.error, duration: const Duration(seconds: 5));
      return;
    }
    if (_busy) return;
    setState(() => _busy = true);
    final auth = context.read<AuthProvider>();
    final ok = await auth.sendPasswordReset(email);
    if (!mounted) return;
    setState(() => _busy = false);

    if (!ok) {
      showFnToast(context, auth.error ?? '메일 발송에 실패했습니다.',
          type: FnToastType.error);
      auth.clearError();
      return;
    }
    showFnToast(context, '$email 로 재설정 메일을 보냈어요.\n메일함을 확인해 주세요.',
        duration: const Duration(seconds: 5));
  }

  /// 로그인 성공 후 확실하게 홈으로 보낸다.
  ///
  /// 정상 경로에서는 루트 `_AppEntry` 가 `isLoggedIn` 변화를 감지해서
  /// 스스로 MainDsScreen 으로 바꾼다. 하지만 이 화면이 **직접 push 되어**
  /// 루트 위에 얹혀 있는 경우(예: 로그아웃 직후)에는 `_AppEntry` 가 화면에
  /// 보이지 않으므로, 아무리 로그인에 성공해도 이 스플래시가 그대로 남는다.
  /// → 그 상황에서만 스스로 물러난다. (안전장치)
  void _leaveAfterSuccess() {
    final nav = Navigator.of(context);
    if (nav.canPop()) nav.popUntil((r) => r.isFirst);
  }

  void _openDoc(LegalDocKind kind) => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => LegalDocDsScreen(kind: kind)),
      );

  @override
  Widget build(BuildContext context) {
    // 🔴 #125 시안을 앱 화면으로 옮겼다. PNG 를 깔지 않는다.
    //
    // 🔴 #128 시안(473x1024)을 **다시** 재서 맞췄다. 비율 390/473=0.8245
    // 이고, 시안 높이 1024 x 0.8245 = 844 — 즉 시안은 아이폰 14 크기다.
    //
    //   상단->로고 108.8 / 로고 h 75.0 / 간격 8.2 / 워드마크 h 28.0
    //   워드마크->라벨 78.3 / 라벨 h 13.2 / 라벨->칸 11.5 / 칸 h 51.9
    //   칸->라벨2 15.7 / 칸2 h 52.8 / ->찾기 14.0 / 찾기 h 10.7
    //   ->버튼 31.3 / 버튼 h 58.5 · r 18.6 / ->가입 14.8
    //   ->SNS제목 80.0 / 제목 h 14.0 / ->카드 17.3 / 카드 h 86.6
    //   좌우 여백 23.9 / SNS 카드 폭 102.2 · 간격 18.1 · r 20.6
    // 🔴 #132 세 환경(폰 브라우저 / 홈화면 앱 / PC)에서 비율이 제각각
    //    이던 문제를 FnDesignFit 으로 해결한다.
    //      - 내용은 항상 390dp 폭으로 그린다 -> PC 가로 늘어남 차단
    //      - 그 결과를 가로세로 같은 배율로 줄여 화면에 딱 맞춘다
    //        -> 스크롤 없이 전체가 한눈에
    //    배율만 다르고 생김새는 세 환경이 똑같다.
    return Scaffold(
      backgroundColor: _IntroLogin.bg,
      body: SafeArea(
        child: FnDesignFit(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── 로고 + 워드마크 ────────────────────────────────
                // 🔴 로고는 '판 없는 코랄 책'이다. FnAppMark(코랄 판 +
                //    흰 책)는 시안과 색이 반대라 쓰지 않는다.
                const SizedBox(height: 92),
                const Center(child: FnBookMark(height: 75, glow: true)),
                const SizedBox(height: 8),
                const Center(child: FnWordmark(height: 28, flat: true)),

                // 🔴 바탕화면에서 처음 열었을 때 한 번만. (#182)
                if (_showInstalledNote) ...[
                  const SizedBox(height: 20),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: FnDs.coralFaint,
                      borderRadius: BorderRadius.circular(FnDs.cardRadius),
                    ),
                    child: const Text(
                      '설치 완료! 로그인하면 다음부터 바로 시작돼요',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: FnDs.font,
                        fontSize: FnDs.fontS,
                        fontWeight: FontWeight.w700,
                        height: 1.4,
                        color: FnDs.coral,
                      ),
                    ),
                  ),
                ],

                // 로그인 서버가 붙지 않았으면 사유를 그대로 보여준다.
                // (정상이면 아무것도 그리지 않는다)
                const SizedBox(height: 28),
                const AuthUnavailableBanner(),

                // ── 이메일 · 비밀번호 ──────────────────────────────
                const SizedBox(height: 28),
                _LoginField(
                  label: '이메일',
                  controller: _email,
                  placeholder: 'shop@flownote.kr',
                  keyboardType: TextInputType.emailAddress,
                ),
                // 시안 칸->라벨2 15.7dp
                const SizedBox(height: 16),
                _LoginField(
                  label: '비밀번호',
                  controller: _password,
                  placeholder: '비밀번호 입력',
                  obscureText: true,
                ),

                // ── 비밀번호 찾기 ─────────────────────────────────
                // 시안 칸->찾기 14.0dp
                const SizedBox(height: 14),
                Center(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _resetPassword,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                      child: Text(
                        '비밀번호를 잊으셨나요?',
                        style: TextStyle(
                          fontFamily: 'Pretendard',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: _IntroLogin.faint,
                          decoration: TextDecoration.underline,
                          decorationColor: _IntroLogin.faint,
                        ),
                      ),
                    ),
                  ),
                ),

                // ── 바탕화면에 설치하기 ─────────────────────────
                //
                // 🔴 로그인 **위**에 둔다(사장님 지시 #182). 로그인 먼저
                //    하면 브라우저에 로그인되고, 그 뒤에 설치한 아이콘은
                //    다시 로그인해야 한다. 설치부터 하면 한 번만 하면 된다.
                //    이미 바탕화면에서 실행 중이면 그리지 않는다.
                if (_pwa.shouldGuide) ...[
                  const SizedBox(height: 24),
                  FnOutlineButton(
                    label: '바탕화면에 설치하기',
                    onTap: () => AddToHomeSheet.open(context),
                  ),
                  const SizedBox(height: 8),
                  const Center(
                    child: Text(
                      '설치하고 로그인하면 다음부터 바로 열려요',
                      style: TextStyle(
                        fontFamily: 'Pretendard',
                        fontSize: 12,
                        height: 1.4,
                        color: _IntroLogin.sub,
                      ),
                    ),
                  ),
                ],

                // ── 로그인 버튼 ──────────────────────────────────
                // 시안 찾기->버튼 31.3dp
                SizedBox(height: _pwa.shouldGuide ? 20 : 31),
                if (_busy)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 18),
                      child: FnSpinner(),
                    ),
                  )
                else
                  _PrimaryButton(
                    label: '로그인',
                    // 서버가 안 붙었으면 눌러도 성공할 수 없다 → 비활성화해서
                    // "눌렀는데 아무 일도 안 일어남" 을 원천 차단한다.
                    disabled: AuthUnavailableBanner.blocked,
                    onTap: _signIn,
                  ),

                // ── 회원가입 ────────────────────────────────────
                // 시안 버튼->가입 14.8dp
                const SizedBox(height: 15),
                Center(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: AuthUnavailableBanner.blocked ? null : _signUp,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          vertical: 6, horizontal: 8),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            '아직 회원이 아니신가요? ',
                            style: TextStyle(
                              fontFamily: 'Pretendard',
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: _IntroLogin.sub,
                            ),
                          ),
                          Text(
                            '회원가입',
                            style: TextStyle(
                              fontFamily: 'Pretendard',
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _IntroLogin.link,
                              decoration: TextDecoration.underline,
                              decorationColor: _IntroLogin.link,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // ── 로그인 없이 먼저 써보기 (#192) ──────────────
                //
                // 🔴 이 기기에서 회원으로 로그인한 적이 있으면 첫 화면이
                //    여기(로그인)로 온다. 그래도 체험으로 갈 길은 열어
                //    둔다 — 다른 분이 잠깐 써 보실 수도 있다.
                //
                // 🔴 이미 체험 중이면 보여 주지 않는다. 눌러도 할 일이
                //    없고, 새 체험 계정이 또 생기는 것처럼 오해하신다.
                if (!GuestService.instance.isGuest) ...[
                  const SizedBox(height: 12),
                  Center(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _busy ? null : _startGuest,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                            vertical: 6, horizontal: 8),
                        child: Text(
                          '로그인 없이 먼저 써보기',
                          style: TextStyle(
                            fontFamily: 'Pretendard',
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: _IntroLogin.link,
                            decoration: TextDecoration.underline,
                            decorationColor: _IntroLogin.link,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],

                // ── SNS ────────────────────────────────────────
                // 시안 가입->SNS제목 80.0dp
                //
                // 🔴 '먼저 써보기' 줄이 보일 때는 그 줄이 먹은 높이만큼
                //    여기서 돌려준다. 화면 전체 높이가 예전과 같아야
                //    `FnDesignFit` 배율이 1 로 유지되고, 배율이 1 이라야
                //    버튼 폭도 예전 그대로다(#132 회귀 방지).
                //    줄이 안 보이면 **예전 값 62 를 그대로** 쓴다.
                SizedBox(
                  height: GuestService.instance.isGuest ? 62 : 14,
                ),
                const Center(
                  child: Text(
                    'SNS 계정으로 간편 시작해볼까요?',
                    style: TextStyle(
                      fontFamily: 'Pretendard',
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: _IntroLogin.title,
                    ),
                  ),
                ),
                // 시안 제목->카드 17.3dp
                const SizedBox(height: 17),
                Row(
                  children: [
                    for (final s in _visibleSns) ...[
                      // 시안 카드 사이 18.1dp
                      if (s != _visibleSns.first) const SizedBox(width: 18),
                      Expanded(child: _snsCard(s)),
                    ],
                  ],
                ),

                // ── 약관 (SNS 간편 가입도 동의로 간주되므로 반드시 노출) ──
                const SizedBox(height: 22),
                Center(
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text('가입 시 ', style: _legalStyle),
                      _legalLink('이용약관', () => _openDoc(LegalDocKind.terms)),
                      const Text(' 및 ', style: _legalStyle),
                      _legalLink(
                          '개인정보 처리방침', () => _openDoc(LegalDocKind.privacy)),
                      const Text('에 동의합니다', style: _legalStyle),
                    ],
                  ),
                ),

              ],
            ),
          ),
        ),
      ),
    );
  }

  static const _legalStyle = TextStyle(
    fontFamily: 'Pretendard',
    fontSize: 11,
    color: FnColors.labelAssistive,
    height: 1.6,
  );

  Widget _legalLink(String text, VoidCallback onTap) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Text(
          text,
          style: const TextStyle(
            fontFamily: 'Pretendard',
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: FnColors.labelNeutral,
            height: 1.6,
            decoration: TextDecoration.underline,
            decorationColor: FnColors.labelNeutral,
          ),
        ),
      );

  /// 시안 SNS 카드 — 색 판 위에 로고, 아래에 이름.
  ///
  /// 시안은 **버튼 전체가 브랜드 색**이다. (예전 디자인은 흰 카드 안에
  /// 작은 색 동그라미였다) 구글만 흰 배경이라 테두리를 준다.
  Widget _snsCard(_Sns s) {
    // 🔴 #128 시안에서 실측한 색. 브랜드 공식색과 조금 다르지만
    //    **시안을 따른다** (카카오 FDE500 / 네이버 02A94D).
    final (String name, Color bg, Color fg, bool ring) = switch (s) {
      _Sns.kakao => (
          '카카오',
          const Color(0xFFFDE500),
          const Color(0xFF271B00),
          false
        ),
      _Sns.naver => ('네이버', const Color(0xFF02A94D), Colors.white, false),
      _Sns.google => ('구글', Colors.white, const Color(0xFF161616), true),
      _Sns.apple => ('애플', const Color(0xFF000000), Colors.white, false),
    };

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _sns(s),
      child: Container(
        // 시안 SNS 카드 높이 86.6dp
        height: 86.6,
        decoration: BoxDecoration(
          color: bg,
          // 시안 SNS 카드 모서리 20.6dp
          borderRadius: BorderRadius.circular(20.6),
          border: ring ? Border.all(color: _IntroLogin.border) : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CustomPaint(
              size: switch (s) {
                _Sns.kakao => const Size(24, 24),
                _Sns.naver => const Size(19, 19),
                _Sns.google => const Size(24, 24),
                _Sns.apple => const Size(21, 25),
              },
              painter: _SnsLogoPainter(s),
            ),
            const SizedBox(height: 9),
            Text(
              name,
              style: TextStyle(
                fontFamily: 'Pretendard',
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 시안에서 뽑은 로그인 화면 색.
/// 🔴 #128 시안(473x1024)에서 **다시** 픽셀로 잰 색.
///
/// 지난번에 눈대중으로 넣은 값이 몇 개 틀렸다. 아래는 모두 실측이다.
/// (텍스트는 글자 속심 0.3% 를 평균 내어 안티앨리어싱을 걷어냈다)
class _IntroLogin {
  /// 배경 — 전체 픽셀의 63.7% 를 차지하는 단색.
  static const Color bg = Color(0xFFFEF9F5);

  /// 입력칸 채움 — 순백이었다. (예전 값 #FBFBFB 는 살짝 회색)
  static const Color fieldFill = Color(0xFFFFFFFF);

  /// 입력칸 테두리.
  static const Color border = Color(0xFFE8E7E5);

  /// 본문/제목 글자 — 'SNS 계정으로...' 속심이 #161311.
  static const Color title = Color(0xFF161311);

  /// 입력칸 라벨('이메일'/'비밀번호').
  static const Color label = Color(0xFF524E4B);

  /// '아직 회원이 아니신가요?' 안내 글자.
  static const Color sub = Color(0xFF7A7572);

  /// 입력칸 안내 글자(placeholder).
  static const Color hint = Color(0xFF747474);

  /// '비밀번호를 잊으셨나요?' — 더 연한 회색 + 밑줄.
  static const Color faint = Color(0xFFAAA6A2);

  /// 🔴 로그인 버튼 — 실측 #FF6D78. (예전 값 #FD717A 는 틀렸다)
  static const Color accent = Color(0xFFFF6D78);

  /// '회원가입' 링크 — 버튼보다 어두운 코랄.
  static const Color link = Color(0xFFC26362);
}

/// 시안 입력칸 — 라벨 + 흰 칸.
class _LoginField extends StatelessWidget {
  const _LoginField({
    required this.label,
    required this.controller,
    required this.placeholder,
    this.keyboardType,
    this.obscureText = false,
  });

  final String label;
  final TextEditingController controller;
  final String placeholder;
  final TextInputType? keyboardType;
  final bool obscureText;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontFamily: 'Pretendard',
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            // 실측 #524E4B — 본문 검정보다 연한 회갈색이다.
            color: _IntroLogin.label,
          ),
        ),
        // 시안 라벨->칸 간격 11.5dp
        const SizedBox(height: 11.5),
        Container(
          // 시안 칸 높이 51.9dp, 모서리 10.7dp
          height: 52,
          decoration: BoxDecoration(
            color: _IntroLogin.fieldFill,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: _IntroLogin.border),
          ),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            controller: controller,
            keyboardType: keyboardType,
            obscureText: obscureText,
            style: const TextStyle(
              fontFamily: 'Pretendard',
              fontSize: 14.5,
              fontWeight: FontWeight.w500,
              color: _IntroLogin.title,
            ),
            decoration: InputDecoration(
              isDense: true,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: EdgeInsets.zero,
              hintText: placeholder,
              hintStyle: const TextStyle(
                fontFamily: 'Pretendard',
                fontSize: 14.5,
                fontWeight: FontWeight.w400,
                color: _IntroLogin.hint,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 시안 로그인 버튼 — 분홍 알약.
class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.label,
    required this.onTap,
    this.disabled = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: !disabled,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: disabled ? null : onTap,
        child: Container(
          // 시안 버튼 높이 58.5dp, 모서리 32.6 = 높이의 절반 -> 알약
          height: 58.5,
          decoration: BoxDecoration(
            color: disabled
                ? _IntroLogin.accent.withValues(alpha: 0.4)
                : _IntroLogin.accent,
            // 🔴 모서리 18.6dp. 알약이 아니다.
            //
            // 처음에 32.6 으로 읽어 알약으로 만들었는데, 맨 윗줄의
            // 안티앨리어싱 때문에 반지름이 부풀려 측정된 것이었다.
            // 행마다 좌측 끝을 재어 원호를 맞춰 보니 22.5px(=18.6dp)
            // 에서 오차가 가장 작았다(RMS 0.55px). 알약(35.5px)은
            // RMS 5.64px 로 분명히 틀렸다.
            borderRadius: BorderRadius.circular(18.6),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: const TextStyle(
              fontFamily: 'Pretendard',
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

/// 시안 SVG path 를 그대로 옮긴 로고 페인터.
class _SnsLogoPainter extends CustomPainter {
  _SnsLogoPainter(this.sns);

  final _Sns sns;

  @override
  void paint(Canvas canvas, Size size) {
    // 시안 SVG 는 모두 viewBox="0 0 24 24"
    final k = size.width / 24;
    canvas.scale(k, k);

    switch (sns) {
      case _Sns.kakao:
        // M12 4C7.03 4 3 7.14 3 11.02c0 2.48 1.66 4.66 4.16 5.9
        //  -.14.5-.72 2.6-.75 2.78 ... 말풍선
        final p = Path()
          ..moveTo(12, 4)
          ..cubicTo(7.03, 4, 3, 7.14, 3, 11.02)
          ..cubicTo(3, 13.5, 4.66, 15.68, 7.16, 16.92)
          ..cubicTo(7.02, 17.42, 6.44, 19.52, 6.41, 19.7)
          ..cubicTo(6.41, 19.7, 6.39, 19.83, 6.48, 19.88)
          ..cubicTo(6.57, 19.93, 6.67, 19.89, 6.67, 19.89)
          ..cubicTo(6.92, 19.86, 9.53, 18.02, 9.98, 17.7)
          ..cubicTo(10.64, 17.79, 11.31, 17.84, 12, 17.84)
          ..cubicTo(16.97, 17.84, 21, 14.7, 21, 10.82)
          ..cubicTo(21, 6.94, 16.97, 4, 12, 4)
          ..close();
        canvas.drawPath(p, Paint()..color = const Color(0xFF3C1E1E));

      case _Sns.naver:
        // M15.2 12.6 8.5 3H3v18h5.6v-9.7L15.5 21H21V3h-5.8z
        final p = Path()
          ..moveTo(15.2, 12.6)
          ..lineTo(8.5, 3)
          ..lineTo(3, 3)
          ..lineTo(3, 21)
          ..lineTo(8.6, 21)
          ..lineTo(8.6, 11.3)
          ..lineTo(15.5, 21)
          ..lineTo(21, 21)
          ..lineTo(21, 3)
          ..lineTo(15.2, 3)
          ..close();
        canvas.drawPath(p, Paint()..color = Colors.white);

      case _Sns.google:
        // DS `IconColorLogoGoogle` — 4색 G
        final blue = Paint()..color = const Color(0xFF4285F4);
        final green = Paint()..color = const Color(0xFF34A853);
        final yellow = Paint()..color = const Color(0xFFFBBC05);
        final red = Paint()..color = const Color(0xFFEA4335);
        canvas.drawPath(
          Path()
            ..moveTo(21.6, 12.23)
            ..cubicTo(21.6, 11.55, 21.54, 10.89, 21.42, 10.27)
            ..lineTo(12, 10.27)
            ..lineTo(12, 14.05)
            ..lineTo(17.46, 14.05)
            ..cubicTo(17.22, 15.32, 16.5, 16.4, 15.42, 17.12)
            ..lineTo(15.42, 19.6)
            ..lineTo(18.6, 19.6)
            ..cubicTo(20.46, 17.88, 21.6, 15.32, 21.6, 12.23)
            ..close(),
          blue,
        );
        canvas.drawPath(
          Path()
            ..moveTo(12, 22)
            ..cubicTo(14.7, 22, 16.96, 21.1, 18.6, 19.6)
            ..lineTo(15.42, 17.12)
            ..cubicTo(14.52, 17.72, 13.38, 18.08, 12, 18.08)
            ..cubicTo(9.4, 18.08, 7.19, 16.33, 6.4, 13.98)
            ..lineTo(3.12, 13.98)
            ..lineTo(3.12, 16.56)
            ..cubicTo(4.75, 19.79, 8.11, 22, 12, 22)
            ..close(),
          green,
        );
        canvas.drawPath(
          Path()
            ..moveTo(6.4, 13.98)
            ..cubicTo(6.2, 13.38, 6.08, 12.7, 6.08, 12)
            ..cubicTo(6.08, 11.3, 6.2, 10.62, 6.4, 10.02)
            ..lineTo(6.4, 7.44)
            ..lineTo(3.12, 7.44)
            ..cubicTo(2.4, 8.86, 2, 10.38, 2, 12)
            ..cubicTo(2, 13.62, 2.4, 15.14, 3.12, 16.56)
            ..close(),
          yellow,
        );
        canvas.drawPath(
          Path()
            ..moveTo(12, 5.92)
            ..cubicTo(13.47, 5.92, 14.78, 6.42, 15.81, 7.41)
            ..lineTo(18.66, 4.56)
            ..cubicTo(16.95, 2.97, 14.7, 2, 12, 2)
            ..cubicTo(8.11, 2, 4.75, 4.21, 3.12, 7.44)
            ..lineTo(6.4, 10.02)
            ..cubicTo(7.19, 7.67, 9.4, 5.92, 12, 5.92)
            ..close(),
          red,
        );

      case _Sns.apple:
        // Apple 로고 (흰색). 원본 좌표계 17x20 을 size 에 맞춰 정규화한다.
        final w = Paint()..color = Colors.white;
        final sx = size.width / 17.0;
        final sy = size.height / 20.0;
        canvas.save();
        canvas.scale(sx, sy);

        // 잎사귀
        canvas.drawPath(
          Path()
            ..moveTo(10.3, 3.2)
            ..cubicTo(10.9, 2.5, 11.3, 1.5, 11.2, 0.5)
            ..cubicTo(10.3, 0.5, 9.2, 1.1, 8.6, 1.8)
            ..cubicTo(8.0, 2.5, 7.6, 3.5, 7.7, 4.4)
            ..cubicTo(8.7, 4.5, 9.7, 3.9, 10.3, 3.2)
            ..close(),
          w,
        );
        // 몸통
        canvas.drawPath(
          Path()
            ..moveTo(11.2, 4.6)
            ..cubicTo(9.8, 4.5, 8.6, 5.4, 7.9, 5.4)
            ..cubicTo(7.2, 5.4, 6.2, 4.6, 5.0, 4.7)
            ..cubicTo(3.4, 4.7, 2.0, 5.9, 1.3, 7.7)
            ..cubicTo(-0.2, 11.3, 1.1, 15.9, 2.5, 18.0)
            ..cubicTo(3.2, 19.0, 4.1, 20.2, 5.2, 20.1)
            ..cubicTo(6.2, 20.1, 6.7, 19.4, 8.0, 19.4)
            ..cubicTo(9.3, 19.4, 9.6, 20.1, 10.7, 20.1)
            ..cubicTo(11.9, 20.1, 12.5, 19.0, 13.3, 17.9)
            ..cubicTo(14.0, 16.7, 14.4, 15.5, 14.4, 15.4)
            ..cubicTo(14.4, 15.4, 12.1, 14.5, 12.1, 12.0)
            ..cubicTo(12.1, 9.8, 13.9, 8.7, 14.0, 8.7)
            ..cubicTo(13.0, 7.2, 11.4, 7.0, 11.2, 4.6)
            ..close(),
          w,
        );
        canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_SnsLogoPainter old) => old.sns != sns;
}
