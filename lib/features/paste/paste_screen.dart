import 'package:flutter/material.dart';

import '../../app/app.dart';
import '../../app/theme/app_spacing.dart';

/// The first screen. D0: only the look; reading the link and downloading come in stage D1.
class PasteScreen extends StatelessWidget {
  const PasteScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text(appName)),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(Icons.download_rounded, size: 64, color: theme.colorScheme.primary),
                const SizedBox(height: AppSpacing.md),
                Text('Paste a link', textAlign: TextAlign.center, style: theme.textTheme.headlineMedium),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Save a video or its sound to this computer.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: AppSpacing.lg),
                const TextField(
                  decoration: InputDecoration(
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.link_rounded),
                    hintText: 'https://…',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                const FilledButton(
                  onPressed: null,
                  child: Padding(padding: EdgeInsets.all(AppSpacing.sm), child: Text('Downloading is coming soon')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
