import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';
import 'widgets/expressive_press.dart';
import 'widgets/responsive_container.dart';

/// About screen showing application version and a trigger to re-import EPUB.
class AboutScreen extends StatelessWidget {
  /// Creates an [AboutScreen].
  const AboutScreen({
    this.appVersion = '1.1.0+2',
    this.onReimportEpub,
    super.key,
  });

  /// Semantic application version string.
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
                              Icons.menu_book_outlined,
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
                                  Text(
                                    'Версия $appVersion',
                                    key: const Key('about_version_text'),
                                    style: theme.textTheme.bodyMedium?.copyWith(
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
                          'Вкладки:\n'
                          '• Переход — ввод кода книги, главы и стиха;\n'
                          '• Сокращения — коды всех книг;\n'
                          '• Поиск — быстрый поиск по тексту;\n'
                          '• Закладки — сохранённые места;\n'
                          '• Блокнот — записи со ссылками, папками и тегами;\n'
                          '• Тренажёр — заучивание стихов;\n'
                          '• Настройки — оформление, переводы, обновления.\n\n'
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
                    icon: const Icon(Icons.file_upload_outlined),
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
