import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../providers/ai_settings_provider.dart';
import '../../services/ai/ai_providers.dart';
import '../../services/ai/ai_settings.dart';
import '../../widgets/app_toast.dart';
import 'widgets/ai_model_picker.dart';
import 'widgets/finder_stack.dart';
import 'widgets/prescriber_input_section.dart';

/// AI 寻书设置（BYOK + 寻书偏好），与 OlibTauri `AiConfigDialog.tsx` 一致。
/// 保存并测试通过后 `pop(true)`，调用方据此继续被中断的寻书。
class AiConfigScreen extends ConsumerStatefulWidget {
  const AiConfigScreen({super.key});

  @override
  ConsumerState<AiConfigScreen> createState() => _AiConfigScreenState();
}

class _AiConfigScreenState extends ConsumerState<AiConfigScreen> {
  late String _provider;
  late int _tipCount;
  bool _advanced = false;
  bool _preferences = false;
  bool get _hasKey =>
      ref.read(aiSettingsProvider.notifier).canReuseKey(_baseUrl.text);
  bool get _busy => _saving || _loadingModels;
  bool get _zh => Localizations.localeOf(context).languageCode == 'zh';
  final _baseUrl = TextEditingController();
  final _apiKey = TextEditingController();
  final _model = TextEditingController();
  final _extra = TextEditingController();

