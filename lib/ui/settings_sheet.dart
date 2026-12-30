import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';
import 'typography.dart';
import 'widgets/expressive_press.dart';
import 'extended_mode_notifier.dart';
import '../domain/models/app_settings.dart';
import '../domain/models/bible_translation.dart';
import '../domain/models/home_verse.dart';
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
            return _SettingsSheetContent(
              settings: settings,
              notifier: notifier,
              onSelectTranslation: onSelectTranslation,
              importedTranslations: effectiveImported,
            );
          },
        ),
      );
    },
  );
}

/// The scrollable body of the settings sheet, grouped into five sections:
/// «Чтение», «Ввод», «Записи», «Оформление», «Для опытных».
class _SettingsSheetContent extends StatelessWidget {
  const _SettingsSheetContent({
    required this.settings,
    required this.notifier,
    required this.onSelectTranslation,
    required this.importedTranslations,
  });

  final AppSettings settings;
  final AppSettingsNotifier notifier;
  final Future<bool> Function(BibleTranslation target)? onSelectTranslation;
  final Set<BibleTranslation> importedTranslations;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final readerThemePreviews = <ReaderThemeMode, ThemeData>{
      for (final mode in _readerThemePickerOrder)
        mode: AppTheme.resolveReaderTheme(mode, theme),
    };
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
          ..._readingSection(theme, readerThemePreviews),
          const _SectionBreak(),
          ..._inputSection(),
          const _SectionBreak(),
          ..._recordsSection(),
          const _SectionBreak(),
          ..._appearanceSection(theme),
          const _SectionBreak(),
          ..._advancedSection(),
        ],
      ),
    );
  }

  List<Widget> _readingSection(
    ThemeData theme,
    Map<ReaderThemeMode, ThemeData> readerThemePreviews,
  ) {
    final colorScheme = theme.colorScheme;
    return <Widget>[
      const _SectionHeader('Чтение'),
      const SizedBox(height: AppSpacing.md),
      const _GroupTitle(
        title: 'Перевод Библии',
        description: 'Какой перевод открывается в читалке и поиске',
        descriptionKey: Key('settings_desc_translation'),
      ),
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
                    !importedTranslations.contains(translation);
                return Tooltip(
                  message: requiresImport
                      ? '${translation.displayName} · требуется импорт EPUB'
                      : translation.displayName,
                  child: HapticPress(
                    child: ChoiceChip(
                      key: Key('settings_translation_${translation.id}'),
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
                                semanticLabel: 'Требуется импорт EPUB',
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
                          await onSelectTranslation!(translation);
                        } else {
                          await notifier.update(
                            settings.copyWith(translation: translation),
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
      const SizedBox(height: AppSpacing.lg),
      const _GroupTitle(
        title: 'Тема чтения',
        description: 'Фон и цвет текста страницы читалки',
        descriptionKey: Key('settings_desc_reader_theme'),
      ),
      const SizedBox(height: AppSpacing.sm),
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: <Widget>[
          for (final readerTheme in _readerThemePickerOrder)
            HapticPress(
              child: ChoiceChip(
                key: Key('settings_reader_theme_${readerTheme.name}'),
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    _readerThemeSwatch(
                      readerTheme,
                      readerThemePreviews[readerTheme]!,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Flexible(
                      child: Text(
                        _readerThemeLabel(readerTheme),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                selected: settings.readerTheme == readerTheme,
                onSelected: (_) => notifier.update(
                  settings.copyWith(readerTheme: readerTheme),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: AppSpacing.lg),
      Row(
        children: <Widget>[
          Expanded(
            child: Text(
              'Размер шрифта',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _controlTitleStyle(theme),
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
            enabled: settings.fontSize != AppSettings.defaultFontSize,
            onPressed: () => notifier.update(
              settings.copyWith(fontSize: AppSettings.defaultFontSize),
            ),
          ),
        ],
      ),
      const _SettingDescription(
        key: Key('settings_desc_font_size'),
        text: 'Размер текста стихов в читалке',
      ),
      Slider(
        key: const Key('settings_font_size_slider'),
        min: AppSettings.minFontSize,
        max: AppSettings.maxFontSize,
        divisions: 20,
        value: settings.fontSize,
        onChanged: (v) => notifier.update(settings.copyWith(fontSize: v)),
      ),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Expanded(
            child: Text(
              'Межстрочный интервал',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _controlTitleStyle(theme),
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
            enabled: settings.lineHeight != AppSettings.defaultLineHeight,
            onPressed: () => notifier.update(
              settings.copyWith(lineHeight: AppSettings.defaultLineHeight),
            ),
          ),
        ],
      ),
      const _SettingDescription(
        key: Key('settings_desc_line_height'),
        text: 'Расстояние между строками стихов',
      ),
      Slider(
        key: const Key('settings_line_height_slider'),
        min: AppSettings.minLineHeight,
        max: AppSettings.maxLineHeight,
        divisions: 13,
        value: settings.lineHeight,
        onChanged: (v) => notifier.update(settings.copyWith(lineHeight: v)),
      ),
      Row(
        children: <Widget>[
          Expanded(
            child: Text(
              'Ширина колонки',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _controlTitleStyle(theme),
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
            enabled: settings.readingWidth != AppSettings.defaultReadingWidth,
            onPressed: () => notifier.update(
              settings.copyWith(readingWidth: AppSettings.defaultReadingWidth),
            ),
          ),
        ],
      ),
      const _SettingDescription(
        key: Key('settings_desc_reading_width'),
        text: 'Предельная ширина строки на широком экране',
      ),
      Slider(
        key: const Key('settings_reading_width_slider'),
        min: AppSettings.minReadingWidth,
        max: AppSettings.maxReadingWidth,
        divisions: 13,
        value: settings.readingWidth,
        onChanged: (v) => notifier.update(settings.copyWith(readingWidth: v)),
      ),
      const SizedBox(height: AppSpacing.sm),
      const _GroupTitle(
        title: 'Шрифт текста',
        description: 'Гарнитура текста стихов в читалке',
        descriptionKey: Key('settings_desc_font_family'),
      ),
      const SizedBox(height: AppSpacing.sm),
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: <Widget>[
          HapticPress(
            child: ChoiceChip(
              key: const Key('settings_font_roboto'),
              label: const Text('Roboto'),
              selected: settings.fontFamily == ReaderFontFamily.roboto,
              onSelected: (_) => notifier.update(
                settings.copyWith(fontFamily: ReaderFontFamily.roboto),
              ),
            ),
          ),
          HapticPress(
            child: ChoiceChip(
              key: const Key('settings_font_serif'),
              label: const Text('PT Serif'),
              selected: settings.fontFamily == ReaderFontFamily.serif,
              onSelected: (_) => notifier.update(
                settings.copyWith(fontFamily: ReaderFontFamily.serif),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.sm),
      SwitchListTile(
        key: const Key('settings_warm_filter_switch'),
        contentPadding: EdgeInsets.zero,
        title: const Text('Тёплый фильтр'),
        subtitle: const Text('Янтарный оттенок для вечернего чтения'),
        value: settings.warmFilter,
        onChanged: (v) => notifier.update(settings.copyWith(warmFilter: v)),
      ),
      SwitchListTile(
        key: const Key('settings_wakelock_switch'),
        contentPadding: EdgeInsets.zero,
        title: const Text('Не гасить экран при чтении'),
        subtitle: const Text('Экран не гаснет, пока открыта читалка'),
        value: settings.keepScreenOn,
        onChanged: (v) => notifier.update(settings.copyWith(keepScreenOn: v)),
      ),
      const SizedBox(height: AppSpacing.sm),
      const _GroupTitle(
        title: 'Стих на главном экране',
        description: 'Что показывать в карточке над клавиатурой',
        descriptionKey: Key('settings_desc_home_verse'),
      ),
      const SizedBox(height: AppSpacing.sm),
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: <Widget>[
          for (final source in HomeVerseSource.values)
            HapticPress(
              child: ChoiceChip(
                key: Key('settings_home_verse_${source.name}'),
                label: Text(_homeVerseSourceLabel(source)),
                selected: settings.homeVerseSource == source,
                onSelected: (_) {
                  if (settings.homeVerseSource == source) {
                    return;
                  }
                  notifier.setHomeVerseSource(source);
                },
              ),
            ),
        ],
      ),
      if (settings.homeVerseSource == HomeVerseSource.favourite &&
          settings.favouriteVerse == null) ...<Widget>[
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Отметьте стих в читалке: удерживайте стих → '
          '«Сделать любимым»',
          key: const Key('settings_home_verse_favourite_hint'),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    ];
  }

  List<Widget> _inputSection() {
    return <Widget>[
      const _SectionHeader('Ввод'),
      const SizedBox(height: AppSpacing.sm),
      SwitchListTile(
        key: const Key('settings_auto_open_switch'),
        contentPadding: EdgeInsets.zero,
        title: const Text('Автопереход после «:» (400 мс)'),
        subtitle: const Text(
          'Открыть набранный стих после двоеточия и короткой паузы',
        ),
        value: settings.autoOpenVerse,
        onChanged: (v) => notifier.update(settings.copyWith(autoOpenVerse: v)),
      ),
      SwitchListTile(
        key: const Key('settings_left_handed_switch'),
        contentPadding: EdgeInsets.zero,
        title: const Text('Режим для левшей'),
        subtitle: const Text('Зеркальная цифровая панель'),
        value: settings.leftHandedMode,
        onChanged: (v) => notifier.update(settings.copyWith(leftHandedMode: v)),
      ),
      SwitchListTile(
        key: const Key('settings_haptics_switch'),
        contentPadding: EdgeInsets.zero,
        title: const Text('Тактильный отклик'),
        subtitle: const Text('Короткие вибрации при нажатиях и действиях'),
        value: settings.hapticsEnabled,
        onChanged: (v) => notifier.update(settings.copyWith(hapticsEnabled: v)),
      ),
    ];
  }

  List<Widget> _recordsSection() {
    return <Widget>[
      const _SectionHeader('Записи'),
      const SizedBox(height: AppSpacing.sm),
      SwitchListTile(
        key: const Key('settings_auto_verse_text_switch'),
        contentPadding: EdgeInsets.zero,
        title: const Text('Вставлять текст стиха автоматически'),
        subtitle: const Text(
          'Ссылка «MF 6 33» и пробел — текст стиха вставится сам',
        ),
        value: settings.notebookAutoVerseText,
        onChanged: notifier.setNotebookAutoVerseText,
      ),
      SwitchListTile(
        key: const Key('settings_live_links_switch'),
        contentPadding: EdgeInsets.zero,
        title: const Text('Ссылки на стихи в записях'),
        subtitle: const Text(
          'Стих в записи нажимается и сразу открывает читалку',
        ),
        value: settings.notebookLiveLinks,
        onChanged: notifier.setNotebookLiveLinks,
      ),
    ];
  }

  List<Widget> _appearanceSection(ThemeData theme) {
    return <Widget>[
      const _SectionHeader('Оформление'),
      const SizedBox(height: AppSpacing.md),
      const _GroupTitle(
        title: 'Тема',
        description: 'Палитра и яркость всего приложения',
        descriptionKey: Key('settings_desc_theme'),
      ),
      const SizedBox(height: AppSpacing.sm),
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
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
      if (AppThemeModeParts.brightnessesFor(settings.themeMode.palette).length >
          1) ...<Widget>[
        const SizedBox(height: AppSpacing.sm),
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
            selected: <ThemeBrightness>{settings.themeMode.brightness},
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
      const SizedBox(height: AppSpacing.sm),
      SwitchListTile(
        key: const Key('settings_shimmer_switch'),
        contentPadding: EdgeInsets.zero,
        title: const Text('Анимации блеска'),
        subtitle: const Text(
          'Переливы золота и серебра на значках, клавишах и подписях',
        ),
        value: settings.shimmerAnimations,
        onChanged: (v) =>
            notifier.update(settings.copyWith(shimmerAnimations: v)),
      ),
      const SizedBox(height: AppSpacing.sm),
      const _SettingDescription(
        key: Key('settings_desc_reset_appearance'),
        text: 'Вернёт тему, шрифт, интервалы и ширину по умолчанию',
      ),
      const SizedBox(height: AppSpacing.sm),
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
    ];
  }

  List<Widget> _advancedSection() {
    return <Widget>[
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
    ];
  }
}

TextStyle? _controlTitleStyle(ThemeData theme) => theme.textTheme.titleSmall
    ?.copyWith(fontWeight: FontWeight.w600, color: theme.colorScheme.onSurface);

String _homeVerseSourceLabel(HomeVerseSource source) => switch (source) {
  HomeVerseSource.lastRead => 'Последний прочитанный',
  HomeVerseSource.favourite => 'Любимый стих',
  HomeVerseSource.random => 'Случайный',
  HomeVerseSource.recentRotation => 'Недавние по очереди',
  HomeVerseSource.verseOfDay => 'Стих дня',
  HomeVerseSource.hidden => 'Скрыть',
};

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

const List<ReaderThemeMode> _readerThemePickerOrder = <ReaderThemeMode>[
  ReaderThemeMode.auto,
  ReaderThemeMode.paper,
  ReaderThemeMode.linen,
  ReaderThemeMode.sepia,
  ReaderThemeMode.stone,
  ReaderThemeMode.dark,
  ReaderThemeMode.nightInk,
  ReaderThemeMode.forest,
];

String _readerThemeLabel(ReaderThemeMode mode) => switch (mode) {
  ReaderThemeMode.auto => 'Как в приложении',
  ReaderThemeMode.paper => 'Бумага',
  ReaderThemeMode.sepia => 'Сепия',
  ReaderThemeMode.dark => 'Тёмная',
  ReaderThemeMode.linen => 'Лён',
  ReaderThemeMode.stone => 'Камень',
  ReaderThemeMode.nightInk => 'Ночные чернила',
  ReaderThemeMode.forest => 'Лес',
};

/// Small preview of a reading theme: page tone, ink glyph and accent line.
Widget _readerThemeSwatch(ReaderThemeMode mode, ThemeData preview) {
  final scheme = preview.colorScheme;
  return ExcludeSemantics(
    child: Container(
      key: Key('settings_reader_theme_swatch_${mode.name}'),
      width: AppSpacing.xl,
      height: AppSpacing.xl,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: AppRadii.smallAll,
        border: Border.all(color: scheme.outline),
      ),
      child: Stack(
        children: <Widget>[
          Center(
            child: Text(
              'А',
              key: Key('settings_reader_theme_swatch_glyph_${mode.name}'),
              style: TextStyle(
                fontFamily: AppTypography.serifFamily,
                fontSize: 11,
                height: 1,
                color: scheme.onSurface,
              ),
            ),
          ),
          Positioned(
            left: AppSpacing.xs,
            right: AppSpacing.xs,
            bottom: 2,
            child: Container(
              key: Key('settings_reader_theme_swatch_accent_${mode.name}'),
              height: 2,
              decoration: BoxDecoration(
                color: scheme.primary,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _SectionBreak extends StatelessWidget {
  const _SectionBreak();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(top: AppSpacing.xl, bottom: AppSpacing.lg),
      child: Divider(height: 1),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Text(
        label,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
          color: theme.colorScheme.onSurface,
        ),
      ),
    );
  }
}

/// Control group title with its one-line description underneath.
class _GroupTitle extends StatelessWidget {
  const _GroupTitle({
    required this.title,
    required this.description,
    required this.descriptionKey,
  });

  final String title;
  final String description;
  final Key descriptionKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(title, style: _controlTitleStyle(theme)),
        const SizedBox(height: AppSpacing.xs),
        _SettingDescription(key: descriptionKey, text: description),
      ],
    );
  }
}

/// One-line explanation under a setting or a control group.
class _SettingDescription extends StatelessWidget {
  const _SettingDescription({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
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
