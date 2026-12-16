import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/gida_runtime.dart';
import '../app/gida_strings.dart';
import '../app/gida_theme.dart';
import '../l10n/generated/gida_localizations.dart';
import '../widgets/gida_widgets.dart';

class PairingScreen extends StatefulWidget {
  const PairingScreen({
    required this.runtime,
    required this.onPairingComplete,
    super.key,
  });

  final GidaRuntime runtime;
  final VoidCallback onPairingComplete;

  @override
  State<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends State<PairingScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _codeController;
  late final TextEditingController _nameController;
  PairingAttempt? _failedAttempt;
  bool _showNameError = false;

  @override
  void initState() {
    super.initState();
    _codeController = TextEditingController();
    _nameController = TextEditingController(
      text: widget.runtime.deviceName ?? '',
    );
  }

  @override
  void dispose() {
    _codeController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    final name = _nameController.text.trim();
    setState(() {
      _showNameError = false;
      _failedAttempt = null;
    });

    final attempt = await widget.runtime.pair(
      code: _codeController.text.trim(),
      deviceName: name,
    );
    if (!mounted) return;
    if (attempt.success) {
      widget.onPairingComplete();
      return;
    }
    setState(() => _failedAttempt = attempt);
  }

  @override
  Widget build(BuildContext context) {
    final strings = GidaLocalizations.of(context);
    return Scaffold(
      backgroundColor: GidaColors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 390),
            child: Column(
              children: [
                const SizedBox(height: 26),
                const GidaLogo(),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 94, 20, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          strings.connectPhone,
                          style: Theme.of(context).textTheme.headlineLarge
                              ?.copyWith(fontSize: 24, height: 1.2),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          strings.pairingIntro,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 18),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          transitionBuilder: (child, animation) =>
                              SizeTransition(
                                sizeFactor: animation,
                                alignment: Alignment.topCenter,
                                child: FadeTransition(
                                  opacity: animation,
                                  child: child,
                                ),
                              ),
                          child: _failedAttempt == null
                              ? const SizedBox.shrink(key: ValueKey('no-error'))
                              : Padding(
                                  key: ValueKey(
                                    'error-${_failedAttempt!.statusCode}-${_failedAttempt!.error}',
                                  ),
                                  padding: const EdgeInsets.only(bottom: 16),
                                  child: _PairingErrorNotice(
                                    attempt: _failedAttempt!,
                                  ),
                                ),
                        ),
                        GidaSurfaceCard(
                          padding: const EdgeInsets.all(20),
                          child: Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  strings.pairingCode,
                                  style: Theme.of(context).textTheme.labelLarge,
                                ),
                                const SizedBox(height: 4),
                                TextFormField(
                                  controller: _codeController,
                                  keyboardType: TextInputType.number,
                                  textInputAction: TextInputAction.next,
                                  autofillHints: const [
                                    AutofillHints.oneTimeCode,
                                  ],
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                    LengthLimitingTextInputFormatter(6),
                                  ],
                                  style: Theme.of(context).textTheme.titleLarge
                                      ?.copyWith(
                                        fontFamily: GidaTypography.mono,
                                        fontFamilyFallback: const [
                                          'monospace',
                                          'Roboto Mono',
                                        ],
                                        fontSize: 24,
                                        letterSpacing: 2,
                                      ),
                                  decoration: InputDecoration(
                                    hintText: strings.pairingCodeHint,
                                    prefixIcon: const Icon(
                                      Icons.pin_outlined,
                                      size: 20,
                                    ),
                                  ),
                                  onChanged: (_) {
                                    if (_failedAttempt != null) {
                                      setState(() => _failedAttempt = null);
                                    }
                                  },
                                  validator: (value) {
                                    final code = value?.trim() ?? '';
                                    if (!RegExp(r'^[0-9]{6}$').hasMatch(code)) {
                                      return strings.invalidPairingCode;
                                    }
                                    return null;
                                  },
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  strings.pairingHelp,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: GidaColors.onSurfaceVariant,
                                      ),
                                ),
                                const SizedBox(height: 18),
                                Text(
                                  strings.phoneName,
                                  style: Theme.of(context).textTheme.labelLarge,
                                ),
                                const SizedBox(height: 4),
                                TextFormField(
                                  controller: _nameController,
                                  textCapitalization: TextCapitalization.words,
                                  textInputAction: TextInputAction.done,
                                  onFieldSubmitted: (_) => _connect(),
                                  decoration: InputDecoration(
                                    hintText: strings.phoneNameHint,
                                  ),
                                  validator: (value) {
                                    if ((value ?? '').trim().isEmpty) {
                                      return strings.missingPhoneName;
                                    }
                                    return null;
                                  },
                                  onChanged: (value) {
                                    final clearsNameError =
                                        _showNameError &&
                                        value.trim().isNotEmpty;
                                    if (clearsNameError ||
                                        _failedAttempt != null) {
                                      setState(() {
                                        if (clearsNameError) {
                                          _showNameError = false;
                                        }
                                        _failedAttempt = null;
                                      });
                                    }
                                  },
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  strings.phoneNameHelp,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: GidaColors.onSurfaceVariant,
                                      ),
                                ),
                                const SizedBox(height: 18),
                                AnimatedBuilder(
                                  animation: widget.runtime,
                                  builder: (context, _) => GidaPrimaryButton(
                                    label: strings.connectDevice,
                                    onPressed: _connect,
                                    busy: widget.runtime.isPairing,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 0, 28, 16),
                  child: Text(
                    strings.noPairingCode,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelSmall,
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

class _PairingErrorNotice extends StatelessWidget {
  const _PairingErrorNotice({required this.attempt});

  final PairingAttempt attempt;

  @override
  Widget build(BuildContext context) {
    final strings = GidaLocalizations.of(context);
    final code = attempt.statusCode;
    final title = switch (code) {
      400 => strings.wrongPairingTitle,
      409 => strings.codeAlreadyUsedTitle,
      429 => strings.tooManyTriesTitle,
      _ => strings.cantConnectTitle,
    };
    final body = switch (code) {
      400 => strings.wrongPairingBody,
      409 => strings.pairingAlreadyUsed,
      429 => strings.tooManyTriesBody,
      null => switch (attempt.error) {
        GidaStrings.pairingResponseIncomplete =>
          strings.pairingResponseIncomplete,
        GidaStrings.pairingStorageError => strings.pairingStorageError,
        _ => strings.pairingNetworkError,
      },
      _ => strings.pairingServerError,
    };

    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: GidaColors.errorContainer,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.error_outline,
              color: GidaColors.onErrorContainer,
              size: 20,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: GidaColors.onErrorContainer,
                                fontSize: 14,
                              ),
                        ),
                      ),
                      if (code != null) ...[
                        const SizedBox(width: 8),
                        GidaStatusPill(
                          label: strings.codeLabel(code),
                          background: GidaColors.white,
                          foreground: GidaColors.onErrorContainer,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    body,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: GidaColors.onErrorContainer,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
