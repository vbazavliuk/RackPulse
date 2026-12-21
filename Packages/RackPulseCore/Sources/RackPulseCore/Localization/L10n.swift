import Foundation

public enum AppLanguage: String, Codable, CaseIterable, Identifiable, Sendable {
    case en
    case ru
    case uk
    case de

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .en: return "English"
        case .ru: return "Русский"
        case .uk: return "Українська"
        case .de: return "Deutsch"
        }
    }
}

public enum L10nKey: String, Sendable {
    case refresh, reboot, shutdown, cancel, confirmAction
    case settings, language, refreshInterval, everyMinutes
    case widgetButtons, showRefresh, showReboot, showShutdown
    case widgetStyle, styleBars, styleGauges, styleSparklines
    case widgetMetrics, telemetry, historyCharts, disksAndHealth, systemInfo
    case cpu, ram, disk, temp, loadAvg, network, uptime, latency, swap, cores, kernel, os
    case online, offline, addServer, noServers, addServerInApp
    case powerSafety, powerPolicy, connection, generatePairingURI
    case manualSetup, qrPairing, discoverNetwork, done, save
    case menuBarSection, showMenuBar, openApp, quitApp
    case setAsPrimary, primaryServer, deleteServer
    case selectServer, widgetDisk, allDisks, launchAtLogin
    case pingTest, showPing, widgetPreview, netOK, netDown, compactButtons
    case styleNumbers, widgetPresets, newPreset, apply, presetName
    case pingDisplayMode, pingInternetOnly, pingServerOnly, pingBoth
    case widgetTheme, themeObsidian, themeApple, themeOLED, themeAmber
    case unitsSection, tempUnit, netUnit, menuBarDisplay, mbIconOnly, mbCPU, mbCPUTemp, mbNet
    case alertsSection, enableAlerts, warnThreshold, critThreshold, tempThreshold
    case wakeOnLAN, wakeServer, macAddress, backupSection, exportBackup, importBackup
}

public enum L10n {
    public static func t(_ key: L10nKey, lang: AppLanguage) -> String {
        switch lang {
        case .en: return en[key] ?? key.rawValue
        case .ru: return ru[key] ?? en[key] ?? key.rawValue
        case .uk: return uk[key] ?? en[key] ?? key.rawValue
        case .de: return de[key] ?? en[key] ?? key.rawValue
        }
    }

    public static func confirm(_ action: PowerAction, lang: AppLanguage) -> String {
        let act = action == .reboot ? t(.reboot, lang: lang) : t(.shutdown, lang: lang)
        switch lang {
        case .en: return "Confirm \(act)?"
        case .ru: return "\(act)?"
        case .uk: return "\(act)?"
        case .de: return "\(act)?"
        }
    }

    public static func intervalLabel(minutes: Int, lang: AppLanguage) -> String {
        switch lang {
        case .en: return minutes == 60 ? "Every 1 hour" : "Every \(minutes) min"
        case .ru: return minutes == 60 ? "Каждый 1 час" : "Каждые \(minutes) мин"
        case .uk: return minutes == 60 ? "Щогодини" : "Кожні \(minutes) хв"
        case .de: return minutes == 60 ? "Jede Stunde" : "Alle \(minutes) Min."
        }
    }

