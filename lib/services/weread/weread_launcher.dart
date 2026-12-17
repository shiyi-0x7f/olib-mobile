import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../utils/locale_utils.dart';
import '../../widgets/app_toast.dart';

Future<bool> launchWeReadHome() async {
  if (kIsWeb) return false;
  try {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return await launchUrl(
        Uri.https('weread.qq.com', '/'),
        mode: LaunchMode.externalNonBrowserApplication,
      );
    }
    if (defaultTargetPlatform != TargetPlatform.android) return false;
    const intent = AndroidIntent(
      action: 'android.intent.action.MAIN',
      category: 'android.intent.category.LAUNCHER',
      package: 'com.tencent.weread',
    );
    if (await intent.canResolveActivity() != true) return false;
    await intent.launch();
    return true;
  } catch (error) {
    debugPrint('Failed to launch WeRead app: ${error.runtimeType}');
    return false;
  }
}

Future<void> openWeReadApp(BuildContext context) async {
  if (!await launchWeReadHome() && context.mounted) {
    AppToast.error(
      getLocalizedText(
        context,
        '无法打开微信读书，请在应用商店安装或更新微信读书。',
        'Could not open WeRead. Install or update it in your app store.',
      ),
    );
  }
}
