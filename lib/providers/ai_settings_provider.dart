import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/ai/ai_client.dart';
import '../services/ai/ai_settings.dart';

final aiSettingsStoreProvider = Provider<AiSettingsStore>(
  (ref) => AiSettingsStore(),
);

final aiClientProvider = Provider<AiClient>((ref) => AiClient());

/// 已保存的 AI 寻书配置；未保存为 null
final aiSettingsProvider =
    StateNotifierProvider<AiSettingsNotifier, AiSettings?>((ref) {
      return AiSettingsNotifier(
        ref.watch(aiSettingsStoreProvider),
        ref.watch(aiClientProvider),
      );
    });

class AiSettingsNotifier extends StateNotifier<AiSettings?> {
  final AiSettingsStore _store;
  final AiClient _client;

  AiSettingsNotifier(this._store, this._client) : super(_store.load());

  /// 规范化、校验、保存，再发一条极短请求验证可用。
  /// [apiKey] 为空表示沿用已保存的 Key。校验或测试失败抛 [AiServiceException]；
  /// 测试失败时配置仍已保存（与电脑端一致，方便用户改一项再试）。
  Future<void> saveAndTest(AiSettings input) async {
    final key = input.apiKey.trim().isEmpty && canReuseKey(input.baseUrl)
        ? state!.apiKey
        : input.apiKey;
    final settings = AiSettings(
      provider: input.provider,
      baseUrl: input.baseUrl,
      model: input.model,
      apiKey: key,
      tipCount: input.tipCount,
      extraPrompt: input.extraPrompt,
    ).normalized();
    final error = settings.validate();
    if (error != null) throw AiServiceException(error);
    // 保留失败的输入供编辑，但不把未通过测试的草稿当作可用配置。
    final draft = settings.normalized(pendingTest: true);
    await _store.save(draft);
    if (!mounted) return;
    state = draft;
    await _client.test(settings);
    if (!mounted || !identical(state, draft)) {
      throw const AiServiceException('配置已变更，请重新测试');
    }
    await _store.save(settings);
    if (mounted) state = settings;
  }

  /// 只向原接口发送已保存的密钥。
  bool canReuseKey(String baseUrl) =>
      state?.hasKey == true &&
      normalizeBaseUrl(baseUrl) == normalizeBaseUrl(state!.baseUrl);

  Future<List<String>> listModels(String baseUrl, String apiKey) async {
    final key = apiKey.trim().isNotEmpty
        ? apiKey.trim()
        : canReuseKey(baseUrl)
        ? state!.apiKey
        : '';
    if (key.isEmpty) throw const AiServiceException('请先填写 API Key');
    return _client.listModels(baseUrl, key);
  }
}
