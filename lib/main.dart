import 'package:flutter/material.dart';

import 'app/chat_home_page.dart';

void main() {
  runApp(const CampionChatApp());
}

class CampionChatApp extends StatelessWidget {
  const CampionChatApp({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = ColorScheme.fromSeed(
      seedColor: const Color(0xFF6B5B95),
      brightness: Brightness.dark,
    );
    return MaterialApp(
      title: 'Pyro-Morph',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: dark,
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: dark.surface,
        appBarTheme: AppBarTheme(
          backgroundColor: dark.surface.withValues(alpha: 0.92),
          foregroundColor: dark.onSurface,
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
        segmentedButtonTheme: SegmentedButtonThemeData(
          style: ButtonStyle(
            visualDensity: VisualDensity.compact,
            backgroundColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.selected)) {
                return dark.primaryContainer.withValues(alpha: 0.55);
              }
              return dark.surfaceContainerHighest.withValues(alpha: 0.5);
            }),
          ),
        ),
      ),
      home: const ChatHomePage(),
    );
  }
}
