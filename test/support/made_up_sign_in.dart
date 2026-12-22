// A made-up member who is signed in, so that a window under test gets as far
// as the made-up server of the test. The two platform packages come with
// firebase_core and firebase_auth.
// ignore_for_file: depend_on_referenced_packages
import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter_test/flutter_test.dart';

/// Signs the member in; once for a whole file of tests.
Future<void> signInMadeUp() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupFirebaseCoreMocks();
  await Firebase.initializeApp();
  FirebaseAuthPlatform.instance = _Auth();
}

class _Auth extends FirebaseAuthPlatform {
  _Auth() : super();
  _User? _u;
  @override
  FirebaseAuthPlatform delegateFor({required FirebaseApp app}) => this;
  @override
  FirebaseAuthPlatform setInitialValues(
          {InternalUserDetails? currentUser, String? languageCode}) =>
      this;
  @override
  UserPlatform? get currentUser => _u ??= _User(this);
}

class _Mf extends MultiFactorPlatform {
  _Mf(super.auth);
}

class _User extends UserPlatform {
  _User(FirebaseAuthPlatform auth)
      : super(
            auth,
            _Mf(auth),
            InternalUserDetails(
                userInfo: InternalUserInfo(
                    uid: 'u-made-up',
                    isAnonymous: false,
                    isEmailVerified: true),
                providerData: []));
  @override
  Future<String?> getIdToken(bool forceRefresh) async => 'made-up';
}
