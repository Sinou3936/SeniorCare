import 'package:cloud_functions/cloud_functions.dart';

const _genericError = '연결하지 못했어요. 인터넷을 확인하고 다시 시도해주세요.';

/// 서버 함수 오류 → 화면 문구. [message] 는 서버가 넣은 사유.
String familyLinkErrorMessage(String code, String? message) => switch (message) {
      'code-not-found' => '코드를 찾을 수 없어요. 다시 확인해주세요.',
      'code-expired' => '만료된 코드예요. 부모님께 새 코드를 요청하세요.',
      'too-many-attempts' => '여러 번 시도했어요. 10분 뒤에 다시 해주세요.',
      _ => _genericError,
    };

/// 가족 연결 — 코드 확인과 연결은 서버(Cloud Functions `linkFamily`)가 처리한다.
class FamilyLinkService {
  /// 성공하면 seniorUid, 실패하면 화면에 보일 error.
  static Future<({String? seniorUid, String? error})> link(String code) async {
    try {
      final result = await FirebaseFunctions.instanceFor(region: 'asia-northeast3')
          .httpsCallable('linkFamily')
          .call<Map<String, dynamic>>({'code': code});
      return (seniorUid: result.data['seniorUid'] as String, error: null);
    } on FirebaseFunctionsException catch (e) {
      return (seniorUid: null, error: familyLinkErrorMessage(e.code, e.message));
    } catch (_) {
      return (seniorUid: null, error: _genericError);
    }
  }
}
