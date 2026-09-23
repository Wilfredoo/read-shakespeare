import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/ai_config.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _apiKeyController = TextEditingController();
  final _baseUrlController = TextEditingController();
  final _modelController = TextEditingController();
  final _systemPromptController = TextEditingController();
  final _temperatureController = TextEditingController();
  final _maxTokensController = TextEditingController();
  final _topPController = TextEditingController();
  bool _initialized = false;

  @override
  void dispose() {
    _apiKeyController.dispose();
    _baseUrlController.dispose();
    _modelController.dispose();
    _systemPromptController.dispose();
    _temperatureController.dispose();
    _maxTokensController.dispose();
    _topPController.dispose();
    super.dispose();
  }

  void _fillFromConfig(AiConfig aiConfig) {
    _apiKeyController.text = aiConfig.apiKey;
    _baseUrlController.text = aiConfig.baseUrl;
    _modelController.text = aiConfig.model;
    _systemPromptController.text = aiConfig.systemPrompt;
    _temperatureController.text = aiConfig.temperature.toString();
    _maxTokensController.text = aiConfig.maxTokens.toString();
    _topPController.text = aiConfig.topP.toString();
  }

  Future<void> _save(AiConfig aiConfig) async {
    await aiConfig.setApiKey(_apiKeyController.text);
    await aiConfig.setBaseUrl(_baseUrlController.text);
    await aiConfig.setModel(_modelController.text);
    await aiConfig.setSystemPrompt(_systemPromptController.text);

    final temperature = double.tryParse(_temperatureController.text.trim());
    if (temperature != null) {
      await aiConfig.setTemperature(temperature);
    }
    final maxTokens = int.tryParse(_maxTokensController.text.trim());
    if (maxTokens != null) {
      await aiConfig.setMaxTokens(maxTokens);
    }
    final topP = double.tryParse(_topPController.text.trim());
    if (topP != null) {
      await aiConfig.setTopP(topP);
    }

    // Reflect any clamping/normalisation back into the fields.
    _fillFromConfig(aiConfig);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Saved settings.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AiConfig>(
      builder: (context, aiConfig, _) {
        if (!aiConfig.isLoaded) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (!_initialized) {
          _fillFromConfig(aiConfig);
          _initialized = true;
        }

        final labelStyle = TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        );

        return Scaffold(
          appBar: AppBar(
            title: const Text('Settings'),
            backgroundColor: Theme.of(context).colorScheme.inversePrimary,
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // ---- Provider ------------------------------------------------
              const Text(
                'AI Provider (online)',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                'The Explain feature calls an online provider. For internal '
                'testing, paste your OpenRouter key here. It is stored on this '
                'device only.',
                style: labelStyle,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _apiKeyController,
                obscureText: true,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  labelText: 'API Key',
                  hintText: 'sk-or-...',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _baseUrlController,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  labelText: 'Base URL',
                  helperText: 'e.g. https://openrouter.ai/api/v1',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _modelController,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  labelText: 'Model',
                  helperText: 'e.g. meta-llama/llama-3.3-70b-instruct',
                ),
              ),

              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 8),

              // ---- Explain query tuning -----------------------------------
              const Text(
                'Explain query (tweak me)',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                'These control how passages are explained. Adjust them freely, '
                'save, and try Explain again. Use "Reset to defaults" to go '
                'back to the recommended starting point.',
                style: labelStyle,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _systemPromptController,
                minLines: 4,
                maxLines: 12,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  labelText: 'Instruction (system prompt)',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _temperatureController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  labelText: 'Temperature (0.0 - 2.0)',
                  helperText: 'Lower = focused & consistent, higher = creative',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _maxTokensController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  labelText: 'Max length (tokens)',
                  helperText: 'Upper bound on the explanation length',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _topPController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  labelText: 'Top-p (0.0 - 1.0)',
                  helperText: 'Nucleus sampling; 1.0 keeps all options',
                ),
              ),

              const SizedBox(height: 20),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton(
                    onPressed: () => _save(aiConfig),
                    child: const Text('Save'),
                  ),
                  OutlinedButton(
                    onPressed: () async {
                      await aiConfig.resetTuningToDefaults();
                      _fillFromConfig(aiConfig);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Reset query settings to defaults.'),
                        ),
                      );
                    },
                    child: const Text('Reset to defaults'),
                  ),
                  TextButton(
                    onPressed: () async {
                      await aiConfig.clear();
                      _apiKeyController.text = '';
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('API key cleared.')),
                      );
                    },
                    child: const Text('Clear key'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
