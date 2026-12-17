import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/feedback.dart';
import '../../providers/backend_auth_provider.dart';
import '../../providers/feedback_provider.dart';
import '../../routes/app_routes.dart';
import '../../services/feedback_api.dart';
import '../../utils/locale_utils.dart' as locale_utils;
import '../../widgets/app_toast.dart';
import '../../widgets/library_panorama.dart';
import 'widgets/letter_stamp.dart';
import 'widgets/feedback_form_widgets.dart';

/// 意见反馈表单（提交到 SCC 统一反馈）。
///
/// 类型、功能区点选，只有一个描述框需要打字（标题由描述首行推导）；
/// 问题类反馈额外显示影响程度。
class FeedbackScreen extends ConsumerStatefulWidget {
  /// 从出错位置进入时的预填（见 `ReportProblemButton`）；从设置进入为 null。
  final FeedbackPrefill? prefill;

  const FeedbackScreen({super.key, this.prefill});

  @override
  ConsumerState<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends ConsumerState<FeedbackScreen> {
  static const _contentMax = 2000;

  final _formKey = GlobalKey<FormState>();
  final _contentCtrl = TextEditingController();
  late final FeedbackSubmitter _submitter;
  String _prefilledContent = '';

  String? _type;
  String? _area;
  String? _severity;
  bool _consent = readDiagnosticsConsent();
  bool _submitting = false;
  bool _awaitingAuthorization = false;
  bool _triedSubmit = false;
  String? _errorMessage;
  String? _errorDetail;

  bool get _isProblem => feedbackProblemTypes.contains(_type);

  /// 预填的内容不算用户输入：没改动就返回不必确认放弃。
  bool get _isDirty {
    final p = widget.prefill;
    return _type != p?.type ||
        _area != p?.area ||
        _severity != null ||
        _contentCtrl.text.trim() != _prefilledContent.trim();
  }

  @override
  void initState() {
    super.initState();
    _submitter = FeedbackSubmitter(ref.read(feedbackApiProvider));
    _applyPrefill(widget.prefill);
  }

  void _applyPrefill(FeedbackPrefill? p) {
    if (p == null) return;
    _type = p.type;
    _area = p.area;
    // 出错位置带来的错误详情接在描述后面，只有一个描述框
    final summary = (p.summary ?? '').trim();
    final detail = (p.errorDetail ?? '').trim();
    _prefilledContent = _clip(
      [summary, detail].where((s) => s.isNotEmpty).join('\n\n'),
      _contentMax,
    );
    _contentCtrl.text = _prefilledContent;
  }

  static String _clip(String? s, int max) {
    final v = (s ?? '').trim();
    return v.characters.take(max).toString();
  }

  @override
  void dispose() {
    _contentCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isZh = locale_utils.isZhLocale(context);
    final diagnostics = ref.watch(deviceDiagnosticsProvider);
    final diag = diagnostics.valueOrNull;
    final unsupported = diag != null && diag.platform == null;
    final authorized = ref.watch(
      backendAuthProvider.select((auth) => auth.isAuthorized),
    );
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final compact =
        MediaQuery.viewInsetsOf(context).bottom > 0 ||
        MediaQuery.sizeOf(context).height < 660;
    return PopScope(
      canPop: !_isDirty && !_submitting,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _submitting) return;
        if (await _confirmDiscard(isZh) && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        backgroundColor: LibraryPanorama.paper(context),
        appBar: LibraryAppBar(
          title: isZh ? '意见反馈' : 'Feedback',
          focus: .42,
          compact: compact,
          actions: [
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: LibraryPanorama.ink(context),
              ),
              onPressed: _submitting
                  ? null
                  : () {
                      FocusScope.of(context).unfocus();
                      Navigator.pushNamed(
                        context,
                        AppRoutes.myFeedback,
                        arguments: AppRoutes.feedback,
                      );
                    },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.markunread_mailbox_outlined, size: 18),
                  const SizedBox(width: 6),
                  Text(isZh ? '我的反馈' : 'Mine'),
                ],
              ),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 26),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 540),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _letter(isZh, compact),
                      const SizedBox(height: 12),
                      if (diagnostics.hasError)
                        TextButton.icon(
                          onPressed: () =>
                              ref.invalidate(deviceDiagnosticsProvider),
                          icon: const Icon(Icons.refresh),
                          label: Text(
                            isZh ? '设备信息读取失败，重试' : 'Device check failed. Retry',
                          ),
                        )
                      else if (!unsupported)
                        AbsorbPointer(
                          absorbing: _submitting,
                          child: DiagnosticsConsentTile(
                            value: _consent,
                            diagnostics: diag,
                            isZh: isZh,
                            onChanged: (value) async {
                              setState(() => _consent = value);
                              try {
                                await saveDiagnosticsConsent(value);
                              } catch (error) {
                                AppToast.error(
                                  isZh
                                      ? '此次选择仅对当前反馈生效'
                                      : 'This choice only applies to this feedback',
                                );
                              }
                            },
                          ),
                        ),
                      if (_errorMessage != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6, bottom: 10),
                          child: FeedbackErrorBanner(
                            message: _errorMessage!,
                            detail: _errorDetail,
                            isZh: isZh,
                            onDismiss: () => setState(
                              () => _errorMessage = _errorDetail = null,
                            ),
                          ),
                        ),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: (_submitting || diag == null || unsupported)
                            ? null
                            : () => _submit(isZh, diag),
                        icon: _submitting
                            ? const SizedBox.square(
                                dimension: 19,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Transform.rotate(
                                angle: -.55,
                                child: const Icon(Icons.send_rounded, size: 19),
                              ),
                        label: Text(
                          unsupported
                              ? (isZh ? '当前平台暂不支持提交' : 'Platform unsupported')
                              : _submitting
                              ? (isZh ? '提交中…' : 'Sending…')
                              : (isZh ? '提交反馈' : 'Send feedback'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (!authorized && !unsupported)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(
                            isZh
                                ? '提交需微信扫码，可在「我的反馈」查看进度'
                                : 'Sign in with WeChat to send and track your feedback.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _letter(bool isZh, bool compact) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final large = MediaQuery.textScalerOf(context).scale(14) > 18;
    final missing = _triedSubmit && (_type == null || _area == null);
    return AbsorbPointer(
      absorbing: _submitting,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.brightness == Brightness.dark
              ? const Color(0xff142440)
              : Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [
            BoxShadow(
              color: Color(0x10143468),
              blurRadius: 24,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 13, 18, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!compact)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        isZh ? '致 Olib 团队' : 'Dear Olib team,',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontFamily: 'serif',
                          letterSpacing: .6,
                          fontWeight: FontWeight.w700,
                          color: LibraryPanorama.ink(context),
                        ),
                      ),
                    ),
                    const LetterStamp(),
                  ],
                ),
              TextFormField(
                controller: _contentCtrl,
                minLines: compact ? 3 : 5,
                maxLines: compact ? 6 : 10,
                maxLength: _contentMax,
                style: theme.textTheme.bodyLarge?.copyWith(
                  height: 1.75,
                  color: LibraryPanorama.ink(context),
                ),
                textInputAction: TextInputAction.newline,
                decoration: InputDecoration(
                  hintText: _contentHint(isZh),
                  hintMaxLines: 4,
                  hintStyle: TextStyle(
                    color: cs.onSurfaceVariant.withValues(alpha: .8),
                    fontWeight: FontWeight.w400,
                  ),
                  filled: false,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  errorBorder: InputBorder.none,
                  focusedErrorBorder: InputBorder.none,
                  errorMaxLines: 3,
                  counterStyle: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? (isZh ? '请写下遇到的问题或建议' : 'Describe your issue or idea')
                    : null,
                autovalidateMode: _triedSubmit
                    ? AutovalidateMode.onUserInteraction
                    : AutovalidateMode.disabled,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              Divider(
                height: 1,
                color: cs.outlineVariant.withValues(alpha: .6),
              ),
              Flex(
                direction: large ? Axis.vertical : Axis.horizontal,
                children: [
                  Flexible(
                    flex: large ? 0 : 1,
                    fit: FlexFit.tight,
                    child: FeedbackPicker(
                      label: isZh ? '反馈类型' : 'Type',
                      options: feedbackTypes,
                      value: _type,
                      isZh: isZh,
                      invalid: _triedSubmit && _type == null,
                      onChanged: (value) => setState(() {
                        _type = value;
                        if (!_isProblem) _severity = null;
                      }),
                    ),
                  ),
                  if (!large)
                    SizedBox(
                      height: 17,
                      child: VerticalDivider(
                        width: 16,
                        color: cs.outlineVariant,
                      ),
                    ),
                  Flexible(
                    flex: large ? 0 : 1,
                    fit: FlexFit.tight,
                    child: FeedbackPicker(
                      label: isZh ? '涉及功能' : 'Feature',
                      options: feedbackAreas,
                      value: _area,
                      isZh: isZh,
                      invalid: _triedSubmit && _area == null,
                      onChanged: (value) => setState(() => _area = value),
                    ),
                  ),
                ],
              ),
              if (missing)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    isZh
                        ? '请选择${[if (_type == null) '反馈类型', if (_area == null) '涉及功能'].join('和')}'
                        : 'Choose ${[if (_type == null) 'a type', if (_area == null) 'a feature'].join(' and ')}',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(color: cs.error),
                  ),
                ),
              AnimatedSize(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                child: _isProblem
                    ? Column(
                        children: [
                          const Divider(height: 1),
                          FeedbackPicker(
                            label: isZh ? '影响程度' : 'Impact',
                            options: feedbackSeverities,
                            value: _severity,
                            optional: true,
                            isZh: isZh,
                            onChanged: (v) => setState(() => _severity = v),
                          ),
                        ],
                      )
                    : const SizedBox(width: double.infinity),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _contentHint(bool isZh) {
    if (_type == 'feature') {
      return isZh
          ? '希望增加什么功能？什么时候会用到？'
          : 'What would you like to add? When would you use it?';
    }
    if (_isProblem) {
      return isZh ? '刚才做了哪些操作？遇到了什么问题？' : 'What did you do, and what happened?';
    }
    return isZh
        ? '写下使用中遇到的问题，或是你对 Olib 的新想法…'
        : 'What happened, or what would make Olib better for you?';
  }

  Future<void> _submit(bool isZh, DeviceDiagnostics diag) async {
    if (_submitting || _awaitingAuthorization) return;
    FocusScope.of(context).unfocus();
    setState(() => _triedSubmit = true);
    final formOk = _formKey.currentState!.validate();
    if (!formOk || _type == null || _area == null) return;

    // 必须登录 SCC：未登录先扫码，扫码成功后继续提交
    if (!ref.read(backendAuthProvider).isAuthorized) {
      _awaitingAuthorization = true;
      try {
        final ok = await Navigator.pushNamed(context, AppRoutes.qrAuth);
        if (ok != true || !mounted) return;
      } finally {
        _awaitingAuthorization = false;
      }
    }
    final auth = ref.read(backendAuthProvider);
    if (!auth.isAuthorized) return;
    final token = auth.jwt!;

    setState(() {
      _submitting = true;
      _errorMessage = _errorDetail = null;
    });
    try {
      await _submitter.submit(
        token: token,
        diagnostics: diag,
        draft: FeedbackDraft(
          type: _type!,
          area: _area!,
          severity: _isProblem ? _severity : null,
          content: _contentCtrl.text,
          diagnosticsConsent: _consent && diag.summary.isNotEmpty,
        ),
      );
      if (!mounted) return;
      ref.invalidate(myFeedbackProvider);
      setState(() => _submitting = false);
      await _showSuccess(isZh);
    } on FeedbackApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 401 && ref.read(backendAuthProvider).jwt == token) {
        // 本地判有效但服务端拒绝 → 清掉失效 token，下次提交会弹扫码
        await ref.read(backendAuthProvider.notifier).logout();
      }
      _showError(_messageFor(e, isZh), e.toString());
    } catch (e) {
      _showError(isZh ? '提交失败，请稍后重试' : 'Submit failed, please retry', '$e');
    }
  }

  String _messageFor(FeedbackApiException e, bool isZh) =>
      switch (e.statusCode) {
        401 =>
          isZh
              ? '登录已失效，请再次点击提交并重新扫码'
              : 'Session expired. Tap submit again to sign in.',
        403 => isZh ? '反馈通道暂时关闭' : 'Feedback is currently disabled',
        422 => isZh ? '内容格式有误' : 'Invalid content',
        429 =>
          isZh
              ? '提交太频繁了，请一小时后再试'
              : 'Too many submissions, try again in an hour',
        null => isZh ? '网络连接失败，请检查网络后重试' : 'Network error, please retry',
        _ => isZh ? '提交失败，请稍后重试' : 'Submit failed, please retry',
      };

  void _showError(String message, String detail) {
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _errorMessage = message;
      _errorDetail = detail;
    });
  }

  Future<void> _showSuccess(bool isZh) async {
    final goMine = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        icon: const Center(child: LetterStamp()),
        title: Text(isZh ? '收到啦，谢谢你！' : 'Thanks for your feedback!'),
        content: Text(
          isZh
              ? '处理进度可在「我的反馈」里查看，修好后会标注修复版本。'
              : 'Track progress in "My feedback". We will mark the fixed version once resolved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isZh ? '查看我的反馈' : 'My feedback'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(isZh ? '完成' : 'Done'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (goMine == true) {
      Navigator.pushReplacementNamed(context, AppRoutes.myFeedback);
    } else {
      Navigator.pop(context);
    }
  }

  Future<bool> _confirmDiscard(bool isZh) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isZh ? '放弃这条反馈？' : 'Discard this feedback?'),
        content: Text(
          isZh ? '已填写的内容不会保存。' : 'What you have written will be lost.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(isZh ? '继续填写' : 'Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isZh ? '放弃' : 'Discard'),
          ),
        ],
      ),
    );
    return r == true;
  }
}
