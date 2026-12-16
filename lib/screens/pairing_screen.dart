import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/gida_runtime.dart';
import '../app/gida_strings.dart';
import '../app/gida_theme.dart';
import '../l10n/generated/gida_localizations.dart';
import '../widgets/gida_onboarding_background.dart';
import '../widgets/gida_widgets.dart';

class PairingScreen extends StatefulWidget {
  const PairingScreen({
    required this.runtime,
    required this.onPairingComplete,
    this.brightness,
    this.onBack,
    super.key,
  });

  final GidaRuntime runtime;
  final VoidCallback onPairingComplete;
  final Brightness? brightness;
  final VoidCallback? onBack;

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
    final brightness =
        widget.brightness ?? MediaQuery.platformBrightnessOf(context);
    final colors = _PairingColors(brightness == Brightness.dark);
    final iconBrightness = colors.isDark ? Brightness.light : Brightness.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: iconBrightness,
        statusBarBrightness: brightness,
        systemNavigationBarColor: colors.background,
        systemNavigationBarIconBrightness: iconBrightness,
      ),
      child: Scaffold(
        backgroundColor: colors.background,
        body: CustomPaint(
          painter: GidaOnboardingBackground(isDark: colors.isDark),
          child: SafeArea(
            child: Column(
              children: [
                _PairingHeader(
                  colors: colors,
                  onBack: widget.onBack,
                  isPairing: widget.runtime.isPairing,
                ),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 430),
                      child: _buildBody(context, colors),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, _PairingColors colors) {
    final strings = GidaLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    strings.connectPhone,
                    style: textTheme.headlineLarge?.copyWith(
                      color: colors.foreground,
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  strings.pairingIntro,
                  style: textTheme.bodyLarge?.copyWith(
                    color: colors.secondary,
                    height: 1.42,
                  ),
                ),
                const SizedBox(height: 21),
                _buildErrorNotice(),
                _buildForm(strings, textTheme, colors),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildErrorNotice() => AnimatedSwitcher(
    duration: const Duration(milliseconds: 220),
    switchInCurve: Curves.easeOutCubic,
    switchOutCurve: Curves.easeInCubic,
    transitionBuilder: (child, animation) => SizeTransition(
      sizeFactor: animation,
      alignment: Alignment.topCenter,
      child: FadeTransition(opacity: animation, child: child),
    ),
    child: _failedAttempt == null
        ? const SizedBox.shrink(key: ValueKey('no-error'))
        : Padding(
            key: ValueKey(
              'error-${_failedAttempt!.statusCode}-${_failedAttempt!.error}',
            ),
            padding: const EdgeInsets.only(bottom: 16),
            child: _PairingErrorNotice(attempt: _failedAttempt!),
          ),
  );

  Widget _buildForm(
    GidaLocalizations strings,
    TextTheme textTheme,
    _PairingColors colors,
  ) {
    final labelStyle = textTheme.titleMedium?.copyWith(
      color: colors.foreground,
    );
    final helpStyle = textTheme.bodySmall?.copyWith(
      color: colors.secondary,
      fontSize: colors.isDark ? 12 : 13,
    );
    final connectButton = _buildConnectButton(strings, textTheme, colors);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GidaSurfaceCard(
          color: colors.card,
          border: colors.isDark
              ? Border.all(color: const Color(0x665A7895))
              : null,
          padding: EdgeInsets.symmetric(
            horizontal: 18,
            vertical: colors.isDark ? 18 : 16,
          ),
          shadow: !colors.isDark,
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(strings.pairingCode, style: labelStyle),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _codeController,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  cursorColor: colors.accentText,
                  style: textTheme.titleLarge?.copyWith(
                    color: colors.foreground,
                    fontSize: 26,
                    fontWeight: FontWeight.w400,
                    height: 1.12,
                    letterSpacing: colors.isDark ? 3.5 : 7,
                  ),
                  decoration: _fieldDecoration(colors, isCode: true),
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
                const SizedBox(height: 7),
                Text(strings.pairingHelp, style: helpStyle),
                SizedBox(height: colors.isDark ? 18 : 16),
                Text(strings.phoneName, style: labelStyle),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _connect(),
                  cursorColor: colors.accentText,
                  style: textTheme.bodyLarge?.copyWith(
                    color: colors.foreground,
                    height: 1.25,
                  ),
                  decoration: _fieldDecoration(colors),
                  validator: (value) {
                    if ((value ?? '').trim().isEmpty) {
                      return strings.missingPhoneName;
                    }
                    return null;
                  },
                  onChanged: (value) {
                    final clearsNameError =
                        _showNameError && value.trim().isNotEmpty;
                    if (clearsNameError || _failedAttempt != null) {
                      setState(() {
                        if (clearsNameError) {
                          _showNameError = false;
                        }
                        _failedAttempt = null;
                      });
                    }
                  },
                ),
                const SizedBox(height: 7),
                Text(strings.phoneNameHelp, style: helpStyle),
                if (colors.isDark) ...[
                  const SizedBox(height: 20),
                  connectButton,
                ],
              ],
            ),
          ),
        ),
        if (!colors.isDark) ...[const SizedBox(height: 22), connectButton],
      ],
    );
  }

  InputDecoration _fieldDecoration(
    _PairingColors colors, {
    bool isCode = false,
  }) {
    OutlineInputBorder outline(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(colors.isDark ? 16 : 12),
      borderSide: BorderSide(color: color, width: width),
    );

    return InputDecoration(
      filled: true,
      fillColor: colors.field,
      contentPadding: const EdgeInsets.symmetric(horizontal: 17, vertical: 15),
      enabledBorder: outline(
        isCode ? gidaOnboardingTeal : colors.outline,
        isCode ? 1.5 : 1.2,
      ),
      focusedBorder: outline(gidaOnboardingTeal, 2),
      errorBorder: outline(colors.error, 1.5),
      focusedErrorBorder: outline(colors.error, 2),
      errorStyle: TextStyle(color: colors.error),
      errorMaxLines: 6,
      prefixIcon: isCode
          ? Icon(
              Icons.pin_outlined,
              size: 21,
              color: colors.isDark ? gidaOnboardingTeal : colors.secondary,
            )
          : null,
      prefixIconConstraints: const BoxConstraints(minWidth: 52, minHeight: 48),
    );
  }

  Widget _buildConnectButton(
    GidaLocalizations strings,
    TextTheme textTheme,
    _PairingColors colors,
  ) => AnimatedBuilder(
    animation: widget.runtime,
    builder: (context, _) {
      final busy = widget.runtime.isPairing;
      final background = colors.isDark
          ? gidaOnboardingTeal
          : gidaOnboardingNavy;
      final foreground = colors.isDark ? gidaOnboardingNavy : Colors.white;

      return FilledButton(
        onPressed: busy ? null : _connect,
        style: FilledButton.styleFrom(
          backgroundColor: background,
          foregroundColor: foreground,
          disabledBackgroundColor: background.withValues(alpha: 0.65),
          textStyle: textTheme.titleMedium,
          minimumSize: const Size(0, 50),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: const StadiumBorder(),
        ),
        child: busy
            ? SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: foreground,
                  semanticsLabel: strings.connectDevice,
                ),
              )
            : Text(strings.connectDevice, textAlign: TextAlign.center),
      );
    },
  );
}

