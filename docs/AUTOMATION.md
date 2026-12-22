# Shell scenarios

Open **Control Center → Tools → Automation** or run `qs ipc call controlcenter open automation`. New installs have **no rules** and automation **off**. A rule is a temporary presentation change, not a workflow that runs programs.

## Start with one rule

1. Choose **Add rule**. Select **Focused app** and type the exact app ID (for example `org.example.Presenter`), not the window title. Choose **Do not disturb**.
2. Read **Preview**. It tells you whether the current context matches and whether a higher rule already wins. Editing, previewing and cancelling do not write settings or apply the rule.
3. Save, then select **Enable scenarios**. When the app stays focused, DND activates. Leave it and the scenario's DND ends. Existing manual DND, schedules and focus rules still apply. The usual urgent-notification preference is respected.
4. To change one rule, select its card. Edit or disable it, move it up/down, or remove it with confirmation. **Pause for this session** instantly releases all scenario effects without losing rules; **Disable scenarios** also lasts across restarts.

Triggers are exact, case-sensitive **focused app ID**, **focused workspace name**, **attached output name** or **local time interval**. Time uses 24-hour `HH:MM-HH:MM`; the start is included, the end excluded. Overnight spans such as `22:00-07:00` work. An unknown app/workspace or absent monitor never matches. Matching is event-driven; only time rules or an open preview need minute ticks.

## Precedence and manual changes

The first enabled match wins **per channel**: appearance (Classic, Material UI or Glass), motion (reduce only) and notifications (quiet only). Different channels can be active together. Conditions must settle for 300 ms, so focus changes while searching for a window don't flash the interface. A scenario never turns *on* disabled motion or turns *off* DND from other sources. It never writes the user's style, animation, palette, notification or wallpaper settings.

A manual style, animation or DND selection suppresses that channel's current winning scenario until the settled winner changes or disappears. The chosen underlying preference is saved normally; pausing and overrides are session-only. After restarting or self-updating the shell, enabled rules are evaluated afresh. Theme Studio previews take precedence over a temporary style. To keep a scenario from returning, disable the rule or all scenarios.

## Storage, backup and recovery

The only policy file is `$XDG_CONFIG_HOME/quickshell/automation.json` (normally `~/.config/quickshell/automation.json`). It contains just the opt-in flag and up to 16 ordered rules. It does not record event history, window titles, notifications or sample contexts. Authored application/output/workspace names **are** part of full settings backups; theme-only exports exclude them. Full backup/profile imports restore rules **disabled globally** until the user enables them again. A copy install's ordinary self-update preserves the original preferences file and enabled flag.

Concurrent edits are checked against the version being edited. Malformed files fail closed and are left unchanged. To recover, back up the invalid file and restore a valid settings backup or the shipped `automation.default.json`, then reload. `FENESTRA_NO_AUTOMATION=1` disables the evaluator and policy editing for the process. Rule data cannot launch apps or shell commands, set power modes, install packages, change the compositor, or close/move windows.
