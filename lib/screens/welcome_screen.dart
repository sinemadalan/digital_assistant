import 'package:flutter/material.dart';

import '../app/gida_strings.dart';
import '../app/gida_theme.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({required this.onGetStarted, super.key});

  final VoidCallback onGetStarted;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 430),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  'assets/images/welcome_screen.png',
                  fit: BoxFit.cover,
                  alignment: Alignment.center,
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x00000000),
                        Color(0x00000000),
                        Color(0x1A000000),
                        Color(0x77000000),
                      ],
                      stops: [0, 0.38, 0.68, 1],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 20, 18, 24),
                  child: Column(
                    children: [
                      const Spacer(flex: 5),
                      Text(
                        GidaStrings.brand,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              color: GidaColors.secondaryContainer,
                              shadows: const [
                                Shadow(
                                  color: Color(0x99000000),
                                  blurRadius: 10,
                                ),
                              ],
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        GidaStrings.welcomeTitle,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(
                              color: GidaColors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              shadows: const [
                                Shadow(
                                  color: Color(0xAA000000),
                                  blurRadius: 12,
                                  offset: Offset(0, 2),
                                ),
                              ],
                            ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        GidaStrings.welcomeSubtitle,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: GidaColors.white,
                          shadows: const [
                            Shadow(color: Color(0xAA000000), blurRadius: 8),
                          ],
                        ),
                      ),
                      const Spacer(flex: 7),
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: OutlinedButton(
                          onPressed: onGetStarted,
                          style: OutlinedButton.styleFrom(
                            backgroundColor: GidaColors.primary,
                            foregroundColor: GidaColors.white,
                            side: const BorderSide(
                              color: Color(0xE6FFFFFF),
                              width: 1.5,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            textStyle: Theme.of(context).textTheme.labelLarge,
                          ),
                          child: const Text(GidaStrings.getStarted),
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
    ),
  );
}