    private static let en: [L10nKey: String] = [
        .refresh: "Refresh", .reboot: "Reboot", .shutdown: "Shutdown", .cancel: "Cancel",
        .confirmAction: "Confirm", .settings: "Settings", .language: "Language",
        .refreshInterval: "Auto-Refresh Interval", .everyMinutes: "min",
        .widgetButtons: "Widget Buttons", .showRefresh: "Show Refresh Button",
        .showReboot: "Show Reboot Button", .showShutdown: "Show Shutdown Button",
        .widgetStyle: "Widget Graphic Style", .styleBars: "Progress Bars",
        .styleGauges: "Circular Rings", .styleSparklines: "Mini Sparklines",
        .widgetMetrics: "Visible Widget Metrics", .telemetry: "Live Telemetry",
        .historyCharts: "History & Load Graphs", .disksAndHealth: "Disks & Health",
        .systemInfo: "System Info", .cpu: "CPU", .ram: "RAM", .disk: "Disk",
        .temp: "Temperature", .loadAvg: "Load Avg", .network: "Network",
        .uptime: "Uptime", .latency: "Ping", .swap: "Swap", .cores: "Cores",
        .kernel: "Kernel", .os: "OS", .online: "online", .offline: "Offline",
        .addServer: "Add Server", .noServers: "No Servers Yet",
        .addServerInApp: "Add a server in RackPulse", .powerSafety: "Widget Power Safety",
        .powerPolicy: "Power Policy", .connection: "Connection & Transfer",
        .generatePairingURI: "Generate Pairing URI", .manualSetup: "Manual Setup",
        .qrPairing: "QR Code / URI", .discoverNetwork: "Discover (LAN / Tailscale)",
        .done: "Done", .save: "Save",
        .menuBarSection: "macOS Menu Bar", .showMenuBar: "Show in Menu Bar",
        .openApp: "Open RackPulse", .quitApp: "Quit",
        .setAsPrimary: "Set as Primary Server", .primaryServer: "Primary Server", .deleteServer: "Delete Server",
        .selectServer: "Select Server", .widgetDisk: "Disk in Widget", .allDisks: "All Disks (Total)",
        .launchAtLogin: "Launch at Login",
        .pingTest: "Ping", .showPing: "Show Ping / Net Test Button",
        .widgetPreview: "Widget Preview", .netOK: "Net OK", .netDown: "No Net",
        .compactButtons: "Compact Corner Buttons",
        .styleNumbers: "Numbers", .widgetPresets: "Widget Presets",
        .newPreset: "New Preset", .apply: "Apply", .presetName: "Preset Name",
        .pingDisplayMode: "Ping Display", .pingInternetOnly: "Internet Ping Only",
        .pingServerOnly: "Server Ping Only", .pingBoth: "Both (Server / Internet)",
        .widgetTheme: "Widget Theme", .themeObsidian: "Obsidian Emerald", .themeApple: "Apple Native",
        .themeOLED: "OLED Black", .themeAmber: "Amber Terminal",
        .unitsSection: "Units & Formatting", .tempUnit: "Temperature Unit", .netUnit: "Network Unit",
        .menuBarDisplay: "Menu Bar Display", .mbIconOnly: "Icon Only", .mbCPU: "Icon + CPU %",
        .mbCPUTemp: "CPU % + Temp", .mbNet: "Network Speed",
        .alertsSection: "Alerts & Thresholds", .enableAlerts: "macOS Alerts (Offline / High Load)",
        .warnThreshold: "Warning Level", .critThreshold: "Critical Level", .tempThreshold: "Max CPU Temp",
        .wakeOnLAN: "Wake-on-LAN", .wakeServer: "Wake Server", .macAddress: "MAC Address",
        .backupSection: "Backup & Restore", .exportBackup: "Export JSON", .importBackup: "Import JSON"
    ]

