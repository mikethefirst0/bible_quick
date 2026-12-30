import 'package:material_ui/material_ui.dart';

import '../data/app_updater.dart';
import 'app_theme.dart';
import 'widgets/expressive_press.dart';
import 'widgets/responsive_container.dart';

/// Resolves the installed app version for display on [AboutScreen].
///
/// Returns an empty string when the platform bridge is unavailable or does not
/// report a version, so the screen hides the version line instead of showing a
/// stale value.
Future<String> resolveAboutVersion(AppUpdater updater) async {
  try {
    final version = await updater.currentVersion();
    if (version.isEmpty || version == '0.0.0') {
      return '';
    }
    return version;
  } catch (_) {
    return '';
  }
}

/// About screen showing application version and a trigger to re-import EPUB.
class AboutScreen extends StatelessWidget {
  /// Creates an [AboutScreen].
  ///
  /// [appVersion] is empty when the installed version is unknown; the version
  /// line is then omitted.
  const AboutScreen({
    this.appVersion = '',
    this.onReimportEpub,
    super.key,
  });

  /// Semantic application version string, or empty when unavailable.
  final String appVersion;

  /// Optional callback invoked when the user taps «Переимпортировать EPUB».
  final VoidCallback? onReimportEpub;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('О приложении')),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 680,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Icon(
                              Icons.menu_book_rounded,
                              size: 36,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    'Bib_Go',
                                    style: theme.textTheme.headlineSmall
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  if (appVersion.isNotEmpty)
                                    Text(
                                      'Версия $appVersion',
                                      key: const Key('about_version_text'),
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Офлайн-приложение для быстрого перехода к месту '
                          'Писания по буквенному коду и чтения с настройками '
                          'оформления.\n\n'
                          'Разделы:\n'
                          '• Переход — ввод кода книги, главы и стиха; на '
                          'главном экране также открываются «Сокращения», '
                          '«Поиск», «Закладки», «Блокнот» и «Тренажёр»;\n'
                          '• Чтение — меню стиха: копирование, другие '
                          'переводы, перекрёстные ссылки, заметка, выделение, '
                          'запись, закладка и ярлык на рабочий стол;\n'
                          '• Настройки — оформление, переводы, импорт EPUB, '
                          'обновления.\n\n'
                          'Данные можно перенести на другое устройство '
                          'по анимированному QR-коду.',
                          style: theme.textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Перекрёстные ссылки: OpenBible.info '
                          '(openbible.info/labs/cross-references), '
                          'лицензия CC BY 4.0.',
                          key: const Key('about_cross_refs_credit'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                ExpressivePress(
                  pressedScale: ExpressivePress.cardScale,
                  child: FilledButton.icon(
                    key: const Key('about_reimport_button'),
                    onPressed: onReimportEpub,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    icon: const Icon(Icons.file_upload_rounded),
                    label: const Text('Переимпортировать EPUB'),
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
