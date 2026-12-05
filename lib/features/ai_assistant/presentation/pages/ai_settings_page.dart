import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/validator_utils.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../data/models/ai_config.dart';

/// AI 服务配置页。
///
/// 支持 OpenAI 兼容接口：Base URL、API Key（安全存储）、模型、温度、Token、
/// 超时、流式输出与 Tool Calling 开关，并提供连接测试与模型列表拉取。
class AiSettingsPage extends ConsumerStatefulWidget {
  const AiSettingsPage({super.key});

  @override
  ConsumerState<AiSettingsPage> createState() => _AiSettingsPageState();
}

class _AiSettingsPageState extends ConsumerState<AiSettingsPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _baseUrlController = TextEditingController();
  final TextEditingController _apiKeyController = TextEditingController();
  final TextEditingController _modelController = TextEditingController();
  final TextEditingController _maxTokensController = TextEditingController();
  final TextEditingController _timeoutController = TextEditingController();

  double _temperature = 0.7;
  bool _streamEnabled = true;
  bool _toolsEnabled = true;
  bool _obscureKey = true;
  bool _loading = true;
  bool _saving = false;
  bool _testing = false;
  bool _fetchingModels = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _baseUrlController.dispose();
    _apiKeyController.dispose();
    _modelController.dispose();
    _maxTokensController.dispose();
    _timeoutController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final repository = ref.read(aiConfigRepositoryProvider);
    final config = repository.load();
    final apiKey = await repository.readApiKey() ?? '';
    if (!mounted) return;
    setState(() {
      _nameController.text = config.name;
      _baseUrlController.text = config.baseUrl;
      _modelController.text = config.model;
      _apiKeyController.text = apiKey;
      _maxTokensController.text = '${config.maxTokens}';
      _timeoutController.text = '${config.timeoutSeconds}';
      _temperature = config.temperature;
      _streamEnabled = config.streamEnabled;
      _toolsEnabled = config.toolsEnabled;
      _loading = false;
    });
  }

  AiConfig _buildConfig() {
    return AiConfig(
      name: _nameController.text.trim().isEmpty
          ? 'OpenAI'
          : _nameController.text.trim(),
      baseUrl: _baseUrlController.text.trim(),
      model: _modelController.text.trim(),
      temperature: _temperature,
      maxTokens: int.tryParse(_maxTokensController.text.trim()) ?? 1024,
      timeoutSeconds: int.tryParse(_timeoutController.text.trim()) ?? 60,
      streamEnabled: _streamEnabled,
      toolsEnabled: _toolsEnabled,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.aiSettingsTitle)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  AppSpacing.xl,
                ),
                children: <Widget>[
                  TextFormField(
                    controller: _nameController,
                    decoration: const InputDecoration(
                      labelText: AppStrings.serviceName,
                      hintText: '例如：OpenAI / DeepSeek / 自建服务',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  TextFormField(
                    controller: _baseUrlController,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: AppStrings.baseUrl,
                      hintText: 'https://api.openai.com/v1',
                      helperText: '支持带或不带 /v1，路径会自动补全',
                    ),
                    validator: (value) =>
                        ValidatorUtils.url(value, label: AppStrings.baseUrl),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  TextFormField(
                    controller: _apiKeyController,
                    obscureText: _obscureKey,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                      labelText: AppStrings.apiKey,
                      hintText: 'sk-...',
                      helperText: AppStrings.apiKeyHint,
                      suffixIcon: IconButton(
                        tooltip: _obscureKey ? '显示' : '隐藏',
                        onPressed: () =>
                            setState(() => _obscureKey = !_obscureKey),
                        icon: Icon(
                          _obscureKey
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                      ),
                    ),
                    validator: (value) => ValidatorUtils.required(
                      value,
                      label: AppStrings.apiKey,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: TextFormField(
                          controller: _modelController,
                          decoration: const InputDecoration(
                            labelText: AppStrings.model,
                            hintText: 'gpt-4o-mini',
                          ),
                          validator: (value) => ValidatorUtils.required(
                            value,
                            label: AppStrings.model,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: IconButton.filledTonal(
                          tooltip: AppStrings.fetchModels,
                          onPressed: _fetchingModels ? null : _fetchModels,
                          icon: _fetchingModels
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.download_rounded),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  _SliderTile(
                    label: AppStrings.temperature,
                    value: _temperature,
                    min: 0,
                    max: 1.5,
                    divisions: 15,
                    display: _temperature.toStringAsFixed(1),
                    onChanged: (value) => setState(() => _temperature = value),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextFormField(
                          controller: _maxTokensController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: AppStrings.maxTokens,
                          ),
                          validator: (value) => ValidatorUtils.positiveInt(
                            value,
                            label: AppStrings.maxTokens,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: TextFormField(
                          controller: _timeoutController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: AppStrings.timeout,
                          ),
                          validator: (value) => ValidatorUtils.positiveInt(
                            value,
                            label: AppStrings.timeout,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  SwitchListTile(
                    value: _streamEnabled,
                    onChanged: (value) =>
                        setState(() => _streamEnabled = value),
                    title: const Text(AppStrings.enableStream),
                    contentPadding: EdgeInsets.zero,
                  ),
                  SwitchListTile(
                    value: _toolsEnabled,
                    onChanged: (value) => setState(() => _toolsEnabled = value),
                    title: const Text(AppStrings.enableTools),
                    subtitle: const Text(AppStrings.enableToolsHint),
                    contentPadding: EdgeInsets.zero,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  OutlinedButton.icon(
                    onPressed: _testing ? null : _testConnection,
                    icon: _testing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.wifi_tethering_rounded, size: 18),
                    label: const Text(AppStrings.testConnection),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text(AppStrings.saveConfig),
                  ),
                ],
              ),
            ),
    );
  }

  Future<void> _testConnection() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _testing = true);
    try {
      final reply = await ref
          .read(openAiClientProvider)
          .testConnection(
            config: _buildConfig(),
            apiKey: _apiKeyController.text.trim(),
          );
      if (!mounted) return;
      // 部分结果自带完整说明（如推理模型正文为空），避免出现「连接成功：连接成功」。
      final message = reply.startsWith('连接成功')
          ? reply
          : '${AppStrings.testSuccess}：$reply';
      showAppSnack(context, message);
    } on AppException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, isError: true);
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _fetchModels() async {
    final baseUrlError = ValidatorUtils.url(
      _baseUrlController.text,
      label: AppStrings.baseUrl,
    );
    if (baseUrlError != null) {
      showAppSnack(context, baseUrlError, isError: true);
      return;
    }
    if (_apiKeyController.text.trim().isEmpty) {
      showAppSnack(context, AppStrings.apiKeyMissing, isError: true);
      return;
    }

    setState(() => _fetchingModels = true);
    try {
      final models = await ref
          .read(openAiClientProvider)
          .listModels(
            config: _buildConfig(),
            apiKey: _apiKeyController.text.trim(),
          );
      if (!mounted) return;
      if (models.isEmpty) {
        showAppSnack(context, '服务未返回模型列表，请手动填写模型名称');
        return;
      }
      final selected = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        builder: (sheetContext) {
          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(sheetContext).size.height * 0.6,
              ),
              child: ListView(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Text(
                      AppStrings.selectModel,
                      style: Theme.of(sheetContext).textTheme.titleMedium,
                    ),
                  ),
                  for (final model in models)
                    ListTile(
                      title: Text(model),
                      onTap: () => Navigator.of(sheetContext).pop(model),
                    ),
                ],
              ),
            ),
          );
        },
      );
      // 弹层打开期间页面可能已被销毁，此时 _modelController 已 dispose，
      // 直接写回会触发 "used after being disposed"。
      if (!mounted) return;
      if (selected != null) {
        setState(() => _modelController.text = selected);
      }
    } on AppException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, isError: true);
    } finally {
      if (mounted) setState(() => _fetchingModels = false);
    }
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      final repository = ref.read(aiConfigRepositoryProvider);
      await repository.save(_buildConfig());
      await repository.saveApiKey(_apiKeyController.text.trim());
      if (!mounted) return;
      showAppSnack(context, AppStrings.configSaved);
      context.pop();
    } on AppException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class _SliderTile extends StatelessWidget {
  const _SliderTile({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.display,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String display;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(label, style: theme.textTheme.bodyMedium),
            const Spacer(),
            Text(
              display,
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ],
        ),
        Slider(
          value: value,
          min: min,
          max: max,
          divisions: divisions,
          label: display,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
