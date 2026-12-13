# AI Task Monitor

[Русский](#русский) · [English](#english)

## Русский

AI Task Monitor — бесплатное приложение для Windows 11 и macOS, которое помогает следить за локальными задачами Codex и Claude Code в одном окне.

- Показывает доступные задачи и сведения об их действиях.
- Объединяет помощников Codex в карточке родительской задачи, когда связь подтверждена. В полном окне можно раскрыть их последние доступные действия; в компактном показывается количество помощников.
- Если агент опубликовал план, отображает его этапы и долю выполненных этапов. Одновременно в карточке видно до пяти этапов; остальные можно прокрутить.
- Без плана показывает доступную активность; процент не выводится, если данных для оценки недостаточно. Приблизительная оценка помечается знаком `≈`.
- Компактное окно можно держать поверх других окон и переключать задачи; настройки доступны в развёрнутом режиме. В macOS окно становится активным при наведении.
- Локальный диагностический журнал и предупреждение о возможном цикле помогают следить за работой. Предупреждение приблизительное и не останавливает задачу.

### Установка

Сборки для Windows и macOS доступны в [Releases](https://github.com/trueakaru-stack/ai-task-monitor/releases); перед установкой проверьте прилагаемую контрольную сумму SHA-256.

Установщик Windows добавляет приложение в список установленных программ; удаление сохраняет настройки и пользовательские данные. Установщик не подписан доверенным сертификатом, поэтому SmartScreen может показать предупреждение. Сборка macOS подписана ad hoc и не нотарифицирована Apple; Gatekeeper может предупредить или заблокировать запуск.

Исходники Windows находятся в ветке `windows`, macOS — в ветке `macos`. Состояние отдельных веток и опубликованных сборок может различаться.

### Конфиденциальность и обратная связь

Данные задач обрабатываются локально. Приложение проверяет обновления через GitHub; GitHub получает IP-адрес, но не содержимое задач. Подробности: [Windows](https://github.com/trueakaru-stack/ai-task-monitor/blob/windows/PRIVACY.md) · [macOS](https://github.com/trueakaru-stack/ai-task-monitor/blob/macos/PRIVACY.md). Отзывы и предложения: truea.k.a.ru@gmail.com.

### Лицензия

Исходный код доступен по [лицензии проекта](LICENSE): бесплатное использование, включая внутреннюю работу организаций, разрешено; монетизация продуктов, содержащих код, ограничена. При первом использовании или изменении кода требуется уведомление правообладателя. Для простого запуска приложения уведомление не нужно. Это не лицензия open source, одобренная OSI.

## English

AI Task Monitor is a free Windows 11 and macOS app for following local Codex and Claude Code tasks in one window.

- Shows available tasks and activity.
- Groups Codex assistants under their parent task when the relationship is confirmed. The expanded window can show their latest available activity; the compact window shows the number of assistants.
- When an agent publishes a plan, shows its steps and the share of completed steps. Up to five steps are visible per card; the rest can be scrolled.
- Without a plan, shows available activity and omits the percentage when there is not enough information to estimate it. Estimated values use `≈`.
- A compact window can stay above other windows and switch between tasks; settings are available in the expanded view. On macOS, hovering over the window activates it.
- A local diagnostic journal and a possible-loop warning help monitor activity. The warning is heuristic and does not stop a task.

### Installation

Windows and macOS packages are available in [Releases](https://github.com/trueakaru-stack/ai-task-monitor/releases); verify the accompanying SHA-256 checksum before installation.

The Windows installer registers the app in installed programs; removal preserves settings and user data. The installer does not have a trusted code signature, so SmartScreen may display a warning. The macOS build is ad-hoc signed and not notarized by Apple; Gatekeeper may warn or block it.

Windows source is in the `windows` branch and macOS source is in `macos`. Branch contents and published packages may differ.

### Privacy and feedback

Task data is processed locally. The app checks GitHub for updates; GitHub receives the IP address, but not task contents. Details: [Windows](https://github.com/trueakaru-stack/ai-task-monitor/blob/windows/PRIVACY.md) · [macOS](https://github.com/trueakaru-stack/ai-task-monitor/blob/macos/PRIVACY.md). Feedback: truea.k.a.ru@gmail.com.

### License

The [project license](LICENSE) allows free use, including internal business use, but restricts monetization of products containing the code. Users must notify the copyright holder when first using or modifying the code; no notice is required just to run the app. This is not an OSI-approved open-source license.

## Скриншоты / Screenshots

### Windows 0.2.23

#### Русский / Russian

| Развёрнуто / Expanded | Компактно / Compact |
| --- | --- |
| ![Windows 0.2.23, светлая тема](screenshots/windows-0.2.23-ru-light-expanded.png) | ![Windows 0.2.23, компактно, светлая тема](screenshots/windows-0.2.23-ru-light-compact.png) |
| ![Windows 0.2.23, тёмная тема](screenshots/windows-0.2.23-ru-dark-expanded.png) | ![Windows 0.2.23, компактно, тёмная тема](screenshots/windows-0.2.23-ru-dark-compact.png) |

#### English / Английский

| Expanded / Развёрнуто | Compact / Компактно |
| --- | --- |
| ![Windows 0.2.23 expanded, light](screenshots/windows-0.2.23-en-light-expanded.png) | ![Windows 0.2.23 compact, light](screenshots/windows-0.2.23-en-light-compact.png) |
| ![Windows 0.2.23 expanded, dark](screenshots/windows-0.2.23-en-dark-expanded.png) | ![Windows 0.2.23 compact, dark](screenshots/windows-0.2.23-en-dark-compact.png) |

Названия задач и действия приведены для примера. Изображения получены из WPF-превью Windows-версии.

Task titles and activities are examples. The images are Windows WPF previews.

[Развёрнуто, тёмная](screenshots/expanded-dark.png) · [Развёрнуто, светлая](screenshots/expanded-light.png) · [Компактно, тёмная](screenshots/compact-dark.png) · [Компактно, светлая](screenshots/compact-light.png)

### Windows 0.2.22

#### Русский / Russian

| Развёрнуто / Expanded | Компактно / Compact |
| --- | --- |
| ![Windows 0.2.22, светлая тема](screenshots/windows-0.2.22-ru-light-expanded.png) | ![Windows 0.2.22, компактно, светлая тема](screenshots/windows-0.2.22-ru-light-compact.png) |
| ![Windows 0.2.22, тёмная тема](screenshots/windows-0.2.22-ru-dark-expanded.png) | ![Windows 0.2.22, компактно, тёмная тема](screenshots/windows-0.2.22-ru-dark-compact.png) |

#### English / Английский

| Expanded / Развёрнуто | Compact / Компактно |
| --- | --- |
| ![Windows 0.2.22 expanded, light](screenshots/windows-0.2.22-en-light-expanded.png) | ![Windows 0.2.22 compact, light](screenshots/windows-0.2.22-en-light-compact.png) |
| ![Windows 0.2.22 expanded, dark](screenshots/windows-0.2.22-en-dark-expanded.png) | ![Windows 0.2.22 compact, dark](screenshots/windows-0.2.22-en-dark-compact.png) |

Названия задач и действия приведены для примера. Изображения получены из WPF-превью Windows-версии.

Task titles and activities are examples. The images are Windows WPF previews.

### Windows 0.2.21

#### Русский / Russian

| Развёрнуто / Expanded | Компактно / Compact |
| --- | --- |
| ![Windows 0.2.21, установленное приложение, светлая тема](screenshots/windows-0.2.21-ru-light-installed.png) | ![Windows 0.2.21, компактно, светлая тема](screenshots/windows-0.2.21-ru-light-compact.png) |
| ![Windows 0.2.21, установленное приложение, тёмная тема](screenshots/windows-0.2.21-ru-dark-installed.png) | ![Windows 0.2.21, компактно, тёмная тема](screenshots/windows-0.2.21-ru-dark-compact.png) |

#### English / Английский

| Expanded / Развёрнуто | Compact / Компактно |
| --- | --- |
| ![Windows 0.2.21 expanded, light](screenshots/windows-0.2.21-en-light-expanded.png) | ![Windows 0.2.21 compact, light](screenshots/windows-0.2.21-en-light-compact.png) |
| ![Windows 0.2.21 expanded, dark](screenshots/windows-0.2.21-en-dark-expanded.png) | ![Windows 0.2.21 compact, dark](screenshots/windows-0.2.21-en-dark-compact.png) |

| Общая прокрутка этапов и помощников / Shared plan and assistant scrolling | |
| --- | --- |
| ![Windows, светлая тема](screenshots/windows-0.2.21-ru-light-paused.png) | ![Windows, тёмная тема](screenshots/windows-0.2.21-ru-dark-paused.png) |
| ![Windows, shared scrolling, light](screenshots/windows-0.2.21-en-light-paused.png) | ![Windows, shared scrolling, dark](screenshots/windows-0.2.21-en-dark-paused.png) |

Названия задач и действия приведены для примера. Русские кадры развёрнутого окна сняты с установленного приложения; остальные изображения получены из WPF-превью Windows-версии.

Task titles and activities are examples. The Russian expanded views show the installed app; the other images are Windows WPF previews.

### Windows 0.2.20

#### Русский / Russian

| Развёрнуто / Expanded | Компактно / Compact |
| --- | --- |
| ![Windows 0.2.20, развёрнуто, светлая тема](screenshots/windows-0.2.20-ru-light-expanded.png) | ![Windows 0.2.20, компактно, светлая тема](screenshots/windows-0.2.20-ru-light-compact.png) |
| ![Windows 0.2.20, развёрнуто, тёмная тема](screenshots/windows-0.2.20-ru-dark-expanded.png) | ![Windows 0.2.20, компактно, тёмная тема](screenshots/windows-0.2.20-ru-dark-compact.png) |

#### English / Английский

| Expanded / Развёрнуто | Compact / Компактно |
| --- | --- |
| ![Windows 0.2.20 expanded, light](screenshots/windows-0.2.20-en-light-expanded.png) | ![Windows 0.2.20 compact, light](screenshots/windows-0.2.20-en-light-compact.png) |
| ![Windows 0.2.20 expanded, dark](screenshots/windows-0.2.20-en-dark-expanded.png) | ![Windows 0.2.20 compact, dark](screenshots/windows-0.2.20-en-dark-compact.png) |

Названия задач и действия приведены для примера. Изображения получены из WPF-превью приложения на Windows.

Task titles and activities are examples. The images are WPF previews of the app on Windows.

### Windows 0.2.19

| Развёрнуто / Expanded | Компактно / Compact |
| --- | --- |
| ![Windows expanded, dark](screenshots/windows-0.2.19-expanded-dark.png) | ![Windows compact, dark](screenshots/windows-0.2.19-compact-dark.png) |
| ![Windows expanded, light](screenshots/windows-0.2.19-expanded-light.png) | ![Windows compact, light](screenshots/windows-0.2.19-compact-light.png) |

| Компактно: один источник, тёмная тема / Compact: single source, dark | Компактно: один источник, светлая тема / Compact: single source, light |
| --- | --- |
| ![Windows compact, one source, dark](screenshots/windows-compact-same-source-dark.png) | ![Windows compact, one source, light](screenshots/windows-compact-same-source-light.png) |

| Возможная петля: развёрнуто / Possible loop: expanded | Возможная петля: компактно / Possible loop: compact |
| --- | --- |
| ![Windows possible loop, expanded, dark](screenshots/windows-expanded-loop-dark.png) | ![Windows possible loop, compact, dark](screenshots/windows-compact-loop-dark.png) |
| ![Windows possible loop, expanded, light](screenshots/windows-expanded-loop-light.png) | ![Windows possible loop, compact, light](screenshots/windows-compact-loop-light.png) |

| Источник недоступен: развёрнуто / Source unavailable: expanded | Источник недоступен: компактно / Source unavailable: compact |
| --- | --- |
| ![Windows source warning, expanded, dark](screenshots/windows-expanded-source-dark.png) | ![Windows source warning, compact, dark](screenshots/windows-compact-source-dark.png) |
| ![Windows source warning, expanded, light](screenshots/windows-expanded-source-light.png) | ![Windows source warning, compact, light](screenshots/windows-compact-source-light.png) |

| Помощники / Assistants | Claude Code компактно / Compact Claude Code |
| --- | --- |
| ![Windows assistants, dark](screenshots/windows-agents-dark.png) | ![Windows compact Claude Code, dark](screenshots/windows-compact-claude-dark.png) |
| ![Windows assistants, light](screenshots/windows-agents-light.png) | ![Windows compact Claude Code, light](screenshots/windows-compact-claude-light.png) |

| Windows expanded (English) | Windows compact (English) |
| --- | --- |
| ![Windows expanded, English, dark](screenshots/windows-en-expanded-dark.png) | ![Windows compact, English, dark](screenshots/windows-en-compact-dark.png) |
| ![Windows expanded, English, light](screenshots/windows-en-expanded-light.png) | ![Windows compact, English, light](screenshots/windows-en-compact-light.png) |

Названия задач и действия приведены для примера. Изображения Windows получены из WPF-превью приложения.

Task titles and activities are examples. The Windows images are WPF previews of the app.

### macOS 0.3.21

#### Приложение, запущенное из DMG / App running from DMG

| Система и язык / System and language | Светлая / Light | Тёмная / Dark |
| --- | --- | --- |
| macOS 15 · Русский | ![macOS 15, русский, светлая тема](evidence/macos-0.3.21-e0a5d08c/running-app-window-0.3.21-ru-light.png) | ![macOS 15, русский, тёмная тема](evidence/macos-0.3.21-e0a5d08c/running-app-window-0.3.21-ru-dark.png) |
| macOS 15 · English | ![macOS 15, English, light](evidence/macos-0.3.21-e0a5d08c/running-app-window-0.3.21-en-light.png) | ![macOS 15, English, dark](evidence/macos-0.3.21-e0a5d08c/running-app-window-0.3.21-en-dark.png) |
| macOS 26 · Русский | ![macOS 26, русский, светлая тема](evidence/macos-0.3.21-e0a5d08c-macos26/running-app-window-0.3.21-ru-light.png) | ![macOS 26, русский, тёмная тема](evidence/macos-0.3.21-e0a5d08c-macos26/running-app-window-0.3.21-ru-dark.png) |
| macOS 26 · English | ![macOS 26, English, light](evidence/macos-0.3.21-e0a5d08c-macos26/running-app-window-0.3.21-en-light.png) | ![macOS 26, English, dark](evidence/macos-0.3.21-e0a5d08c-macos26/running-app-window-0.3.21-en-dark.png) |

Снимки приложения, запущенного непосредственно из смонтированного DMG на GitHub-hosted macOS 15 и 26. Задачи и действия приведены для примера.

Captures of the app running directly from the mounted DMG on GitHub-hosted macOS 15 and 26. Task titles and activities are examples.

#### Окна XCTest / XCTest windows

| Развёрнуто / Expanded | Компактно с планом / Compact with plan | Компактно без плана / Compact without plan |
| --- | --- | --- |
| ![macOS native expanded, dark](screenshots/macos-native-expanded-dark.png) | ![macOS native compact with plan, dark](screenshots/macos-native-compact-plan-dark.png) | ![macOS native compact without plan, dark](screenshots/macos-native-compact-no-plan-dark.png) |
| ![macOS native expanded, light](screenshots/macos-native-expanded-light.png) | ![macOS native compact with plan, light](screenshots/macos-native-compact-plan-light.png) | ![macOS native compact without plan, light](screenshots/macos-native-compact-no-plan-light.png) |

| Две задачи / Two tasks | Этап и агенты / Step and agents | Четыре задачи / Four tasks |
| --- | --- | --- |
| ![macOS compact, two tasks, dark](screenshots/macos-native-compact-two-dark.png) | ![macOS compact, agents, dark](screenshots/macos-native-compact-agents-dark.png) | ![macOS compact, four tasks, dark](screenshots/macos-native-compact-four-dark.png) |
| ![macOS compact, two tasks, light](screenshots/macos-native-compact-two-light.png) | ![macOS compact, agents, light](screenshots/macos-native-compact-agents-light.png) | ![macOS compact, four tasks, light](screenshots/macos-native-compact-four-light.png) |

| Возможная петля: развёрнуто / Possible loop: expanded | Возможная петля: компактно / Possible loop: compact |
| --- | --- |
| ![macOS possible loop, expanded, dark](screenshots/macos-native-expanded-loop-dark.png) | ![macOS possible loop, compact, dark](screenshots/macos-native-compact-loop-dark.png) |
| ![macOS possible loop, expanded, light](screenshots/macos-native-expanded-loop-light.png) | ![macOS possible loop, compact, light](screenshots/macos-native-compact-loop-light.png) |

| Источник недоступен: развёрнуто / Source unavailable: expanded | Источник недоступен: компактно / Source unavailable: compact |
| --- | --- |
| ![macOS source warning, expanded, dark](screenshots/macos-native-expanded-source-dark.png) | ![macOS source warning, compact, dark](screenshots/macos-native-compact-source-dark.png) |
| ![macOS source warning, expanded, light](screenshots/macos-native-expanded-source-light.png) | ![macOS source warning, compact, light](screenshots/macos-native-compact-source-light.png) |

| Настройки: начало / Settings: top | Настройки: журнал / Settings: journal |
| --- | --- |
| ![macOS native settings top, dark](screenshots/macos-native-settings-top-dark.png) | ![macOS native settings journal, dark](screenshots/macos-native-settings-journal-dark.png) |
| ![macOS native settings top, light](screenshots/macos-native-settings-top-light.png) | ![macOS native settings journal, light](screenshots/macos-native-settings-journal-light.png) |

macOS 26: снимки окон XCTest, созданных из компонентов приложения. Это не снимки установленного приложения. Задачи и профили показаны для примера.

macOS 26: captures of XCTest windows created from app components, not screenshots of the installed application. Tasks and profiles are examples.

#### Превью интерфейса / Interface previews

| Развёрнуто / Expanded | Компактно / Compact | Claude Code компактно / Compact Claude Code |
| --- | --- | --- |
| ![macOS preview expanded, dark](screenshots/macos-expanded-dark.png) | ![macOS preview compact, dark](screenshots/macos-compact-dark.png) | ![macOS preview compact Claude Code, dark](screenshots/macos-compact-claude-dark.png) |
| ![macOS preview expanded, light](screenshots/macos-expanded-light.png) | ![macOS preview compact, light](screenshots/macos-compact-light.png) | ![macOS preview compact Claude Code, light](screenshots/macos-compact-claude-light.png) |

| Помощники / Assistants | Помощники компактно / Compact assistants |
| --- | --- |
| ![macOS preview assistants, dark](screenshots/macos-agents-dark.png) | ![macOS preview compact assistants, dark](screenshots/macos-compact-agents-dark.png) |
| ![macOS preview assistants, light](screenshots/macos-agents-light.png) | ![macOS preview compact assistants, light](screenshots/macos-compact-agents-light.png) |

| macOS expanded (English) | macOS compact (English) |
| --- | --- |
| ![macOS preview expanded, English, dark](screenshots/macos-en-expanded-dark.png) | ![macOS preview compact, English, dark](screenshots/macos-en-compact-dark.png) |
| ![macOS preview expanded, English, light](screenshots/macos-en-expanded-light.png) | ![macOS preview compact, English, light](screenshots/macos-en-compact-light.png) |

Превью SwiftUI на macOS 15 с примерными задачами; системное оформление окна может отличаться.

SwiftUI previews on macOS 15 use example tasks; the system window appearance may differ.

### macOS 0.3.20

#### Окно приложения из DMG / App window from DMG

| macOS 15 · светлая | macOS 15 · тёмная |
| --- | --- |
| ![macOS 15, окно приложения, светлая тема](evidence/macos-0.3.20-84ca97bf/running-app-window-0.3.20-ru-light.png) | ![macOS 15, окно приложения, тёмная тема](evidence/macos-0.3.20-84ca97bf/running-app-window-0.3.20-ru-dark.png) |

| macOS 26 · light | macOS 26 · dark |
| --- | --- |
| ![macOS 26 app window, light](evidence/macos-0.3.20-84ca97bf-macos26/running-app-window-0.3.20-en-light.png) | ![macOS 26 app window, dark](evidence/macos-0.3.20-84ca97bf-macos26/running-app-window-0.3.20-en-dark.png) |

Снимки запущенного приложения из DMG на серверах macOS 15 и 26. Задачи и действия приведены для примера.

Captures of the app running from the DMG on macOS 15 and 26 hosted runners. Task titles and activities are examples.

[Прокрутка списка помощников в приложении / Scrolling assistants in the app](evidence/macos-0.3.20-84ca97bf-agent-probe/agents-bottom-0.3.20-ru-light.png)

AI Task Monitor is an independent project and is not affiliated with or endorsed by OpenAI or Anthropic.
AI Task Monitor — независимый проект, не связанный с OpenAI или Anthropic и не поддерживаемый ими.
