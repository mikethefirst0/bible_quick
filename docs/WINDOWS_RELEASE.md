# Сборка Windows 11 (`.exe`, `.msi`) и Microsoft Store (`.msix`)

Проект полностью настроен для Windows 11 x64 (`windows/`, локальная база SQLite в `%APPDATA%` через `sqflite_common_ffi`, адаптивный макет с клавиатурной навигацией, диалог сохранения экспорта и многоразмерная иконка `app_icon.ico`).

---

## 1. Облачная сборка через GitHub Actions (без установки Visual Studio на ПК)

В репозитории добавлен готовый workflow [`.github/workflows/windows_release.yml`](../.github/workflows/windows_release.yml) для раннера `windows-latest`, на котором уже установлены Visual Studio 2022 C++, Windows SDK и Inno Setup 6.

1. Загрузите репозиторий на GitHub и откройте **Actions → Windows Release (.exe, .msi, MS Store .msix) → Run workflow**.
2. При необходимости укажите реквизиты из **Microsoft Partner Center** прямо в полях запуска (`msix_identity_name`, `msix_publisher`, `msix_publisher_display_name`).
3. После выполнения скачайте два архива артефактов:
   - **`BibleQuick-Windows-Installers`**:
     - `BibleQuick-Setup-1.0.0.exe` (установщик Inno Setup 6 для Windows 11);
     - `BibleQuick-1.0.0.msi` (установщик WiX v5);
     - `BibleQuick-1.0.0-portable-x64.zip` (портативная сборка).
   - **`BibleQuick-MS-Store-MSIX`**:
     - `BibleQuick-Store.msix` — неподписанный пакет для загрузки в Microsoft Store;
     - `BibleQuick.msix` — самоподписанный тестовый `.msix` для локальной проверки на Windows 11.

---

## 2. Локальная сборка на Windows 11

### Необходимые инструменты
1. **Visual Studio 2022** (или Build Tools) с рабочей нагрузкой **«Desktop development with C++»** (*Разработка классических приложений на C++*) и Windows 11 SDK (даёт `cmake`, `msbuild`, `makeappx.exe`, `signtool.exe`).
2. **Inno Setup 6** (`ISCC.exe`) — для сборки установщика `.exe`.
3. *(Опционально, только для `.msi`)* **WiX Toolset v5**: `dotnet tool install --global wix`.

### Команды сборки
Через единый скрипт [`tools/build_windows.ps1`](../tools/build_windows.ps1):

```powershell
# Собрать всё (.exe, при наличии wix — .msi, тестовый .msix и пакет для MS Store)
.\tools\build_windows.ps1 -Target all

# Только установщик .exe:
.\tools\build_windows.ps1 -Target exe

# Только установщик .msi:
.\tools\build_windows.ps1 -Target msi

# Только пакет для Microsoft Store (.msix):
.\tools\build_windows.ps1 -Target store `
  -MsixIdentityName "12345Publisher.BibleQuick" `
  -MsixPublisher "CN=XXXXXXXX-XXXX-XXXX-XXXX-XXXXXXXXXXXX" `
  -MsixPublisherDisplayName "Your Name"
```

---

## 3. Подготовка и загрузка в Microsoft Store

Перед отправкой `BibleQuick-Store.msix` в **Microsoft Partner Center**:
1. В Partner Center откройте **Apps and games → ваш продукт → Product management → Product identity**.
2. Перенесите значения в секцию `msix_config:` файла `pubspec.yaml` (или передайте параметрами в GitHub Actions / `build_windows.ps1`):
   - `identity_name` ← `Package/Identity/Name`
   - `publisher` ← `Package/Identity/Publisher` (`CN=...`)
   - `publisher_display_name` ← `Package/Properties/PublisherDisplayName`
   - `msix_version` — четырёхкомпонентная версия (`1.0.0.0`), увеличивайте перед каждым новым обновлением в Store.
3. Собирайте пакет флагом `--store` (уже включён для `BibleQuick-Store.msix`): локальный `.pfx`-сертификат не требуется, Microsoft Store переподписывает пакет автоматически при публикации.