    private static let ru: [L10nKey: String] = [
        .refresh: "Обновить", .reboot: "Ребут", .shutdown: "Выключить", .cancel: "Отмена",
        .confirmAction: "Подтвердить", .settings: "Настройки", .language: "Язык",
        .refreshInterval: "Частота обновления", .everyMinutes: "мин",
        .widgetButtons: "Кнопки в виджете", .showRefresh: "Кнопка «Обновить»",
        .showReboot: "Кнопка «Перезагрузка»", .showShutdown: "Кнопка «Выключение»",
        .widgetStyle: "Стиль графики виджета", .styleBars: "Прогресс-бары",
        .styleGauges: "Круговые кольца", .styleSparklines: "Мини-графики",
        .widgetMetrics: "Метрики в виджете", .telemetry: "Текущие показатели",
        .historyCharts: "Графики нагрузки", .disksAndHealth: "Диски и здоровье",
        .systemInfo: "О системе", .cpu: "CPU", .ram: "ОЗУ", .disk: "Диск",
        .temp: "Температура", .loadAvg: "Нагрузка", .network: "Сеть",
        .uptime: "Аптайм", .latency: "Пинг", .swap: "Swap", .cores: "Ядра",
        .kernel: "Ядро", .os: "ОС", .online: "в сети", .offline: "Оффлайн",
        .addServer: "Добавить сервер", .noServers: "Серверов пока нет",
        .addServerInApp: "Добавь сервер в RackPulse", .powerSafety: "Защита питания",
        .powerPolicy: "Режим подтверждения", .connection: "Подключение и перенос",
        .generatePairingURI: "Создать URI для переноса", .manualSetup: "Вручную",
        .qrPairing: "QR-код / URI", .discoverNetwork: "Поиск (LAN / Tailscale)",
        .done: "Готово", .save: "Сохранить",
        .menuBarSection: "Верхнее меню macOS", .showMenuBar: "Показывать в верхнем меню",
        .openApp: "Открыть RackPulse", .quitApp: "Выход",
        .setAsPrimary: "Сделать основным", .primaryServer: "Основной сервер", .deleteServer: "Удалить сервер",
        .selectServer: "Выберите сервер", .widgetDisk: "Диск в виджете", .allDisks: "Все диски (суммарно)",
        .launchAtLogin: "Запускать при старте",
        .pingTest: "Пинг", .showPing: "Кнопка «Пинг / Тест сети»",
        .widgetPreview: "Предпросмотр виджета", .netOK: "Инет OK", .netDown: "Нет инета",
        .compactButtons: "Миниатюрные кнопки в углу",
        .styleNumbers: "Цифры", .widgetPresets: "Пресеты виджетов",
        .newPreset: "Новый пресет", .apply: "Применить", .presetName: "Название пресета",
        .pingDisplayMode: "Отображение пинга", .pingInternetOnly: "Только интернет сервера",
        .pingServerOnly: "Только до сервера", .pingBoth: "Оба (Сервер / Интернет)",
        .widgetTheme: "Тема виджета", .themeObsidian: "Обсидиан Изумруд", .themeApple: "Apple Нативная",
        .themeOLED: "OLED Чёрная", .themeAmber: "Терминал Янтарь",
        .unitsSection: "Единицы измерения", .tempUnit: "Температура", .netUnit: "Скорость сети",
        .menuBarDisplay: "Текст в верхнем меню", .mbIconOnly: "Только иконка", .mbCPU: "Иконка + CPU %",
        .mbCPUTemp: "CPU % + Темп.", .mbNet: "Скорость сети",
        .alertsSection: "Уведомления и пороги", .enableAlerts: "Уведомления macOS (Offline / нагрузка)",
        .warnThreshold: "Порог жёлтого", .critThreshold: "Порог красного", .tempThreshold: "Макс. темп. CPU",
        .wakeOnLAN: "Wake-on-LAN", .wakeServer: "Включить сервер", .macAddress: "MAC-адрес",
        .backupSection: "Резервная копия", .exportBackup: "Экспорт JSON", .importBackup: "Импорт JSON"
    ]

