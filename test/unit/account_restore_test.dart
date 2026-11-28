import 'package:flutter_test/flutter_test.dart';
import 'package:seniorcare/services/account_restore.dart';

void main() {
  late List<String> calls;

  Future<RestoreOutcome> run({
    bool alreadyLinked = false,
    String linkResult = 'already_in_use',
    bool confirm = true,
    bool switched = true,
    bool unlinkThrows = false,
  }) {
    return restoreFromGoogle(
      alreadyLinked: alreadyLinked,
      link: () async {
        calls.add('link');
        return linkResult;
      },
      unlink: () async {
        calls.add('unlink');
        if (unlinkThrows) throw StateError('fail');
      },
      confirmReplace: () async {
        calls.add('confirm');
        return confirm;
      },
      switchAccount: () async {
        calls.add('switch');
        return switched;
      },
    );
  }

  setUp(() => calls = []);

  group('restoreFromGoogle', () {
    test('전에 연결한 계정이면 확인 후 그 계정으로 바꾼다', () async {
      expect(await run(), RestoreOutcome.restored);
      expect(calls, ['link', 'confirm', 'switch']);
    });

    test('확인에서 취소하면 계정을 바꾸지 않는다', () async {
      expect(await run(confirm: false), RestoreOutcome.declined);
      expect(calls, ['link', 'confirm']);
    });

    test('연결한 적 없는 계정이면 방금 연결한 것을 되돌려 지금 데이터를 그대로 둔다', () async {
      expect(await run(linkResult: 'success'), RestoreOutcome.notFound);
      expect(calls, ['link', 'unlink']);
    });

    test('되돌리기에 실패하면 error', () async {
      expect(await run(linkResult: 'success', unlinkThrows: true),
          RestoreOutcome.error);
    });

    test('Google 선택 창을 닫으면 아무것도 하지 않는다', () async {
      expect(await run(linkResult: 'cancelled'), RestoreOutcome.cancelled);
      expect(calls, ['link']);
    });

    test('이미 Google 이 연결된 상태면 선택 창을 띄우지 않는다', () async {
      expect(await run(alreadyLinked: true), RestoreOutcome.alreadyLinked);
      expect(calls, isEmpty);
    });

    test('연결 오류나 계정 전환 실패는 error', () async {
      expect(await run(linkResult: 'error'), RestoreOutcome.error);
      expect(await run(switched: false), RestoreOutcome.error);
    });
  });
}
