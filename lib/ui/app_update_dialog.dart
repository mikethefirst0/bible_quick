import 'package:material_ui/material_ui.dart';

import '../data/app_updater.dart';
import '../domain/app_update.dart';
import 'widgets/expressive_press.dart';
import 'widgets/app_surface_motion.dart';

/// Checks for an update. With [silent] nothing is shown when the app is up
/// to date or offline; otherwise the result is reported in a snack bar.
Future<void> checkForAppUpdate(
  BuildContext context,
  AppUpdater updater, {
  bool silent = false,
}) async {
  AppRelease? release;
  try {
    release = await updater.check();
  } catch (_) {
    if (!silent && context.mounted) {
      _snack(context, 'Не удалось проверить обновления. Нет связи с GitHub.');
    }
    return;
  }
  if (!context.mounted) return;
  if (release == null) {
    if (!silent) _snack(context, 'У вас последняя версия');
    return;
  }
  final found = release;
  if (silent) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          key: const Key('app_update_available_snack'),
          duration: const Duration(seconds: 10),
          content: Text('Доступна версия ${found.version}'),
          action: SnackBarAction(
            label: 'Обновить',
            onPressed: () => showAppUpdateDialog(context, updater, found),
          ),
        ),
      );
  } else {
    await showAppUpdateDialog(context, updater, found);
  }
}

void _snack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Shows release notes and downloads + installs [release] on confirmation.
Future<void> showAppUpdateDialog(
  BuildContext context,
  AppUpdater updater,
  AppRelease release,
) {
  return showAppDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _AppUpdateDialog(updater: updater, release: release),
  );
}

class _AppUpdateDialog extends StatefulWidget {
  const _AppUpdateDialog({required this.updater, required this.release});

  final AppUpdater updater;
  final AppRelease release;

  @override
  State<_AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<_AppUpdateDialog> {
  bool _busy = false;
  double? _progress;
  String? _error;
  bool _needsPermission = false;

  Future<void> _update() async {
    setState(() {
      _busy = true;
      _error = null;
      _needsPermission = false;
      _progress = null;
    });
    try {
      if (!await widget.updater.canInstall()) {
        setState(() {
          _busy = false;
          _needsPermission = true;
        });
        return;
      }
      final apk = await widget.updater.download(
        widget.release,
        onProgress: (f) {
          if (mounted) setState(() => _progress = f);
        },
      );
      await widget.updater.install(apk);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Не удалось обновить: $error';
      });
    }
  }

  String get _sizeLabel {
    final size = widget.release.apkSize;
    if (size <= 0) return '';
    return ' • ${(size / (1024 * 1024)).toStringAsFixed(1)} МБ';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final release = widget.release;
    return AlertDialog(
      key: const Key('app_update_dialog'),
      title: Text('Обновление ${release.version}'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '${release.apkName}$_sizeLabel',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (release.notes.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                Text(release.notes, style: theme.textTheme.bodyMedium),
              ],
              if (_busy) ...<Widget>[
                const SizedBox(height: 16),
                LinearProgressIndicator(
                  key: const Key('app_update_progress'),
                  value: _progress,
                  minHeight: 6,
                ),
                const SizedBox(height: 8),
                Text(
                  _progress == null
                      ? 'Подготовка…'
                      : 'Загрузка ${(_progress! * 100).floor()}%',
                  style: theme.textTheme.bodySmall,
                ),
              ],
              if (_needsPermission) ...<Widget>[
                const SizedBox(height: 16),
                Text(
                  'Разрешите приложению устанавливать обновления: '
                  'откройте настройки, включите переключатель, вернитесь '
                  'и нажмите «Обновить» ещё раз.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 8),
                ExpressivePress(
                  pressedScale: ExpressivePress.cardScale,
                  child: OutlinedButton.icon(
                    key: const Key('app_update_permission_button'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: widget.updater.openInstallPermissionSettings,
                    icon: const Icon(Icons.settings_rounded),
                    label: const Text('Открыть настройки'),
                  ),
                ),
              ],
              if (_error != null) ...<Widget>[
                const SizedBox(height: 16),
                Text(
                  _error!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        ExpressivePress(
          pressedScale: ExpressivePress.cardScale,
          child: TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: const Text('Позже'),
          ),
        ),
        ExpressivePress(
          pressedScale: ExpressivePress.cardScale,
          child: FilledButton(
            key: const Key('app_update_install_button'),
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: _busy ? null : _update,
            child: Text(_error == null ? 'Обновить' : 'Повторить'),
          ),
        ),
      ],
    );
  }
}