    private static let uk: [L10nKey: String] = [
        .refresh: "Оновити", .reboot: "Ребут", .shutdown: "Вимкнути", .cancel: "Скасувати",
        .confirmAction: "Підтвердити", .settings: "Налаштування", .language: "Мова",
        .refreshInterval: "Частота оновлення", .everyMinutes: "хв",
        .widgetButtons: "Кнопки у віджеті", .showRefresh: "Кнопка «Оновити»",
        .showReboot: "Кнопка «Перезавантажити»", .showShutdown: "Кнопка «Вимкнути»",
        .widgetStyle: "Стиль графіки віджета", .styleBars: "Прогрес-бари",
        .styleGauges: "Кругові кільця", .styleSparklines: "Міні-графіки",
        .widgetMetrics: "Метрики у віджеті", .telemetry: "Поточні показники",
        .historyCharts: "Графіки навантаження", .disksAndHealth: "Диски та здоров'я",
        .systemInfo: "Про систему", .cpu: "CPU", .ram: "ОЗП", .disk: "Диск",
        .temp: "Температура", .loadAvg: "Навантаження", .network: "Мережа",
        .uptime: "Аптайм", .latency: "Пінг", .swap: "Swap", .cores: "Ядра",
        .kernel: "Ядро", .os: "ОС", .online: "в мережі", .offline: "Офлайн",
        .addServer: "Додати сервер", .noServers: "Серверів ще немає",
        .addServerInApp: "Додай сервер у RackPulse", .powerSafety: "Захист живлення",
        .powerPolicy: "Режим підтвердження", .connection: "Підключення та перенос",
        .generatePairingURI: "Створити URI переносу", .manualSetup: "Вручну",
        .qrPairing: "QR-код / URI", .discoverNetwork: "Пошук (LAN / Tailscale)",
        .done: "Готово", .save: "Зберегти",
        .menuBarSection: "Верхнє меню macOS", .showMenuBar: "Показувати у верхньому меню",
        .openApp: "Відкрити RackPulse", .quitApp: "Вийти",
        .setAsPrimary: "Зробити основним", .primaryServer: "Основний сервер", .deleteServer: "Видалити сервер",
        .selectServer: "Оберіть сервер", .widgetDisk: "Диск у віджеті", .allDisks: "Усі диски (сумарно)",
        .launchAtLogin: "Запускати при старті",
        .pingTest: "Пінг", .showPing: "Кнопка «Пінг / Тест мережі»",
        .widgetPreview: "Попередній перегляд", .netOK: "Інет OK", .netDown: "Немає інету",
        .compactButtons: "Мініатюрні кнопки в кутку",
        .styleNumbers: "Цифри", .widgetPresets: "Пресети віджетів",
        .newPreset: "Новий пресет", .apply: "Застосувати", .presetName: "Назва пресета",
        .pingDisplayMode: "Відображення пінгу", .pingInternetOnly: "Лише інтернет сервера",
        .pingServerOnly: "Лише до сервера", .pingBoth: "Обидва (Сервер / Інтернет)",
        .widgetTheme: "Тема віджета", .themeObsidian: "Обсидіан Смарагд", .themeApple: "Apple Нативна",
        .themeOLED: "OLED Чорна", .themeAmber: "Термінал Бурштин",
        .unitsSection: "Одиниці виміру", .tempUnit: "Температура", .netUnit: "Швидкість мережі",
        .menuBarDisplay: "Текст у верхньому меню", .mbIconOnly: "Лише іконка", .mbCPU: "Іконка + CPU %",
        .mbCPUTemp: "CPU % + Темп.", .mbNet: "Швидкість мережі",
        .alertsSection: "Сповіщення та пороги", .enableAlerts: "Сповіщення macOS (Офлайн / навантаження)",
        .warnThreshold: "Поріг жовтого", .critThreshold: "Поріг червоного", .tempThreshold: "Макс. темп. CPU",
        .wakeOnLAN: "Wake-on-LAN", .wakeServer: "Увімкнути сервер", .macAddress: "MAC-адреса",
        .backupSection: "Резервна копія", .exportBackup: "Експорт JSON", .importBackup: "Імпорт JSON"
    ]

