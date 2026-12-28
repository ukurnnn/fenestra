import QtQuick
import Quickshell
import Quickshell.Io
import "../shell"
import "../shell/LauncherModel.js" as Model
import "../shell/LauncherMath.js" as Calc
import "../shell/Clipboard.js" as Clips

ShellRoot {
    id: root
    property int checks: 0
    property string routed: ""
    property int wallpaperOpenRequests: 0
    function check(ok, label) {
        checks += 1
        if (!ok) console.error("LAUNCHER_CHECK_FAILED", label)
    }
    QtObject {
        id: ext
        property var launcherAliases: [{id:"demo/route", title:"Route demo", keywords:["routeword"], page:"colors", extensionName:"Synthetic"}]
        function ensureLoaded() {}
        function pageForAlias(id) { return launcherAliases.some(a => a.id === id) ? "colors" : "" }
    }
    AppLauncher {
        id: app
        extensionService: ext
        settingsPages: [{id:"colors", label:"Colors", section:"Appearance"},
                        {id:"updates", label:"Packages", section:"System"}]
        settingsIndex: [{page:"updates", label:"Package Updates", kw:"pacman"}]
        onSettingsRequested: page => root.routed = page
        onWallpaperRequested: root.wallpaperOpenRequests += 1
    }
    ClipboardMenu { id: menu }

    Timer {
        interval: 200
        running: true
        onTriggered: {
            root.check(Calc.evalMath("-2^2") === -4 && Calc.evalMath("2^-2") === 0.25
                && Calc.evalMath("2^3^2") === 512, "precedence and right associativity")
            root.check(!Number.isFinite(Calc.evalMath("1/0")) && !Number.isFinite(Calc.evalMath("unknown(1)"))
                && !Number.isFinite(Calc.evalMath("(".repeat(80) + "1" + ")".repeat(80))), "bounded arithmetic grammar")
            root.check(app.computeCalc("sin(pi/2)", true).value === "1"
                && app.computeCalc("25% of 80", false).value === "20", "calculator results")
            root.check(app.computeCalc("2 km to m", true).value === "2000", "converter")
            const niri = [{id:9, title:"Meeting notes for Editor", app_id:"org.note", workspace_id:33},
                          {id:6, title:"Project", app_id:"Editor", workspace_id:41, is_focused:true}]
            NiriService.setWindows(niri)
            NiriService.allWorkspaces = [{id:33, idx:3}, {id:41, idx:1, name:"work"}]
            app.opened = true
            app.allApps = [{id:"terminal", name:"Terminal", command:[]}, {id:"writer", name:"Editor", command:[]}]
            app.filterApps("editor")
            root.check(app.displayItems.length === 3 && app.displayItems[0].windowId === 6
                && app.displayItems[1].type === "app" && app.displayItems[2].windowId === 9, "unified relevance")
            app.filterApps("#work")
            root.check(app.displayItems.length === 1 && app.displayItems[0].subtitle.includes("work"), "workspace label")
            const stale = app.displayItems[0]
            NiriService.setWindows([niri[0]])
            root.check(!app.windowResults("", 8).some(it => it.windowId === 6), "closed window disappears")
            app.launchItem(stale)
            root.check(app.opened, "activating a closed window does not dismiss the launcher")
            app.filterApps("> pacman")
            root.check(!root.routed && app.displayItems[0].actionId === "updates", "typing runs nothing")
            app.launchItem(app.displayItems[0])
            root.check(root.routed === "updates", "explicit quick action opens the page")
            app.filterApps("> wallpaper")
            root.check(app.displayItems.length === 1 && app.displayItems[0].actionId === "wallpaper"
                && !root.wallpaperOpenRequests, "wallpaper search only lists the action")
            app.filterApps("> обои")
            root.check(app.displayItems.length === 1 && app.displayItems[0].actionId === "wallpaper"
                && !root.wallpaperOpenRequests, "localized wallpaper search does not open the picker")
            app.launchItem(app.displayItems[0])
            root.check(root.wallpaperOpenRequests === 1, "explicit wallpaper action opens the gallery by signal")
            app.filterApps("> unknown shell text")
            root.check(app.displayItems[0].type === "info", "arbitrary shell text is not an action")
            app.filterApps("pacman")
            root.check(app.displayItems[0].pageId === "updates", "settings appear in universal search")
            app.filterApps("routeword")
            const alias = app.displayItems[0]
            app.launchItem(alias)
            root.check(root.routed === "colors", "verified extension alias")
            ext.launcherAliases = []
            root.routed = ""
            app.launchItem(alias)
            root.check(!root.routed, "disabled alias cannot be activated")
            const image = {id:"28", hidden:false, text:"[[ binary data 92 B png 23x29 ]]",
                           kind:"image", format:"PNG", dimensions:"23×29", pinned:true}
            const secret = {id:"29", hidden:true, text:"", kind:"text"}
            app.clipboardItems = [secret, image]
            root.check(app.clipboardResults("картинка").length === 1 && app.clipboardResults("")[0].clipId === "28",
                "safe searchable image metadata")
            menu.copyItem(secret, false)
            root.check(menu.pending === "copyHidden" && menu.hiddenId === "29", "concealed copy asks first")
            root.check(Clips.copy("nn", false) === null && Clips.parseRows("bad json") === null, "invalid helper data")
            root.check(Model.match("Visual Studio Code","vsc").score > Model.match("Vigorous Science","vsc").score,
                       "word boundaries outrank distant matches")
            root.check(Model.marked("<b>&", "b") === "&lt;<u>b</u>&gt;&amp;", "escaped highlight")
            app.filterApps("/private")
            root.check(app.displayItems[0].type === "addRoot", "no implicit home permission")
            app.directories = ["/fixture"]
            app.filterApps("/old-query")
            supersede.start()
        }
    }
    Timer {
        id: supersede
        interval: 260
        onTriggered: { app.filterApps("/new-query"); checkFiles.start() }
    }
    Timer {
        id: checkFiles
        interval: 25
        repeat: true
        property int ticks: 0
        onTriggered: {
            ticks++
            if (app.displayItems.some(row => row.path === "/fixture/old result"))
                root.check(false, "stale file result rendered after new query")
            if (app.displayItems.some(row => row.path === "/fixture/new result") || ticks >= 100) {
                stop()
                root.check(app.displayItems.length === 1 && app.displayItems[0].path === "/fixture/new result",
                           "a superseding file query is executed and its JSON result is preserved")
                app.opened = false
                app.allApps = []
                // Exercise the real 500 ms interval; skip only the first 38 attempts.
                app.appLoadRetries = 38
                app.loadApps()
                waitForQuiet.start()
            }
        }
    }
    FileView {
        id: lateEntry
        path: Quickshell.env("XDG_DATA_HOME") + "/applications/fenestra-late-fixture.desktop"
        preload: false
        printErrors: false
    }
    Timer {
        id: waitForQuiet
        interval: 2300
        onTriggered: {
            root.check(app.appLoadRetries === 40, "empty application catalog should settle at 40 retries, got " + app.appLoadRetries)
            lateEntry.setText("[Desktop Entry]\nType=Application\nName=Fenestra Late Fixture\nExec=/usr/bin/true\n")
            waitForEntry.start()
        }
    }
    Timer {
        id: waitForEntry
        interval: 100
        repeat: true
        property int ticks: 0
        onTriggered: {
            ticks++
            if (ticks === 12) app.opened = true
            const appeared = app.allApps.some(entry => entry.name === "Fenestra Late Fixture")
            if (!appeared && ticks < 50) return
            stop()
            root.check(appeared && app.appLoadRetries === 0, "new .desktop appears after empty-catalog cutoff")
            console.log("LAUNCHER_CHECKS", root.checks)
            Qt.quit()
        }
    }

}
