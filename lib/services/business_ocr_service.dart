import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import 'api_key_service.dart';
import 'receipt_image_editor.dart';

/// 사업자등록증 인식 결과.
class BusinessInfoResult {
  const BusinessInfoResult({
    required this.success,
    this.errorMessage,
    this.businessName = '',
    this.businessNumber = '',
    this.ownerName = '',
    this.businessAddress = '',
    this.openDate = '',
    this.businessType = '',
    this.businessItem = '',
    this.confidence = 0,
  });

  final bool success;
  final String? errorMessage;

  /// 상호
  final String businessName;

  /// 사업자등록번호 (000-00-00000)
  final String businessNumber;

  /// 대표자
  final String ownerName;

  /// 사업장 소재지
  final String businessAddress;

  /// 개업연월일
  final String openDate;

  /// 업태
  final String businessType;

  /// 종목
  final String businessItem;

  final double confidence;

  factory BusinessInfoResult.error(String m) =>
      BusinessInfoResult(success: false, errorMessage: m);

  bool get isEmpty =>
      businessName.isEmpty && businessNumber.isEmpty && ownerName.isEmpty;

  /// 필수 항목이 모두 채워졌는지
  bool get isComplete =>
      businessName.isNotEmpty &&
      businessNumber.isNotEmpty &&
      ownerName.isNotEmpty;

  BusinessInfoResult copyWith({
    String? businessName,
    String? businessNumber,
    String? ownerName,
    String? businessAddress,
    String? openDate,
    String? businessType,
    String? businessItem,
  }) =>
      BusinessInfoResult(
        success: success,
        errorMessage: errorMessage,
        businessName: businessName ?? this.businessName,
        businessNumber: businessNumber ?? this.businessNumber,
        ownerName: ownerName ?? this.ownerName,
        businessAddress: businessAddress ?? this.businessAddress,
        openDate: openDate ?? this.openDate,
        businessType: businessType ?? this.businessType,
        businessItem: businessItem ?? this.businessItem,
        confidence: confidence,
      );
}

/// 사업자등록증 이미지에서 사업자 정보를 뽑아내는 서비스.
///
/// 영수증 OCR 과 같은 Gemini 엔드포인트를 쓰지만 프롬프트/스키마가 달라
/// 별도 서비스로 분리했다.
class BusinessOcrService {

  /// OCR 로 보내는 사진의 긴 변(px).
  ///
  /// 🔴 등록증은 글씨가 작다. 1200px 로 줄이면 등록번호 자릿수가 뭉개진다.
  static const int trimLongSide = 2000;

  static const String _baseUrl =
      'https://generativelanguage.googleapis.com/v1beta/models';

  /// 🔴 모델 이름을 여기에 직접 적지 않는다.
  ///
  /// 예전에는 `gemini-2.0-flash` 를 박아 두었는데, 구글이 그 모델을
  /// 내리면서 **HTTP 404 "no longer available"** 가 나고 인식이 통째로
  /// 죽었다. 영수증 OCR 은 `ApiKeyService` 에서 읽어 써서 멀짱했다.
  /// 둘이 같은 곳을 보게 해 두면 다음에 모델을 바꿀 때 한 군데만
  /// 고치면 된다. (프롬프트는 여전히 따로다 — 영수증 설정은 안 건드린다)
  Future<String?> _resolveApiKey() => ApiKeyService.resolveGeminiKey();

