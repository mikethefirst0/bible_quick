import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';
import 'widgets/expressive_press.dart';
import 'extended_mode_notifier.dart';
import '../domain/models/app_settings.dart';
import '../domain/models/bible_translation.dart';
import 'haptics.dart';
import 'app_settings_notifier.dart';
import 'widgets/app_surface_motion.dart';

/// Opens a modal bottom sheet to configure translation, theme, typography,
/// wakelock, auto-open behavior, and left-handed keypad layout.
Future<void> showReaderSettingsSheet(
  BuildContext context,
  AppSettingsNotifier notifier, {
  Future<bool> Function(BibleTranslation target)? onSelectTranslation,
  bool hasNwtImported = true,
  Set<BibleTranslation>? importedTranslations,
}) {
  final effectiveImported =
      importedTranslations ??
      <BibleTranslation>{
        BibleTranslation.synodal,
        if (hasNwtImported) BibleTranslation.nwt,
      };
  return showAppBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) {
      return SafeArea(
        child: ValueListenableBuilder<AppSettings>(
          valueListenable: notifier,
          builder: (context, settings, _) {
            final theme = Theme.of(context);
            final colorScheme = theme.colorScheme;
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.xs,
                AppSpacing.xl,
                AppSpacing.xxl,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'Настройки чтения и ввода',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  const _SectionHeader('Перевод Библии'),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: <Widget>[
                      for (final translation in visibleTranslations())
                        Builder(
                          builder: (context) {
                            final requiresImport =
                                translation.requiresEpubImport &&
                                !effectiveImported.contains(translation);
                            return Tooltip(
                              message: requiresImport
                                  ? '${translation.displayName} · '
                                        'требуется импорт EPUB'
                                  : translation.displayName,
                              child: HapticPress(
                                child: ChoiceChip(
                                  key: Key(
                                    'settings_translation_${translation.id}',
                                  ),
                                  label: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Flexible(
                                        child: Text(
                                          translation.shortName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      if (requiresImport)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            left: AppSpacing.xs,
                                          ),
                                          child: Icon(
                                            Icons.download_rounded,
                                            size: 16,
                                            color: colorScheme.onSurfaceVariant,
                                            semanticLabel:
                                                'Требуется импорт EPUB',
                                          ),
                                        ),
                                    ],
                                  ),
                                  selected: settings.translation == translation,
                                  onSelected: (_) async {
                                    if (settings.translation == translation) {
                                      return;
                                    }
                                    if (onSelectTranslation != null) {
                                      await onSelectTranslation(translation);
                                    } else {
                                      await notifier.update(
                                        settings.copyWith(
                                          translation: translation,
                                        ),
                                      );
                                    }
                                  },
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xxl),
                  const _SectionHeader('Тема'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      for (final palette in ThemePalette.values)
                        HapticPress(
                          child: ChoiceChip(
                            key: Key('settings_palette_${palette.name}'),
                            label: Text(_paletteLabel(palette)),
                            selected: settings.themeMode.palette == palette,
                            onSelected: (_) => notifier.update(
                              settings.copyWith(
                                themeMode: AppThemeModeParts.compose(
                                  palette,
                                  settings.themeMode.brightness,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (AppThemeModeParts.brightnessesFor(
                        settings.themeMode.palette,
                      ).length >
                      1) ...<Widget>[
                    const SizedBox(height: 8),
                    HapticPress(
                      child: SegmentedButton<ThemeBrightness>(
                        key: const Key('settings_brightness'),
                        showSelectedIcon: false,
                        segments: <ButtonSegment<ThemeBrightness>>[
                          for (final b in AppThemeModeParts.brightnessesFor(
                            settings.themeMode.palette,
                          ))
                            ButtonSegment<ThemeBrightness>(
                              value: b,
                              label: Text(_brightnessLabel(b)),
                            ),
                        ],
                        selected: <ThemeBrightness>{
                          settings.themeMode.brightness,
                        },
                        onSelectionChanged: (s) => notifier.update(
                          settings.copyWith(
                            themeMode: AppThemeModeParts.compose(
                              settings.themeMode.palette,
                              s.first,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.xxl),
                  const _SectionHeader('Тема чтения'),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      for (final readerTheme in ReaderThemeMode.values)
                        HapticPress(
                          child: ChoiceChip(
                            key: Key(
                              'settings_reader_theme_${readerTheme.name}',
                            ),
                            label: Text(_readerThemeLabel(readerTheme)),
                            selected: settings.readerTheme == readerTheme,
                            onSelected: (_) => notifier.update(
                              settings.copyWith(readerTheme: readerTheme),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xxl),
                  const _SectionHeader('Текст и чтение'),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'Размер шрифта',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      Text(
                        '${settings.fontSize.toStringAsFixed(0)} sp',
                        key: const Key('settings_font_size_value'),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      _ResetButton(
                        key: const Key('settings_font_size_reset'),
                        tooltip: 'Исходный размер шрифта',
                        enabled:
                            settings.fontSize != AppSettings.defaultFontSize,
                        onPressed: () => notifier.update(
                          settings.copyWith(
                            fontSize: AppSettings.defaultFontSize,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    key: const Key('settings_font_size_slider'),
                    min: AppSettings.minFontSize,
                    max: AppSettings.maxFontSize,
                    divisions: 20,
                    value: settings.fontSize,
                    onChanged: (v) =>
                        notifier.update(settings.copyWith(fontSize: v)),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'Межстрочный интервал',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      Text(
                        settings.lineHeight.toStringAsFixed(2),
                        key: const Key('settings_line_height_value'),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      _ResetButton(
                        key: const Key('settings_line_height_reset'),
                        tooltip: 'Исходный интервал',
                        enabled:
                            settings.lineHeight !=
                            AppSettings.defaultLineHeight,
                        onPressed: () => notifier.update(
                          settings.copyWith(
                            lineHeight: AppSettings.defaultLineHeight,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    key: const Key('settings_line_height_slider'),
                    min: AppSettings.minLineHeight,
                    max: AppSettings.maxLineHeight,
                    divisions: 13,
                    value: settings.lineHeight,
                    onChanged: (v) =>
                        notifier.update(settings.copyWith(lineHeight: v)),
                  ),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'Ширина колонки',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      Text(
                        '${settings.readingWidth.round()}',
                        key: const Key('settings_reading_width_value'),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      _ResetButton(
                        key: const Key('settings_reading_width_reset'),
                        tooltip: 'Исходная ширина',
                        enabled:
                            settings.readingWidth !=
                            AppSettings.defaultReadingWidth,
                        onPressed: () => notifier.update(
                          settings.copyWith(
                            readingWidth: AppSettings.defaultReadingWidth,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    key: const Key('settings_reading_width_slider'),
                    min: AppSettings.minReadingWidth,
                    max: AppSettings.maxReadingWidth,
                    divisions: 13,
                    value: settings.readingWidth,
                    onChanged: (v) =>
                        notifier.update(settings.copyWith(readingWidth: v)),
                  ),
                  SwitchListTile(
                    key: const Key('settings_warm_filter_switch'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Тёплый фильтр'),
                    subtitle: const Text(
                      'Янтарный оттенок для вечернего чтения',
                    ),
                    value: settings.warmFilter,
                    onChanged: (v) =>
                        notifier.update(settings.copyWith(warmFilter: v)),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    'Шрифт текста',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: 8,
                    children: <Widget>[
                      HapticPress(
                        child: ChoiceChip(
                          key: const Key('settings_font_roboto'),
                          label: const Text('Roboto'),
                          selected:
                              settings.fontFamily == ReaderFontFamily.roboto,
                          onSelected: (_) => notifier.update(
                            settings.copyWith(
                              fontFamily: ReaderFontFamily.roboto,
                            ),
                          ),
                        ),
                      ),
                      HapticPress(
                        child: ChoiceChip(
                          key: const Key('settings_font_serif'),
                          label: const Text('PT Serif'),
                          selected:
                              settings.fontFamily == ReaderFontFamily.serif,
                          onSelected: (_) => notifier.update(
                            settings.copyWith(
                              fontFamily: ReaderFontFamily.serif,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  ExpressivePress(
                    pressedScale: ExpressivePress.cardScale,
                    child: OutlinedButton.icon(
                      key: const Key('settings_reset_appearance_button'),
                      onPressed:
                          settings.withDefaultReadingAppearance() == settings &&
                              settings.themeMode == AppSettings.defaultThemeMode
                          ? null
                          : () => notifier.update(
                              settings.withDefaultReadingAppearance().copyWith(
                                themeMode: AppSettings.defaultThemeMode,
                              ),
                            ),
                      icon: const Icon(Icons.restart_alt_rounded),
                      label: const Text('Вернуть исходное оформление'),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxl),
                  const Divider(),
                  const SizedBox(height: AppSpacing.lg),
                  const _SectionHeader('Поведение'),
                  const SizedBox(height: AppSpacing.sm),
                  SwitchListTile(
                    key: const Key('settings_shimmer_switch'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Анимации блеска'),
                    subtitle: const Text(
                      'Переливы золота и серебра на значках, клавишах и подписях',
                    ),
                    value: settings.shimmerAnimations,
                    onChanged: (v) => notifier.update(
                      settings.copyWith(shimmerAnimations: v),
                    ),
                  ),
                  SwitchListTile(
                    key: const Key('settings_wakelock_switch'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Не гасить экран при чтении'),
                    value: settings.keepScreenOn,
                    onChanged: (v) =>
                        notifier.update(settings.copyWith(keepScreenOn: v)),
                  ),
                  SwitchListTile(
                    key: const Key('settings_auto_open_switch'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Автопереход после «:» (400 мс)'),
                    value: settings.autoOpenVerse,
                    onChanged: (v) =>
                        notifier.update(settings.copyWith(autoOpenVerse: v)),
                  ),
                  SwitchListTile(
                    key: const Key('settings_left_handed_switch'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Режим для левшей'),
                    subtitle: const Text('Зеркальная цифровая панель'),
                    value: settings.leftHandedMode,
                    onChanged: (v) =>
                        notifier.update(settings.copyWith(leftHandedMode: v)),
                  ),
                  SwitchListTile(
                    key: const Key('settings_haptics_switch'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Тактильный отклик'),
                    subtitle: const Text(
                      'Короткие вибрации при нажатиях и действиях',
                    ),
                    value: settings.hapticsEnabled,
                    onChanged: (v) =>
                        notifier.update(settings.copyWith(hapticsEnabled: v)),
                  ),
                  const SizedBox(height: AppSpacing.xxl),
                  const Divider(),
                  const SizedBox(height: AppSpacing.lg),
                  const _SectionHeader('Для опытных'),
                  const SizedBox(height: AppSpacing.sm),
                  SwitchListTile(
                    key: const Key('settings_book_grid_input_switch'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Выбор книги из списка'),
                    subtitle: const Text(
                      'Вместо букв — все 66 книг плитками по порядку. '
                      'Нажмите книгу, затем главу, затем стих.',
                    ),
                    value: settings.bookGridInput,
                    onChanged: notifier.setBookGridInput,
                  ),
                  SwitchListTile(
                    key: const Key('settings_book_number_input_switch'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Ввод по номеру книги'),
                    subtitle: const Text(
                      'Вместо букв — номер книги: 1 — Бытие, 40 — Матфея, '
                      '66 — Откровение. Затем глава и стих как обычно.',
                    ),
                    value: settings.bookNumberInput,
                    onChanged: notifier.setBookNumberInput,
                  ),
                ],
              ),
            );
          },
        ),
      );
    },
  );
}

String _paletteLabel(ThemePalette p) => switch (p) {
  ThemePalette.gold => 'Золотая',
  ThemePalette.silver => 'Серебряная',
  ThemePalette.standard => 'Обычная',
  ThemePalette.wallpaper => 'Цвета обоев',
};

String _brightnessLabel(ThemeBrightness b) => switch (b) {
  ThemeBrightness.system => 'Системная',
  ThemeBrightness.light => 'Светлая',
  ThemeBrightness.dark => 'Тёмная',
  ThemeBrightness.amoled => 'AMOLED',
};

String _readerThemeLabel(ReaderThemeMode mode) => switch (mode) {
  ReaderThemeMode.auto => 'Как в приложении',
  ReaderThemeMode.paper => 'Бумага',
  ReaderThemeMode.sepia => 'Сепия',
  ReaderThemeMode.dark => 'Тёмная',
};

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      label,
      style: theme.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
        color: theme.colorScheme.onSurface,
      ),
    );
  }
}

class _ResetButton extends StatelessWidget {
  const _ResetButton({
    super.key,
    required this.tooltip,
    required this.enabled,
    required this.onPressed,
  });

  final String tooltip;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      icon: const Icon(Icons.restart_alt_rounded),
      onPressed: enabled ? onPressed : null,
    );
  }
}
