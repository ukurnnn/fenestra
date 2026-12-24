-- Optional Fenestra integration for Hyprland's Lua configuration (tested with 0.57.2).
-- Copy this file next to hyprland.lua and add: require("fenestra")
-- Pick unused bindings; omit this startup handler if a service already starts qs.
-- These commands select the default Quickshell configuration. For a custom
-- install use the same 'qs -p /path/to/shell.qml' for startup AND every IPC call.

hl.on("hyprland.start", function()
    hl.exec_cmd("qs")
end)

hl.bind("SUPER + SPACE",         hl.dsp.exec_cmd("qs ipc call launcher toggle"))
hl.bind("SUPER + A",             hl.dsp.exec_cmd("qs ipc call controlcenter toggle"))
hl.bind("SUPER + TAB",           hl.dsp.exec_cmd("qs ipc call workspaceoverview toggle"))
hl.bind("SUPER + SHIFT + V",     hl.dsp.exec_cmd("qs ipc call clipboard toggle"))
hl.bind("SUPER + SHIFT + PRINT", hl.dsp.exec_cmd("qs ipc call screenshot captureArea"))

-- Opt in after testing the native picker; remove any old SUPER+W binding first.
-- hl.bind("SUPER + W", hl.dsp.exec_cmd("qs ipc call wallpaper toggle"))

-- Fenestra animates its own OSD. Do not animate its whole surface a second time.
-- This rule does not match the bar, lock screen or other Quickshell components.
hl.layer_rule({
    name = "fenestra-osd-animation",
    match = { namespace = "^quickshell-osd$" },
    no_anim = true,
})