  /// 사업자등록증 **전용** 설정. 영수증 OCR 설정과 완전히 분리돼 있다.
  ///
  /// 🔴 사장님 지시(2026-11-30) — **아래 네 가지만** 받는다. 개업연월일·
  ///    업태·종목은 쓰는 곳이 없어 빼면 그만큼 틀릴 거리가 줄어든다.
  ///
  /// 🔴 법인 등록증은 라벨이 다르다. 그대로 읽으면 엉뚱한 값이 들어온다.
  ///    · 상호   개인 '상호'        / 법인 '법인명(단체명)'
  ///    · 대표자 개인 '성명'        / 법인 '대표자'
  ///    · 소재지 개인 '사업장 소재지' / 법인도 '사업장 소재지'
  ///      ↳ 법인의 **'본점 소재지' 는 다른 칸이다. 쓰면 안 된다.**
  ///    · 번호   사업자등록번호 10자리만. **법인등록번호 13자리는 아니다.**
  static const _prompt = '''
너는 대한민국 사업자등록증을 읽는 OCR 도우미다.
이미지에서 아래 네 항목만 찾아 JSON 으로만 답하라. 설명 문장은 절대 붙이지 마라.

{
  "businessName": "상호",
  "businessNumber": "사업자등록번호 (000-00-00000)",
  "ownerName": "대표자",
  "businessAddress": "사업장 소재지",
  "confidence": 0.0~1.0
}

항목별 규칙:
- businessName: 개인사업자는 '상호' 칸, 법인은 '법인명(단체명)' 칸을 읽는다.
- businessNumber: 맨 위 '등록번호' 의 **숫자 10자리**다. 000-00-00000 로
  정규화한다. 법인등록증 아래쪽의 '법인등록번호'(13자리, 000000-0000000)는
  절대 쓰지 마라. 숫자가 13자리면 그것은 법인등록번호이므로 무시한다.
- ownerName: 개인사업자는 '성명' 칸, 법인은 '대표자' 칸의 사람 이름이다.
- businessAddress: '사업장 소재지' 칸의 전체 주소다. 법인등록증에 함께
  적힌 '본점 소재지' 는 다른 칸이므로 쓰지 마라. 둘 다 있으면 반드시
  '사업장 소재지' 쪽을 쓴다.

공통 규칙:
- 찾지 못한 항목은 빈 문자열 "" 로 둔다. 추측해서 지어내지 마라.
- 상호의 '주식회사', '(주)' 같은 말은 그대로 유지한다.
- 사업자등록증이 아니면 모든 항목을 "" 로 두고 confidence 를 0 으로 한다.
''';

  Future<BusinessInfoResult> recognize({required XFile xFile}) async {
    final key = await _resolveApiKey();
    if (key == null) {
      return BusinessInfoResult.error('AI 설정에서 API 키를 먼저 등록해 주세요.');
    }

    try {
      Uint8List bytes = await xFile.readAsBytes();
      var mime = _detectMime(bytes, xFile.name);

      // 🔴 보내기 전에 손질한다. 두 가지 때문에 글자가 안 읽혔다.
      //    ① 휴대폰 사진은 EXIF 로만 회전을 적어 둔다. 그대로 보내면
      //       서버는 **옆으로 누운 그림**을 받는다 → 글자를 못 찾는다.
      //    ② 4000px 원본을 그대로 올리면 느리고 때로 잘린다.
      //    긴 변 2000px 은 등록증 작은 글씨가 살아 있는 선이다.
      //    (영수증 OCR 설정은 건드리지 않는다 — 여기만 손질한다)
      final fixed = await ReceiptImageEditor.transform(
        bytes,
        maxDimension: trimLongSide,
      );
      if (fixed != null && fixed.isNotEmpty) {
        bytes = fixed;
        mime = 'image/jpeg';   // 손질 결과는 늘 JPEG 다
      }

      final body = jsonEncode({
        'contents': [
          {
            'parts': [
              {'text': _prompt},
              {
                'inline_data': {
                  'mime_type': mime,
                  'data': base64Encode(bytes),
                }
              },
            ]
          }
        ],
        'generationConfig': {
          'temperature': 0.1,
          'maxOutputTokens': 1024,
          'responseMimeType': 'application/json',
        },
      });

      final model = ApiKeyService.defaultModel;
      final res = await http
          .post(
            Uri.parse('$_baseUrl/$model:generateContent?key=$key'),
            headers: {'Content-Type': 'application/json'},
            body: body,
          )
          .timeout(const Duration(seconds: 40));

      if (res.statusCode != 200) {
        // 🔴 이유를 로그에 남긴다. 404(모델 내려감)를 그냥 "서버
        //    오류" 로만 보여 주니, 무엇이 틀렸는지 알 길이 없었다.
        debugPrint('[biz-ocr] HTTP ${res.statusCode} '
            '모델=$model ${res.body}');
        return BusinessInfoResult.error(
            '인식 서버 오류 (${res.statusCode}). 잠시 후 다시 시도해 주세요.');
      }

      final decoded = jsonDecode(utf8.decode(res.bodyBytes))
          as Map<String, dynamic>;
      final candidates = decoded['candidates'] as List?;
      if (candidates == null || candidates.isEmpty) {
        return BusinessInfoResult.error('사업자등록증을 읽지 못했어요.');
      }
      final text = (((candidates.first
                  as Map<String, dynamic>)['content']
              as Map<String, dynamic>)['parts'] as List)
          .map((e) => (e as Map<String, dynamic>)['text'] ?? '')
          .join();

      return _parse(text);
    } catch (e) {
      return BusinessInfoResult.error(
          '인식 중 문제가 생겼어요. 네트워크를 확인해 주세요.');
    }
  }

