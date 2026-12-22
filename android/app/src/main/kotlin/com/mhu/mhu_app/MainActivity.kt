package com.mhu.mhu_app

import io.flutter.embedding.android.FlutterFragmentActivity

// local_auth's biometric prompt requires a FragmentActivity host on Android
// (it uses AndroidX's BiometricPrompt under the hood, which is built on
// FragmentManager) -- plain FlutterActivity doesn't provide one, so calling
// authenticate() against it throws immediately. That's the real cause of
// "biometric toggle fails to turn on": AuthPreferencesService.
// authenticateWithBiometrics() catches that exception and just returns
// false, so it looked like a silent no-op rather than an error.
class MainActivity: FlutterFragmentActivity()
