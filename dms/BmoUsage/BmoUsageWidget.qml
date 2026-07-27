// Claude Code's usage limits as BMO's face in the DankBar.
//
// The face is the point: the shape tells you where you stand before you read
// the number. Colour carries the same signal for anyone who reads that first.
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.Widgets
import qs.Modules.Plugins

PluginComponent {
    id: root
    pluginId: "bmoUsage"

    readonly property int warnPct: 70
    readonly property int critPct: 90

    // Settings.
    readonly property bool showPercent: pluginData.showPercent !== false
    readonly property bool showCountdown: pluginData.showCountdown !== false
    readonly property string track: pluginData.track || "five_hour"   // five_hour | seven_day

    BmoUsageData { id: data }

    // Inline Components cannot resolve a child id, so everything the pill and
    // popout need is re-exposed on root.
    readonly property bool hasData: data.hasData
    readonly property bool cacheMissing: data.cacheMissing
    readonly property int tick: data.now

    readonly property var primaryLimit: track === "seven_day" ? data.sevenDay : data.fiveHour
    readonly property int primaryPct: data.percent(primaryLimit)

    function countdown(resetAt) { return data.countdown(resetAt) }
    function percent(limit) { return data.percent(limit) }
    function freshness() { return data.freshness() }

    function faceFor(pct) {
        if (pct < 0) return "[- ᴗ -]"        // asleep: nothing cached yet
        if (pct < 50) return "[> ω <]"
        if (pct < 70) return "[o ‿ o]"
        if (pct < 90) return "[◉ ꞈ ◉]"
        return "[X ꞈ X]"
    }

    function colourFor(pct) {
        if (pct < 0) return Theme.surfaceTextMedium
        if (pct >= critPct) return Theme.error
        if (pct >= warnPct) return Theme.warning
        return Theme.primary
    }

    horizontalBarPill: Component {
        StyledRect {
            implicitWidth: row.implicitWidth + Theme.spacingM * 2
            height: parent.widgetThickness
            radius: Theme.cornerRadius
            color: Theme.surfaceContainerHigh

            RowLayout {
                id: row
                anchors.centerIn: parent
                spacing: Theme.spacingS

                StyledText {
                    text: root.faceFor(root.primaryPct)
                    color: root.colourFor(root.primaryPct)
                    font.family: Theme.monoFontFamily
                }
                StyledText {
                    visible: root.showPercent && root.primaryPct >= 0
                    text: root.primaryPct + "%"
                    color: root.colourFor(root.primaryPct)
                }
                StyledText {
                    visible: root.showCountdown && root.primaryLimit && root.primaryPct >= 0
                    text: root.countdown(root.primaryLimit ? root.primaryLimit.resets_at : 0)
                    color: Theme.surfaceTextMedium
                }
            }
        }
    }

    verticalBarPill: Component {
        ColumnLayout {
            spacing: Theme.spacingXS
            StyledText {
                text: root.faceFor(root.primaryPct)
                color: root.colourFor(root.primaryPct)
                font.family: Theme.monoFontFamily
            }
            StyledText {
                visible: root.showPercent && root.primaryPct >= 0
                text: root.primaryPct + "%"
                color: root.colourFor(root.primaryPct)
            }
        }
    }

    popoutWidth: 320
    popoutHeight: 200
    popoutContent: Component {
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Theme.spacingL
            spacing: Theme.spacingM

            StyledText {
                text: root.faceFor(root.primaryPct) + "  BMO"
                font.family: Theme.monoFontFamily
                font.pixelSize: Theme.fontSizeLarge
                color: root.colourFor(root.primaryPct)
            }

            Repeater {
                model: [
                    {label: "5 hours", limit: root.primaryLimitFor("five_hour")},
                    {label: "7 days",  limit: root.primaryLimitFor("seven_day")}
                ]
                delegate: RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.spacingM
                    visible: modelData.limit !== null

                    StyledText {
                        text: modelData.label
                        color: Theme.surfaceTextMedium
                        Layout.preferredWidth: 60
                    }
                    StyledText {
                        text: root.percent(modelData.limit) + "%"
                        color: root.colourFor(root.percent(modelData.limit))
                        Layout.preferredWidth: 44
                    }
                    StyledText {
                        text: "resets in " + root.countdown(modelData.limit ? modelData.limit.resets_at : 0)
                        color: Theme.surfaceTextMedium
                        Layout.fillWidth: true
                    }
                }
            }

            Item { Layout.fillHeight: true }

            StyledText {
                text: root.freshness()
                color: Theme.surfaceTextMedium
                font.pixelSize: Theme.fontSizeSmall
            }
        }
    }

    // Exposed for the popout's model, which cannot reach `data` directly.
    function primaryLimitFor(which) {
        return which === "seven_day" ? data.sevenDay : data.fiveHour
    }
}