  BusinessInfoResult _parse(String raw) {
    var s = raw.trim();
    if (s.startsWith('```')) {
      s = s.replaceAll(RegExp(r'^```(json)?'), '').replaceAll('```', '').trim();
    }
    try {
      final m = jsonDecode(s) as Map<String, dynamic>;
      final num conf = (m['confidence'] as num?) ?? 0;
      final result = BusinessInfoResult(
        success: true,
        businessName: (m['businessName'] ?? '').toString().trim(),
        businessNumber:
            normalizeBizNumber((m['businessNumber'] ?? '').toString()),
        ownerName: (m['ownerName'] ?? '').toString().trim(),
        businessAddress: (m['businessAddress'] ?? '').toString().trim(),
        openDate: (m['openDate'] ?? '').toString().trim(),
        businessType: (m['businessType'] ?? '').toString().trim(),
        businessItem: (m['businessItem'] ?? '').toString().trim(),
        confidence: conf.toDouble(),
      );
      // 🔴 번호가 있는데 체크섬이 틀리면 **번호만 비운다.** 나머지 칸은
      //    쓸 만하므로 버리지 않는다. 화면이 '일부만 읽었어요' 로 받는다.
      if (result.businessNumber.isNotEmpty &&
          !isValidBizNumber(result.businessNumber)) {
        return result.copyWith(businessNumber: '');
      }
      if (result.isEmpty) {
        return BusinessInfoResult.error(
            '사업자등록증이 아닌 것 같아요. 다시 촬영해 주세요.');
      }
      return result;
    } catch (_) {
      return BusinessInfoResult.error('인식 결과를 해석하지 못했어요.');
    }
  }

  String _detectMime(Uint8List b, String name) {
    if (b.length > 3 && b[0] == 0xFF && b[1] == 0xD8) return 'image/jpeg';
    if (b.length > 8 && b[0] == 0x89 && b[1] == 0x50) return 'image/png';
    final n = name.toLowerCase();
    if (n.endsWith('.png')) return 'image/png';
    if (n.endsWith('.webp')) return 'image/webp';
    if (n.endsWith('.heic')) return 'image/heic';
    return 'image/jpeg';
  }

  /// 숫자 10자리를 000-00-00000 형태로 정규화.
  static String normalizeBizNumber(String v) {
    final d = v.replaceAll(RegExp(r'[^0-9]'), '');
    if (d.length != 10) return v.trim();
    return '${d.substring(0, 3)}-${d.substring(3, 5)}-${d.substring(5)}';
  }

  /// 사업자등록번호 체크섬 검증 (국세청 규칙).
  static bool isValidBizNumber(String v) {
    final d = v.replaceAll(RegExp(r'[^0-9]'), '');
    if (d.length != 10) return false;
    const w = [1, 3, 7, 1, 3, 7, 1, 3, 5];
    var sum = 0;
    for (var i = 0; i < 9; i++) {
      sum += int.parse(d[i]) * w[i];
    }
    sum += (int.parse(d[8]) * 5) ~/ 10;
    final check = (10 - (sum % 10)) % 10;
    return check == int.parse(d[9]);
  }
}
