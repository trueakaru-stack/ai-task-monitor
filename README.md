# AI Task Monitor

[Русский](#русский) · [English](#english)

## Русский

AI Task Monitor — бесплатное приложение для Windows 11 и macOS, которое помогает следить за локальными задачами Codex и Claude Code в одном окне.

- Показывает доступные задачи и сведения о действиях; неподтверждённый статус отмечает отдельно.
- Объединяет помощников Codex в карточке родительской задачи, когда связь подтверждена. Список помощников и их доступных действий можно раскрыть; неподтверждённое состояние помечается. Такой помощник может оставаться в счётчике после завершения, если источник не передал подтверждение.
- Если агент опубликовал план, отображает его этапы и долю выполненных этапов. Одновременно в карточке видно до пяти этапов; остальные можно прокрутить.
- Без плана показывает доступную активность; процент не выводится, если данных для оценки недостаточно. Приблизительная оценка помечается знаком `≈`.
- Компактное окно можно держать поверх других окон и переключать задачи; настройки доступны в развёрнутом режиме. В macOS окно становится активным при наведении.
- Локальный диагностический журнал и предупреждение о возможном цикле помогают следить за работой. Предупреждение приблизительное и не останавливает задачу.

### Установка

**Предупреждение для Windows 0.2.13:** на одном компьютере Microsoft Defender обнаружил `Trojan:Win32/Wacatac.B!ml` при загрузке установщика этого релиза. Причина и безопасность файла выясняются. До окончания проверки не запускайте этот установщик и не отключайте защиту.

Сборки для Windows и macOS доступны в [Releases](https://github.com/trueakaru-stack/ai-task-monitor/releases); перед установкой проверьте прилагаемую контрольную сумму SHA-256.

Установщик Windows не подписан доверенным сертификатом, поэтому SmartScreen может показать предупреждение. Сборка macOS подписана ad hoc и не нотарифицирована Apple; Gatekeeper может предупредить или заблокировать запуск.

Исходники Windows находятся в ветке `windows`, macOS — в ветке `macos`. Состояние отдельных веток и опубликованных сборок может различаться.

### Конфиденциальность и обратная связь

Данные задач обрабатываются локально. Приложение проверяет обновления через GitHub; GitHub получает IP-адрес, но не содержимое задач. Подробности: [Windows](https://github.com/trueakaru-stack/ai-task-monitor/blob/windows/PRIVACY.md) · [macOS](https://github.com/trueakaru-stack/ai-task-monitor/blob/macos/PRIVACY.md). Отзывы и предложения: truea.k.a.ru@gmail.com.

### Лицензия

Исходный код доступен по [лицензии проекта](LICENSE): бесплатное использование, включая внутреннюю работу организаций, разрешено; монетизация продуктов, содержащих код, ограничена. При первом использовании или изменении кода требуется уведомление правообладателя. Для простого запуска приложения уведомление не нужно. Это не лицензия open source, одобренная OSI.

## English

AI Task Monitor is a free Windows 11 and macOS app for following local Codex and Claude Code tasks in one window.

- Shows available tasks and activity, marking unconfirmed status separately.
- Groups Codex assistants under their parent task when the relationship is confirmed. Their list and available activity can be expanded, with unconfirmed status marked. An unconfirmed assistant may remain in the count after finishing if the source does not provide confirmation.
- When an agent publishes a plan, shows its steps and the share of completed steps. Up to five steps are visible per card; the rest can be scrolled.
- Without a plan, shows available activity and omits the percentage when there is not enough information to estimate it. Estimated values use `≈`.
- A compact window can stay above other windows and switch between tasks; settings are available in the expanded view. On macOS, hovering over the window activates it.
- A local diagnostic journal and a possible-loop warning help monitor activity. The warning is heuristic and does not stop a task.

### Installation

**Windows 0.2.13 warning:** on one computer Microsoft Defender detected `Trojan:Win32/Wacatac.B!ml` when downloading this release's installer. The cause and safety of the file are under investigation. Until the investigation is complete, do not run this installer or disable protection.

Windows and macOS packages are available in [Releases](https://github.com/trueakaru-stack/ai-task-monitor/releases); verify the accompanying SHA-256 checksum before installation.

The Windows installer does not have a trusted code signature, so SmartScreen may display a warning. The macOS build is ad-hoc signed and not notarized by Apple; Gatekeeper may warn or block it.

Windows source is in the `windows` branch and macOS source is in `macos`. Branch contents and published packages may differ.

### Privacy and feedback

Task data is processed locally. The app checks GitHub for updates; GitHub receives the IP address, but not task contents. Details: [Windows](https://github.com/trueakaru-stack/ai-task-monitor/blob/windows/PRIVACY.md) · [macOS](https://github.com/trueakaru-stack/ai-task-monitor/blob/macos/PRIVACY.md). Feedback: truea.k.a.ru@gmail.com.

### License

The [project license](LICENSE) allows free use, including internal business use, but restricts monetization of products containing the code. Users must notify the copyright holder when first using or modifying the code; no notice is required just to run the app. This is not an OSI-approved open-source license.

## Скриншоты / Screenshots

### Windows 0.2.13

| Развёрнуто / Expanded | Компактно / Compact | Настройки / Settings |
| --- | --- | --- |
| ![Windows expanded, dark](screenshots/expanded-dark.png) | ![Windows compact, dark](screenshots/compact-dark.png) | ![Windows settings, dark](screenshots/settings-dark.png) |
| ![Windows expanded, light](screenshots/expanded-light.png) | ![Windows compact, light](screenshots/compact-light.png) | ![Windows settings, light](screenshots/settings-light.png) |

| Помощники / Assistants | Помощники компактно / Compact assistants | Claude Code компактно / Compact Claude Code |
| --- | --- | --- |
| ![Windows assistants, dark](screenshots/windows-agents-dark.png) | ![Windows compact assistants, dark](screenshots/windows-compact-agents-dark.png) | ![Windows compact Claude Code, dark](screenshots/windows-compact-claude-dark.png) |
| ![Windows assistants, light](screenshots/windows-agents-light.png) | ![Windows compact assistants, light](screenshots/windows-compact-agents-light.png) | ![Windows compact Claude Code, light](screenshots/windows-compact-claude-light.png) |

### macOS 0.3.13

| Развёрнуто / Expanded | Компактно / Compact | Настройки / Settings |
| --- | --- | --- |
| ![macOS expanded, dark](screenshots/macos-expanded-dark.png) | ![macOS compact, dark](screenshots/macos-compact-dark.png) | ![macOS settings, dark](screenshots/macos-settings-dark.png) |
| ![macOS expanded, light](screenshots/macos-expanded-light.png) | ![macOS compact, light](screenshots/macos-compact-light.png) | ![macOS settings, light](screenshots/macos-settings-light.png) |

| Помощники / Assistants | Помощники компактно / Compact assistants | Claude Code компактно / Compact Claude Code |
| --- | --- | --- |
| ![macOS assistants, dark](screenshots/macos-agents-dark.png) | ![macOS compact assistants, dark](screenshots/macos-compact-agents-dark.png) | ![macOS compact Claude Code, dark](screenshots/macos-compact-claude-dark.png) |
| ![macOS assistants, light](screenshots/macos-agents-light.png) | ![macOS compact assistants, light](screenshots/macos-compact-agents-light.png) | ![macOS compact Claude Code, light](screenshots/macos-compact-claude-light.png) |

| macOS expanded (English) | macOS compact (English) |
| --- | --- |
| ![macOS expanded, English, dark](screenshots/macos-en-expanded-dark.png) | ![macOS compact, English, dark](screenshots/macos-en-compact-dark.png) |
| ![macOS expanded, English, light](screenshots/macos-en-expanded-light.png) | ![macOS compact, English, light](screenshots/macos-en-compact-light.png) |

Задачи показаны для примера. Снимки macOS — превью интерфейса; системное оформление окна может отличаться.

The tasks shown are examples. The macOS images are interface previews; the system window appearance may differ.

AI Task Monitor is an independent project and is not affiliated with or endorsed by OpenAI or Anthropic.
AI Task Monitor — независимый проект, не связанный с OpenAI или Anthropic и не поддерживаемый ими.
