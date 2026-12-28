# SimQuiet 0.1.1

Утилита для строки меню macOS. Переключает выход запущенных симуляторов iOS с System на BlackHole 2ch. Не меняет системный выход Mac, микрофон, проекты и схемы Xcode. Не записывает звук. Интерфейс на русском и английском.

## Локальная сборка

Проверено на Apple Silicon, macOS 27.2.1 и Xcode 27.2. Для управления симуляторами нужен полный Xcode 27 с командами simctl и devicectl. Драйвер [BlackHole 2ch](https://github.com/ExistentialAudio/BlackHole) установите отдельно, если это допускают правила рабочего Mac. Сам драйвер в архив не входит.

Откройте Terminal в распакованной папке SimQuiet и выполните

```sh
bash test.sh
bash build.sh
open build/SimQuiet.app
```

Если установлено несколько версий Xcode, проверьте `xcode-select -p` и `xcrun devicectl device settings audio --help`. Утилита использует выбранный в системе Xcode. Сборка выполняется для архитектуры текущего Mac и подписывается локально. Готовое приложение можно перенести в Applications. Для автозапуска сначала перенесите приложение, затем выберите «Открывать при входе». На управляемых Mac и для локальной подписи эта функция может быть ограничена.

## Проверка за минуту

1. Запустите симулятор iOS. Нажмите значок SimQuiet в строке меню. Счётчик показывает, сколько запущенных симуляторов используют BlackHole.
2. В строке нужного устройства выберите BlackHole. Панель останется открытой и покажет BlackHole 2ch после подтверждения от Xcode. В Device Hub откройте Device → Sound → Sound Output и проверьте выбор BlackHole 2ch.
3. Для возврата звука выберите System. Другой вариант — включить автоматику для всех симуляторов, а затем нажать «Вернуть звук и отключить автоматику».

При первом запуске автоматический режим выключен. Когда он включён, SimQuiet проверяет устройства примерно каждые 8 секунд. Это значит, что в начале запуска звук может успеть попасть на динамики. Исключения сохраняются между запусками. Ручной возврат System при включённой автоматике добавляет устройство в исключения. Внешние назначения BlackHole и явно выбранные наушники утилита не меняет.

Утилита отслеживает симуляторы, а не сеансы Run или Test. Stop в Xcode может оставить симулятор работающим. При обычном выходе из SimQuiet восстанавливаются только изменённые ею выходы. Для выключенных симуляторов попытка восстановления откладывается до их следующего запуска при работающей утилите. Состояние хранится в `~/Library/Application Support/SimQuiet/routes.json`. Не запускайте параллельно другие скрипты управления звуком на тех же устройствах. Для схем со скриптами Pre-actions и Post-actions добавьте соответствующие симуляторы в исключения.

Если утилита аварийно завершилась, откройте её снова и нажмите «Вернуть звук и отключить автоматику». Вручную вернуть звук можно в Device Hub → Device → Sound → Sound Output → System. Перед удалением программы выключите автоматику и запуск при входе, восстановите звук, закройте приложение.

## Перед распространением готовой сборки

Это локальная версия с подписью ad hoc. Для публичного релиза выберите собственный CFBundleIdentifier в Info.plist, пересоберите приложение и задайте в терминале переменные DEVELOPER_ID и NOTARY_PROFILE. Первая содержит имя сертификата Developer ID Application, вторая — имя заранее настроенного профиля notarytool в Keychain. Команды ниже предназначены только для владельца релиза. Команда submit передаёт архив Apple.

```sh
set -eu
bash test.sh
bash build.sh
app=build/SimQuiet.app
codesign --force --options runtime --timestamp --sign "${DEVELOPER_ID:?}" "$app"
codesign --verify --strict --verbose=2 "$app"
ditto -c -k --keepParent "$app" build/SimQuiet-submit.zip
xcrun notarytool submit build/SimQuiet-submit.zip --keychain-profile "${NOTARY_PROFILE:?}" --wait
```

Только после статуса Accepted прикрепите билет Apple, проверьте приложение и подготовьте архив для передачи.

```sh
set -eu
xcrun stapler staple build/SimQuiet.app
xcrun stapler validate build/SimQuiet.app
spctl --assess --type execute --verbose=4 build/SimQuiet.app
ditto -c -k --keepParent build/SimQuiet.app build/SimQuiet-release.zip
```

Перед публикацией проверьте скачанный архив на отдельном Mac. См. [нотарификацию ПО в документации Apple](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution).
