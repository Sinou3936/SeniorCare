import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

class AuthService {
  static final _auth = FirebaseAuth.instance;
  static final _googleSignIn = GoogleSignIn();

  /// 마지막 연결 시도에서 "전에 쓰던 계정"으로 판명된 Google 자격 — 복원에 사용
  static AuthCredential? _existingCredential;

  static User? get currentUser => _auth.currentUser;
  static String? get uid => _auth.currentUser?.uid;
  static bool get isLinkedWithGoogle =>
      _auth.currentUser?.providerData.any((p) => p.providerId == 'google.com') ?? false;

  // User.isAnonymous 는 연결을 되돌린(unlink) 뒤에도 false 로 남을 수 있어 연결 여부로 판단
  static bool get isAnonymous => !isLinkedWithGoogle;

  static Future<void> signInAnonymously() async {
    if (_auth.currentUser != null) return;
    await _auth.signInAnonymously();
  }

  /// 익명 계정 → Google 계정 연결 (업그레이드)
  /// 반환값: 'success' | 'cancelled' | 'already_in_use' | 'already_linked' | 'error'
  static Future<String> linkWithGoogle() async {
    if (isLinkedWithGoogle) return 'already_linked';
    AuthCredential? credential;
    try {
      await _googleSignIn.signOut(); // 매번 계정 선택 창을 띄운다
      final googleUser = await _googleSignIn.signIn();
      if (googleUser == null) return 'cancelled';

      final googleAuth = await googleUser.authentication;
      credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      await _auth.currentUser!.linkWithCredential(credential);
      return 'success';
    } on FirebaseAuthException catch (e) {
      if (e.code == 'credential-already-in-use') {
        _existingCredential = e.credential ?? credential;
        return 'already_in_use';
      }
      return 'error';
    } catch (_) {
      return 'error';
    }
  }

  /// `linkWithGoogle` 이 'already_in_use' 였던 계정으로 로그인 → 그 계정의 데이터를 쓰게 된다.
  static Future<bool> signInWithExistingAccount() async {
    final credential = _existingCredential;
    if (credential == null) return false;
    try {
      await _auth.signInWithCredential(credential);
      _existingCredential = null;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 방금 한 Google 연결을 되돌린다. 계정(uid)과 데이터는 그대로.
  static Future<void> unlinkGoogle() async {
    await _auth.currentUser?.unlink('google.com');
    await _googleSignIn.signOut();
  }

  /// Google 로그아웃 (계정 연결 해제 시)
  static Future<void> signOut() async {
    await _googleSignIn.signOut();
    await _auth.signOut();
  }
}
