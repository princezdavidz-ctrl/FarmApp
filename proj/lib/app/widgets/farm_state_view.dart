import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Consistent loading, empty and recoverable error presentation for Agricore.
class FarmStateView extends StatelessWidget {
  const FarmStateView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;
  final bool compact;

  const FarmStateView.loading({super.key, this.message = 'Please wait…'})
      : icon = Icons.hourglass_top_rounded,
        title = 'Loading',
        action = null,
        compact = true;

  const FarmStateView.empty({
    super.key,
    required String title,
    required String message,
    IconData icon = Icons.inbox_outlined,
    Widget? action,
  })  : icon = icon,
        title = title,
        message = message,
        action = action,
        compact = false;

  const FarmStateView.error({
    super.key,
    String title = 'Something went wrong',
    String message = 'We could not load this information. Check your connection and try again.',
    VoidCallback? onRetry,
  })  : icon = Icons.cloud_off_outlined,
        title = title,
        message = message,
        action = onRetry == null
            ? null
            : _RetryAction(onPressed: onRetry),
        compact = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (compact) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Semantics(
              label: 'Loading',
              liveRegion: true,
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
            ),
            const SizedBox(height: 12),
            Text(message, style: theme.textTheme.bodyMedium),
          ],
        ),
      );
    }

    return Semantics(
      liveRegion: true,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.primaryGreen.withValues(alpha: 0.09),
                  shape: BoxShape.circle,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Icon(icon, size: 34, color: AppColors.primaryGreen),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (action != null) ...[
                const SizedBox(height: 16),
                action!,
              ],
            ],
          ),
          ),
        ),
      ),
    );
  }
}

class _RetryAction extends StatelessWidget {
  const _RetryAction({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.tonalIcon(
        onPressed: onPressed,
        icon: const Icon(Icons.refresh_rounded),
        label: const Text('Try again'),
      );
}