class _PairingHeader extends StatelessWidget {
  const _PairingHeader({
    required this.colors,
    required this.onBack,
    required this.isPairing,
  });

  final _PairingColors colors;
  final VoidCallback? onBack;
  final bool isPairing;

  @override
  Widget build(BuildContext context) => Material(
    color: colors.isDark ? Colors.transparent : const Color(0xD9FFFFFF),
    shape: colors.isDark
        ? null
        : const Border(bottom: BorderSide(color: Color(0xFFD5DCE5))),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 430),
        child: SizedBox(
          height: colors.isDark ? 60 : 66,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: onBack == null ? 24 : 12),
            child: Row(
              children: [
                if (onBack != null)
                  IconButton(
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).backButtonTooltip,
                    onPressed: isPairing ? null : onBack,
                    color: colors.secondary,
                    icon: Icon(
                      colors.isDark
                          ? Icons.arrow_back_ios_new_rounded
                          : Icons.arrow_back_rounded,
                      size: 22,
                    ),
                  ),
                GidaLogo(
                  width: 100,
                  horizontal: true,
                  onDarkBackground: colors.isDark,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _PairingColors {
  const _PairingColors(this.isDark);

  final bool isDark;

  Color get background => isDark ? gidaOnboardingNavy : const Color(0xFFF3F6FA);
  Color get foreground => isDark ? Colors.white : gidaOnboardingNavy;
  Color get secondary =>
      isDark ? const Color(0xFFB7C5D9) : const Color(0xFF52637D);
  Color get accentText =>
      isDark ? const Color(0xFF35D6CB) : const Color(0xFF007B74);
  Color get card => isDark ? const Color(0xDA192F4D) : Colors.white;
  Color get field => isDark ? const Color(0xFF0E203A) : Colors.white;
  Color get outline =>
      isDark ? const Color(0xFF465C79) : const Color(0xFFCCD5E3);
  Color get error => isDark ? const Color(0xFFFFB4AB) : GidaColors.error;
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