  bool _obscureKey = true;
  bool _loadingModels = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final saved = ref.read(aiSettingsProvider);
    final s = saved ?? AiSettings.initial();
    _provider = s.provider;
    _tipCount = s.tipCount;
    _advanced = findAiProvider(s.provider)?.baseUrl != s.baseUrl;
    _preferences = s.extraPrompt.isNotEmpty;
    _baseUrl.text = s.baseUrl;
    _model.text = s.model;
    _extra.text = s.extraPrompt;
  }

  @override
  void dispose() {
    _baseUrl.dispose();
    _apiKey.dispose();
    _model.dispose();
    _extra.dispose();
    super.dispose();
  }

  /// 切换服务商：换地址、清空模型（不同服务商模型名不通用）
  void _selectProvider(String id) {
    final preset = findAiProvider(id);
    setState(() {
      _provider = id;
      final saved = ref.read(aiSettingsProvider);
      final restore = saved?.provider == id;
      _baseUrl.text = restore ? saved!.baseUrl : preset?.baseUrl ?? '';
      _apiKey.clear();
      _obscureKey = true;
      _advanced = preset == null || _baseUrl.text != preset.baseUrl;
      _model.text = restore ? saved!.model : '';
      _error = null;
    });
  }

  Future<void> _fetchModels(bool isZh) async {
    FocusScope.of(context).unfocus();
    if (!_validAddress()) return;
    setState(() {
      _loadingModels = true;
      _error = null;
    });
    try {
      final list = await ref
          .read(aiSettingsProvider.notifier)
          .listModels(_baseUrl.text, _apiKey.text);
      if (!mounted) return;
      if (list.isEmpty) {
        setState(
          () => _error = isZh
              ? '该服务商没有返回模型列表，请手动填写模型名'
              : 'No models returned; please type the model name',
        );
        return;
      }
      final picked = await showAiModelPicker(
        context,
        models: list,
        current: _model.text,
        isZh: isZh,
      );
      if (picked != null && mounted) setState(() => _model.text = picked);
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _error = isZh
            ? '获取模型列表失败（可手动填写模型名）：$e'
            : 'Failed to load models (you can type one): $e',
      );
    } finally {
      if (mounted) setState(() => _loadingModels = false);
    }
  }

  Future<void> _save(bool isZh) async {
    FocusScope.of(context).unfocus();
    if (!_validAddress()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(aiSettingsProvider.notifier)
          .saveAndTest(
            AiSettings(
              provider: _provider,
              baseUrl: _baseUrl.text,
              model: _model.text,
              apiKey: _apiKey.text,
              tipCount: _tipCount,
              extraPrompt: _extra.text,
            ),
          );
      if (!mounted) return;
      AppToast.success(isZh ? '已保存，AI 服务可用' : 'Saved. AI service is ready');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      // 保存成功但测试失败时 Key 已入库，提示改为「已保存」
      setState(() {
        if (_hasKey &&
            ref.read(aiSettingsProvider)?.apiKey == _apiKey.text.trim()) {
          _apiKey.clear();
        }
        _error = e.toString();
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openSignup(String url, bool isZh) async {
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
    } on PlatformException catch (e) {
      debugPrint('[AiConfig] open signup page failed: $e');
    }
    if (!opened) {
      await Clipboard.setData(ClipboardData(text: url));
      AppToast.success(isZh ? '打不开浏览器，链接已复制' : 'Link copied');
    }
  }

  bool _validAddress() {
    final uri = Uri.tryParse(_baseUrl.text.trim());
    if (uri != null &&
        uri.host.isNotEmpty &&
        ['https', 'http'].contains(uri.scheme)) {
      return true;
    }
    setState(() {
      _advanced = true;
      _error = _zh ? '请填写完整的接口地址' : 'Enter the full service URL';
    });
    return false;
  }

  Future<void> _chooseProvider() async {
    final zh = _zh;
    final id = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: Text(
                  zh ? '选择服务商' : 'Choose a provider',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              for (final p in [...aiProviders, null])
                ListTile(
                  key: ValueKey(p?.id ?? customProviderId),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  title: Text(p?.name ?? (zh ? '自定义服务' : 'Custom provider')),
                  subtitle: Text(
                    p == null
                        ? (zh ? '兼容 OpenAI 的接口' : 'OpenAI-compatible API')
                        : Uri.parse(p.baseUrl).host,
                  ),
                  selected: _provider == (p?.id ?? customProviderId),
                  trailing: _provider == (p?.id ?? customProviderId)
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onTap: () =>
                      Navigator.pop(context, p?.id ?? customProviderId),
                ),
            ],
          ),
        ),
      ),
    );
    if (mounted && id != null && id != _provider) _selectProvider(id);
  }

  Widget _label(String text, {Widget? action}) => Row(
    children: [
      Expanded(
        child: Text(
          text,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
        ),
      ),
      ?action,
    ],
  );

  InputDecoration _field(String hint, IconData icon, {Widget? suffix}) {
    final cs = Theme.of(context).colorScheme;
    final edge = OutlineInputBorder(
      borderRadius: BorderRadius.circular(15),
      borderSide: BorderSide.none,
    );
    return InputDecoration(
      filled: true,
      fillColor: cs.surfaceContainerLow,
      hintText: hint,
      hintStyle: TextStyle(fontSize: 14, color: cs.onSurfaceVariant),
      prefixIcon: Icon(icon, size: 20, color: cs.onSurfaceVariant),
      suffixIcon: suffix,
      contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
      border: edge,
      enabledBorder: edge,
      focusedBorder: edge.copyWith(
        borderSide: BorderSide(color: cs.primary, width: 1.4),
      ),
    );
  }

  Widget _fold(
    String label,
    bool expanded,
    VoidCallback toggle, {
    String? summary,
  }) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: toggle,
      borderRadius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 58),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (summary != null)
              Expanded(
                child: Text(
                  summary,
                  textAlign: TextAlign.end,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                ),
              ),
            const SizedBox(width: 6),
            AnimatedRotation(
              turns: expanded ? 0.5 : 0,
              duration: motion(context, 220),
              child: Icon(
                Icons.expand_more_rounded,
                size: 21,
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _address() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      key: const Key('serviceUrl'),
      controller: _baseUrl,
      keyboardType: TextInputType.url,
      autocorrect: false,
      onChanged: (_) => setState(() {
        _error = null;
      }),
      decoration: _field('https://…/v1', Icons.link_rounded),
    ),
  );

  Widget _preferencesPanel(bool zh) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          zh ? '每次推荐' : 'Books per search',
          style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (final n in {...tipCountOptions, _tipCount})
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: ChoiceChip(
                    label: Center(child: Text(zh ? '$n 本' : '$n')),
                    showCheckmark: false,
                    selected: n == _tipCount,
                    selectedColor: cs.primary.withValues(alpha: .12),
                    labelStyle: TextStyle(
                      color: n == _tipCount ? cs.primary : cs.onSurface,
                    ),
                    side: BorderSide(
                      color: n == _tipCount
                          ? cs.primary.withValues(alpha: .35)
                          : cs.outlineVariant,
                    ),
                    onSelected: (_) => setState(() => _tipCount = n),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _extra,
          minLines: 1,
          maxLines: 3,
          maxLength: maxExtraPromptChars,
          decoration: _field(
            zh ? '补充要求，如优先推荐中文书' : 'Extra preferences',
            Icons.notes_rounded,
          ),
        ),
      ],
    );
  }

  Widget _banner(bool guide) {
    final zh = _zh;
    final cs = Theme.of(context).colorScheme;
    final saved = ref.watch(aiSettingsProvider);
    final retry = saved?.needsTest == true && !_saving;
    final caption = retry
        ? (zh ? '上次连接未通过，请检查密钥与模型。' : 'Check your key and model, then retry.')
        : guide
        ? (zh
              ? '首次使用 AI 寻书，先选择服务商并填写密钥。'
              : 'Connect your AI provider to get recommendations.')
        : (zh ? '密钥仅保存在这台设备上。' : 'Your key is saved on this device.');
    final secondary = TextStyle(
      fontSize: 13,
      color: cs.onSurfaceVariant,
      height: 1.55,
    );

    return Arrive(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 18, 12, 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            colors: [
              cs.primary.withValues(alpha: .095),
              cs.primary.withValues(alpha: .028),
            ],
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    zh ? '连接 AI 服务' : 'Connect your AI',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(caption, style: secondary),
                ],
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: MediaQuery.sizeOf(context).width < 350 ? 85 : 120,
              child: const AspectRatio(aspectRatio: 2, child: SeaBook()),
            ),
          ],
        ),
      ),
    );
  }

  Widget _providerButton(AiProvider? preset) {
    final cs = Theme.of(context).colorScheme;
    final zh = _zh;
    return Material(
      color: cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        key: const Key('chooseProvider'),
        borderRadius: BorderRadius.circular(15),
        onTap: _chooseProvider,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Icon(Icons.cloud_outlined, size: 21, color: cs.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  preset?.name ?? (zh ? '自定义服务' : 'Custom provider'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                  ),
                ),
              ),
              Icon(
                Icons.expand_more_rounded,
                color: cs.onSurfaceVariant,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _keyField() {
    final zh = _zh;
    return TextField(
      key: const Key('apiKey'),
      controller: _apiKey,
      obscureText: _obscureKey,
      autocorrect: false,
      enableSuggestions: false,
      enableIMEPersonalizedLearning: false,
      textInputAction: TextInputAction.next,
      decoration: _field(
        _hasKey
            ? (zh ? '已保存，留空不改' : 'Saved, leave blank to keep')
            : (zh ? '粘贴服务商提供的密钥' : 'Paste your API key'),
        Icons.key_rounded,
        suffix: IconButton(
          tooltip: _obscureKey
              ? (zh ? '显示密钥' : 'Show key')
              : (zh ? '隐藏密钥' : 'Hide key'),
          onPressed: () => setState(() => _obscureKey = !_obscureKey),
          icon: Icon(
            _obscureKey
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
            size: 20,
          ),
        ),
      ),
    );
  }

  Widget _modelField() {
    final zh = _zh;
    return TextField(
      key: const Key('aiModel'),
      controller: _model,
      autocorrect: false,
      decoration: _field(
        zh ? '填写模型名称' : 'Model name',
        Icons.layers_outlined,
        suffix: ListenableBuilder(
          listenable: _apiKey,
          builder: (context, _) => TextButton(
            onPressed: _busy || (_apiKey.text.trim().isEmpty && !_hasKey)
                ? null
                : () => _fetchModels(zh),
            child: _loadingModels
                ? const SizedBox.square(
                    dimension: 17,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(zh ? '获取模型' : 'Fetch'),
          ),
        ),
      ),
    );
  }

  Widget _form(bool guide) {
    final zh = _zh;
    final cs = Theme.of(context).colorScheme;
    final secondary = TextStyle(fontSize: 13, color: cs.onSurfaceVariant);
    final preset = findAiProvider(_provider);
    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(21, 6, 21, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _banner(guide),
          const SizedBox(height: 22),
          _label(zh ? '服务商' : 'Provider'),
          const SizedBox(height: 10),

          _providerButton(preset),
          if (preset == null) ...[
            const SizedBox(height: 16),
            _label(zh ? '接口地址' : 'Base URL'),
            const SizedBox(height: 10),
            _address(),
          ],
          const SizedBox(height: 10),
          _label(
            'API Key',
            action: preset != null
                ? TextButton(
                    onPressed: () => _openSignup(preset.signupUrl, zh),
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(48, 44),
                    ),
                    child: Text(zh ? '服务商官网' : 'Provider site'),
                  )
                : null,
          ),
          if (preset == null) const SizedBox(height: 10),

          _keyField(),
          if (_provider == 'zhipu')
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                zh
                    ? 'Coding Plan 套餐 Key 不通用'
                    : 'Coding Plan keys are not supported',
                style: secondary,
              ),
            ),
          const SizedBox(height: 20),
          _label(zh ? '模型' : 'Model'),
          const SizedBox(height: 10),

          _modelField(),
          const SizedBox(height: 20),
          Divider(height: 1, color: cs.outlineVariant.withValues(alpha: .65)),
          if (preset != null) ...[
            _fold(
              zh ? '接口地址' : 'Base URL',
              _advanced,
              () => setState(() => _advanced = !_advanced),
              summary: _advanced ? null : Uri.tryParse(_baseUrl.text)?.host,
            ),
            AnimatedSize(
              duration: motion(context, 260),
              alignment: Alignment.topCenter,
              child: _advanced ? _address() : const SizedBox.shrink(),
            ),
            Divider(height: 1, color: cs.outlineVariant.withValues(alpha: .65)),
          ],
          _fold(
            zh ? '寻书偏好' : 'Preferences',
            _preferences,
            () => setState(() => _preferences = !_preferences),
            summary: zh ? '每次推荐 $_tipCount 本' : '$_tipCount books',
          ),
          AnimatedSize(
            duration: motion(context, 260),
            alignment: Alignment.topCenter,
            child: _preferences
                ? _preferencesPanel(zh)
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final zh = _zh;
    final cs = Theme.of(context).colorScheme;
    final guide = ModalRoute.of(context)?.settings.arguments == true;
    final secondary = TextStyle(
      fontSize: 13,
      color: cs.onSurfaceVariant,
      height: 1.55,
    );
    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: Column(
              children: [
                SizedBox(
                  height: 54,
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.chevron_left_rounded),
                        tooltip: MaterialLocalizations.of(
                          context,
                        ).backButtonTooltip,
                        onPressed: () => Navigator.maybePop(context),
                      ),
                      Expanded(
                        child: Text(
                          zh ? 'AI 寻书设置' : 'AI Finder Settings',
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: AbsorbPointer(absorbing: _busy, child: _form(guide)),
                ),
                if (_error != null)
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(context).height * .13,
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 6,
                      ),
                      child: SelectableText(
                        _error!,
                        style: TextStyle(
                          color: cs.error,
                          fontSize: 13,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(21, 6, 21, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (guide && MediaQuery.viewInsetsOf(context).bottom == 0)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text(
                            zh
                                ? '密钥保存在本机。测试通过后自动进入寻书。'
                                : 'Key saved locally. Continue after testing.',
                            textAlign: TextAlign.center,
                            style: secondary,
                          ),
                        ),
                      FilledButton(
                        onPressed: _busy ? null : () => _save(zh),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: _saving
                            ? Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(zh ? '正在测试连接…' : 'Testing…'),
                                ],
                              )
                            : Text(
                                zh ? '保存并测试' : 'Save & test',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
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
}
