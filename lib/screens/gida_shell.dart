import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/gida_runtime.dart';
import '../app/gida_theme.dart';
import '../l10n/generated/gida_localizations.dart';
import '../widgets/gida_onboarding_background.dart';
import '../widgets/gida_widgets.dart';
import 'home_screen.dart';
import 'pairing_screen.dart';
import 'permissions_screen.dart';
import 'settings_screen.dart';
import 'usage_screen.dart';
import 'welcome_screen.dart';

class GidaShell extends StatefulWidget {
  const GidaShell({
    required this.runtime,
    required this.onBrightnessChanged,
    required this.onLocaleChanged,
    this.brightness,
    super.key,
  });

  final GidaRuntime runtime;
  final Brightness? brightness;
  final ValueChanged<Brightness> onBrightnessChanged;
  final ValueChanged<Locale> onLocaleChanged;

  @override
  State<GidaShell> createState() => _GidaShellState();
}

class _GidaShellState extends State<GidaShell> {
  static const _usagePageKey = ValueKey('gida-usage');
  final _dashboardNavigator = GlobalKey<NavigatorState>();
  bool _showWelcome = true;
  bool _showPermissions = false;
  bool _showUsage = false;
  bool _revokingAccess = false;
  int _selectedTab = 0;

  Future<void> _revokeAccess() async {
    if (_revokingAccess || !widget.runtime.isPaired) return;
    setState(() => _revokingAccess = true);
    var revoked = false;
    try {
      await widget.runtime.revokeAccess();
      revoked = true;
    } finally {
      if (mounted) {
        setState(() {
          _revokingAccess = false;
          if (revoked) {
            _showWelcome = true;
            _showPermissions = false;
            _showUsage = false;
            _selectedTab = 0;
          }
        });
      }
    }
  }

  void _openPermissions() => setState(() {
    _showUsage = false;
    _showPermissions = true;
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.runtime,
      builder: (context, _) {
        if (!widget.runtime.isInitialized) {
          return const _StartingScreen();
        }

        final brightness =
            widget.brightness ?? MediaQuery.platformBrightnessOf(context);
        if (!widget.runtime.isPaired) {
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
                  _showUsage = false;
                  _selectedTab = 0;
                });
              },
            );
          }
          return WelcomeScreen(
            brightness: brightness,
            onBrightnessChanged: widget.onBrightnessChanged,
            onGetStarted: () => setState(() => _showWelcome = false),
            onLocaleChanged: widget.onLocaleChanged,
          );
        }

        if (_showPermissions) {
          return PermissionsScreen(
            runtime: widget.runtime,
            brightness: brightness,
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

        return NavigatorPopHandler<void>(
          onPopWithResult: (_) => _dashboardNavigator.currentState?.pop(),
          child: Navigator(
            key: _dashboardNavigator,
            pages: [
              MaterialPage<void>(
                key: const ValueKey('gida-dashboard'),
                child: _buildDashboard(brightness),
              ),
              if (_showUsage)
                MaterialPage<void>(
                  key: _usagePageKey,
                  child: AnnotatedRegion<SystemUiOverlayStyle>(
                    value: const SystemUiOverlayStyle(
                      statusBarColor: Colors.transparent,
                      statusBarIconBrightness: Brightness.dark,
                      statusBarBrightness: Brightness.light,
                      systemNavigationBarColor: GidaColors.background,
                      systemNavigationBarIconBrightness: Brightness.dark,
                    ),
                    child: Scaffold(
                      backgroundColor: GidaColors.background,
                      body: SafeArea(
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 430),
                            child: UsageScreen(
                              runtime: widget.runtime,
                              onOpenPermissions: _openPermissions,
                              onRefresh: widget.runtime.refreshUsage,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
            onDidRemovePage: (page) {
              if (page.key == _usagePageKey && _showUsage) {
                setState(() => _showUsage = false);
              }
            },
          ),
        );
      },
    );
  }

  Widget _buildDashboard(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final iconBrightness = isDark ? Brightness.light : Brightness.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: iconBrightness,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: isDark ? gidaOnboardingNavy : Colors.white,
        systemNavigationBarIconBrightness: iconBrightness,
      ),
      child: Scaffold(
        backgroundColor: isDark ? gidaOnboardingNavy : const Color(0xFFF3F6FA),
        body: CustomPaint(
          painter: GidaOnboardingBackground(
            isDark: isDark,
            compactShield: _selectedTab == 0,
          ),
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                _DashboardHeader(
                  isDark: isDark,
                  onOpenNotifications: _selectedTab == 0
                      ? _openPermissions
                      : null,
                  notificationsNeedPermission:
                      !widget.runtime.notificationAllowed,
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 240),
                    reverseDuration: const Duration(milliseconds: 160),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    child: _selectedTab == 0
                        ? HomeScreen(
                            key: const ValueKey('home'),
                            runtime: widget.runtime,
                            isDark: isDark,
                            onOpenUsage: () =>
                                setState(() => _showUsage = true),
                            onOpenPermissions: _openPermissions,
                          )
                        : SettingsScreen(
                            key: const ValueKey('settings'),
                            deviceName: widget.runtime.deviceName,
                            brightness: brightness,
                            onBrightnessChanged: widget.onBrightnessChanged,
                            onLocaleChanged: widget.onLocaleChanged,
                            onRevoke: _revokingAccess ? null : _revokeAccess,
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: GidaBottomNavigationBar(
          isDark: isDark,
          selectedIndex: _selectedTab,
          onSelected: (index) => setState(() => _selectedTab = index),
        ),
      ),
    );
  }
}

class _DashboardHeader extends StatelessWidget {
  const _DashboardHeader({
    required this.isDark,
    required this.onOpenNotifications,
    required this.notificationsNeedPermission,
  });

  final bool isDark;
  final VoidCallback? onOpenNotifications;
  final bool notificationsNeedPermission;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: isDark && onOpenNotifications == null
        ? const BoxDecoration()
        : BoxDecoration(
            color: isDark
                ? null
                : onOpenNotifications == null
                ? const Color(0xD9FFFFFF)
                : const Color(0xECFFFFFF),
            border: Border(
              bottom: BorderSide(
                color: isDark
                    ? const Color(0x406687AC)
                    : const Color(0xFFD5DCE5),
              ),
            ),
          ),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 430),
        child: SizedBox(
          height: isDark ? 60 : 66,
          width: double.infinity,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                GidaLogo(
                  width: 100,
                  horizontal: true,
                  onDarkBackground: isDark,
                ),
                if (onOpenNotifications != null)
                  IconButton(
                    tooltip: GidaLocalizations.of(context).notificationSettings,
                    onPressed: onOpenNotifications,
                    color: isDark ? Colors.white : gidaOnboardingNavy,
                    icon: Badge(
                      isLabelVisible: isDark && notificationsNeedPermission,
                      backgroundColor: const Color(0xFF34B9EA),
                      child: const Icon(
                        Icons.notifications_none_rounded,
                        size: 25,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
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
