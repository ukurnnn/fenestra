pragma Singleton
import Quickshell

// Share the clock ticks across outputs. Minute-only faces need no seconds
// updates even when a neighbouring bar shows seconds.
Scope {
    readonly property SystemClock minutes: SystemClock { precision: SystemClock.Minutes }
    readonly property SystemClock seconds: SystemClock {
        precision: SystemClock.Seconds
        enabled: MonitorLayouts.screens.some(screen => {
            const clock = MonitorLayouts.settings(screen, "clock")
            const bar = MonitorLayouts.settings(screen, "bar")
            return (clock.enabled && clock.showSeconds)
                || (bar.enabled && bar.showSeconds && !["left", "right"].includes(bar.position) && !bar.hiddenModules.includes("clock"))
        })
    }
}
