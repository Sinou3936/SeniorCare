import 'package:flutter_test/flutter_test.dart';
import 'package:seniorcare/services/family_link_service.dart';

void main() {
  group('familyLinkErrorMessage', () {
    test('없는 코드', () {
      expect(familyLinkErrorMessage('not-found', 'code-not-found'),
          '코드를 찾을 수 없어요. 다시 확인해주세요.');
    });

    test('만료된 코드', () {
      expect(familyLinkErrorMessage('failed-precondition', 'code-expired'),
          '만료된 코드예요. 부모님께 새 코드를 요청하세요.');
    });

    test('시도 초과', () {
      expect(familyLinkErrorMessage('resource-exhausted', 'too-many-attempts'),
          '여러 번 시도했어요. 10분 뒤에 다시 해주세요.');
    });

    test('서버 함수가 없거나 그 밖의 오류는 "코드를 못 찾음"으로 말하지 않는다', () {
      const generic = '연결하지 못했어요. 인터넷을 확인하고 다시 시도해주세요.';
      expect(familyLinkErrorMessage('not-found', 'NOT_FOUND'), generic);
      expect(familyLinkErrorMessage('unavailable', null), generic);
      expect(familyLinkErrorMessage('internal', 'INTERNAL'), generic);
    });
  });
}
