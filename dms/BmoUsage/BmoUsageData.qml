// Reads the usage cache written by `bmo-usage`, Claude Code's status line.
//
// Deliberately has no fetch script, no Process and no network permission: the
// numbers are handed to the status line by Claude Code itself, so nothing here
// needs to read ~/.claude/.credentials.json or call an API.
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    // --- outputs ---
    property var fiveHour: null          // {used_percentage:int, resets_at:int} or null
    property var sevenDay: null
    property int capturedAt: 0
    property bool cacheMissing: true
    property bool hasData: fiveHour !== null || sevenDay !== null
    property int now: Math.floor(Date.now() / 1000)   // ticks every second

    readonly property string cachePath:
        Quickshell.env("BMO_USAGE_CACHE")
        || ((Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache"))
            + "/bmo/usage.json")

    // A cached percentage only describes the window it was captured in. Once
    // `resets_at` has passed, that window is gone and the budget is full again —
    // so a stale cache reads as 0%, not as a wrong number. This is what makes it
    // acceptable that the cache only updates while a Claude session runs.
    function expired(limit) {
        return !!(limit && limit.resets_at && root.now >= limit.resets_at)
    }

    function percent(limit) {
        if (!limit) return -1
        return expired(limit) ? 0 : (limit.used_percentage || 0)
    }

    // Human countdown to a reset epoch: "4h 12m", "3d 1h", "now".
    function countdown(resetAt) {
        if (!resetAt) return "?"
        let s = resetAt - root.now
        if (s <= 0) return "now"
        const d = Math.floor(s / 86400)
        const h = Math.floor((s % 86400) / 3600)
        const m = Math.floor((s % 3600) / 60)
        if (d > 0) return d + "d " + h + "h"
        if (h > 0) return h + "h " + m + "m"
        return Math.max(1, m) + "m"
    }

    function minutesOld() {
        return capturedAt ? Math.floor((root.now - capturedAt) / 60) : -1
    }

    // "updated 3m ago", or a nudge when nothing has ever written the cache.
    function freshness() {
        if (cacheMissing) return "no data yet — start a Claude session"
        const m = minutesOld()
        if (m < 0) return "unknown age"
        if (m < 1) return "updated just now"
        if (m < 60) return "updated " + m + "m ago"
        const h = Math.floor(m / 60)
        return "updated " + h + "h ago"
    }

    FileView {
        id: cacheFile
        path: root.cachePath
        watchChanges: true

        // watchChanges only *reports* a change; it does not re-read the file.
        // Without this the widget shows whatever it loaded at startup forever —
        // measured, with the cache sitting at a different value for seconds
        // while the bar kept displaying the old one.
        onFileChanged: reload()

        onLoaded: {
            try {
                const o = JSON.parse(cacheFile.text())
                root.fiveHour = o.five_hour || null
                root.sevenDay = o.seven_day || null
                root.capturedAt = o.captured_at || 0
                root.cacheMissing = false
            } catch (e) {
                // A half-written file is possible in principle; the writer uses
                // write-then-rename, so just wait for the next change.
                root.cacheMissing = (root.capturedAt === 0)
            }
        }
        onLoadFailed: root.cacheMissing = true
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.now = Math.floor(Date.now() / 1000)
    }
}
