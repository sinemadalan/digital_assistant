import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/gida_runtime.dart';
import '../app/gida_theme.dart';
import '../widgets/gida_widgets.dart';
import 'home_screen.dart';
import 'pairing_screen.dart';
import 'permissions_screen.dart';
import 'profile_sheet.dart';
import 'usage_screen.dart';
import 'welcome_screen.dart';

class GidaShell extends StatefulWidget {
  const GidaShell({
    required this.runtime,
    required this.onLocaleChanged,
    super.key,
  });

  final GidaRuntime runtime;
  final ValueChanged<Locale> onLocaleChanged;

  @override
  State<GidaShell> createState() => _GidaShellState();
}

class _GidaShellState extends State<GidaShell> {
  Brightness? _selectedOnboardingBrightness;
  bool _showWelcome = true;
  bool _showPermissions = false;
  int _selectedTab = 0;

  Future<void> _openProfile() async {
    if (!widget.runtime.isPaired) return;
    final revoked = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x66000000),
      builder: (sheetContext) => ProfileSheet(
        runtime: widget.runtime,
        onRevoke: () async {
          await widget.runtime.revokeAccess();
          if (sheetContext.mounted) {
            Navigator.of(sheetContext).pop(true);
          }
        },
      ),
    );
    if (revoked == true && mounted) {
      setState(() {
        _showWelcome = true;
        _showPermissions = false;
        _selectedTab = 0;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.runtime,
      builder: (context, _) {
        if (!widget.runtime.isInitialized) {
          return const _StartingScreen();
        }

        if (!widget.runtime.isPaired) {
          final brightness =
              _selectedOnboardingBrightness ??
              MediaQuery.platformBrightnessOf(context);
          if (widget.runtime.requiresPairing || !_showWelcome) {
            return PairingScreen(
              runtime: widget.runtime,
              brightness: brightness,
              onBack: widget.runtime.requiresPairing
                  ? null
                  : () => setState(() => _showWelcome = true),
              onPairingComplete: () {
                setState(() {
                  _showPermissions = true;
                  _selectedTab = 0;
                });
              },
            );
          }
          return WelcomeScreen(
            brightness: brightness,
            onBrightnessChanged: (value) =>
                setState(() => _selectedOnboardingBrightness = value),
            onGetStarted: () => setState(() => _showWelcome = false),
            onLocaleChanged: widget.onLocaleChanged,
          );
        }

        if (_showPermissions) {
          return PermissionsScreen(
            runtime: widget.runtime,
            brightness: _selectedOnboardingBrightness,
            onContinue: () => setState(() {
              _showPermissions = false;
              _selectedTab = 0;
            }),
            onSkip: () => setState(() {
              _showPermissions = false;
              _selectedTab = 0;
            }),
          );
        }

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: const SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: Brightness.dark,
            statusBarBrightness: Brightness.light,
            systemNavigationBarColor: GidaColors.white,
            systemNavigationBarIconBrightness: Brightness.dark,
          ),
          child: Scaffold(
            backgroundColor: GidaColors.background,
            body: SafeArea(
              bottom: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 430),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 240),
                    reverseDuration: const Duration(milliseconds: 160),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, 0.025),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                    child: _selectedTab == 0
                        ? HomeScreen(
                            key: const ValueKey('home'),
                            runtime: widget.runtime,
                            onOpenProfile: _openProfile,
                            onOpenUsage: () => setState(() => _selectedTab = 1),
                            onOpenPermissions: () =>
                                setState(() => _showPermissions = true),
                          )
                        : UsageScreen(
                            key: const ValueKey('usage'),
                            runtime: widget.runtime,
                            onOpenProfile: _openProfile,
                            onOpenPermissions: () =>
                                setState(() => _showPermissions = true),
                            onRefresh: widget.runtime.refreshUsage,
                          ),
                  ),
                ),
              ),
            ),
            bottomNavigationBar: GidaBottomNavigationBar(
              selectedIndex: _selectedTab,
              onSelected: (index) => setState(() => _selectedTab = index),
            ),
          ),
        );
      },
    );
  }
}

class _StartingScreen extends StatelessWidget {
  const _StartingScreen();

  @override
  Widget build(BuildContext context) {
    final isDark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final background = isDark ? const Color(0xFF0E203E) : Colors.white;
    final iconBrightness = isDark ? Brightness.light : Brightness.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: iconBrightness,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: background,
        systemNavigationBarIconBrightness: iconBrightness,
      ),
      child: Scaffold(
        backgroundColor: background,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GidaLogo(width: 112, onDarkBackground: isDark),
              const SizedBox(height: 24),
              SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: isDark ? const Color(0xFF06BFB3) : GidaColors.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