    private static let de: [L10nKey: String] = [
        .refresh: "Aktualisieren", .reboot: "Neustart", .shutdown: "Herunterfahren", .cancel: "Abbrechen",
        .confirmAction: "Bestätigen", .settings: "Einstellungen", .language: "Sprache",
        .refreshInterval: "Aktualisierungsintervall", .everyMinutes: "Min.",
        .widgetButtons: "Widget-Schaltflächen", .showRefresh: "Aktualisieren anzeigen",
        .showReboot: "Neustart anzeigen", .showShutdown: "Herunterfahren anzeigen",
        .widgetStyle: "Widget-Grafikstil", .styleBars: "Fortschrittsbalken",
        .styleGauges: "Kreisringe", .styleSparklines: "Mini-Diagramme",
        .widgetMetrics: "Sichtbare Widget-Metriken", .telemetry: "Live-Telemetrie",
        .historyCharts: "Verlaufsdiagramme", .disksAndHealth: "Laufwerke & Zustand",
        .systemInfo: "Systeminfo", .cpu: "CPU", .ram: "RAM", .disk: "Speicher",
        .temp: "Temperatur", .loadAvg: "Auslastung", .network: "Netzwerk",
        .uptime: "Laufzeit", .latency: "Ping", .swap: "Swap", .cores: "Kerne",
        .kernel: "Kernel", .os: "System", .online: "online", .offline: "Offline",
        .addServer: "Server hinzufügen", .noServers: "Keine Server",
        .addServerInApp: "Server in RackPulse hinzufügen", .powerSafety: "Energie-Schutz",
        .powerPolicy: "Bestätigungsmodus", .connection: "Verbindung & Transfer",
        .generatePairingURI: "Pairing-URI erstellen", .manualSetup: "Manuell",
        .qrPairing: "QR-Code / URI", .discoverNetwork: "Suchen (LAN / Tailscale)",
        .done: "Fertig", .save: "Speichern",
        .menuBarSection: "macOS-Menüleiste", .showMenuBar: "In Menüleiste anzeigen",
        .openApp: "RackPulse öffnen", .quitApp: "Beenden",
        .setAsPrimary: "Als Hauptserver festlegen", .primaryServer: "Hauptserver", .deleteServer: "Server entfernen",
        .selectServer: "Server wählen", .widgetDisk: "Laufwerk im Widget", .allDisks: "Alle Laufwerke (Gesamt)",
        .launchAtLogin: "Bei Anmeldung starten",
        .pingTest: "Ping", .showPing: "Ping / Netztest anzeigen",
        .widgetPreview: "Widget-Vorschau", .netOK: "Netz OK", .netDown: "Kein Netz",
        .compactButtons: "Kompakte Eck-Buttons",
        .styleNumbers: "Zahlen", .widgetPresets: "Widget-Presets",
        .newPreset: "Neues Preset", .apply: "Anwenden", .presetName: "Preset-Name",
        .pingDisplayMode: "Ping-Anzeige", .pingInternetOnly: "Nur Internet-Ping",
        .pingServerOnly: "Nur Server-Ping", .pingBoth: "Beide (Server / Internet)",
        .widgetTheme: "Widget-Theme", .themeObsidian: "Obsidian Smaragd", .themeApple: "Apple Nativ",
        .themeOLED: "OLED Schwarz", .themeAmber: "Amber Terminal",
        .unitsSection: "Einheiten", .tempUnit: "Temperatur", .netUnit: "Netzwerk",
        .menuBarDisplay: "Menüleisten-Anzeige", .mbIconOnly: "Nur Symbol", .mbCPU: "Symbol + CPU %",
        .mbCPUTemp: "CPU % + Temp.", .mbNet: "Netzwerktempo",
        .alertsSection: "Warnungen & Schwellen", .enableAlerts: "macOS-Benachrichtigungen",
        .warnThreshold: "Warnschwelle", .critThreshold: "Kritische Schwelle", .tempThreshold: "Max. CPU-Temp.",
        .wakeOnLAN: "Wake-on-LAN", .wakeServer: "Server aufwecken", .macAddress: "MAC-Adresse",
        .backupSection: "Sicherung", .exportBackup: "JSON exportieren", .importBackup: "JSON importieren"
    ]
}
