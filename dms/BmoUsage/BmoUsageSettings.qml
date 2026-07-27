import QtQuick
import qs.Common
import qs.Widgets
import qs.Modules.Plugins

PluginSettings {
    pluginId: "bmoUsage"

    SelectionSetting {
        settingKey: "track"
        label: "Which limit in the bar"
        description: "The popout always shows both"
        options: [
            {label: "5-hour window", value: "five_hour"},
            {label: "7-day window", value: "seven_day"}
        ]
        defaultValue: "five_hour"
    }

    ToggleSetting {
        settingKey: "showPercent"
        label: "Show the percentage"
        description: "BMO's face alone already tells you roughly where you stand"
        defaultValue: true
    }

    ToggleSetting {
        settingKey: "showCountdown"
        label: "Show the reset countdown"
        defaultValue: true
    }
}
