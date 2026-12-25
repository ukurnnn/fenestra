// Exercise only production pigment/role bindings, not a fictional compositor.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import "../shell"

ShellRoot {
    Window {
        visible: true
        width: 400; height: 240
        Item {
            anchors.fill: parent
            GlassSurface { id:fallback; width:180; height:100; readingSurface:true; enabled:false }
            GlassSurface { id:nativePanel; width:180; height:100; x:200; readingSurface:true; compositorGlass:true; enabled:false }
            GlassSurface { id:nested; y:120; width:180; height:100; materialKind:"nested"; base:"#36446688"; enabled:false }
            GlassSurface { id:custom; y:120; x:200; width:180; height:100; readingSurface:true; customReadingTint:true; base:"#e01a2030"; enabled:false }
            GlassSurface { id:empty; width:20; height:20; base:"transparent"; borderWidth:0; highlight:false; enabled:false }
            GlassSurface { id:chrome; width:180; height:42; base:Theme.barSurfaceTint(Theme.glassIsland); enabled:false }
            GlassSurface { id:plainChrome; width:180; height:42; base:Theme.glassIsland; enabled:false }
        }
        Timer {
            id: runner
            interval:18; running:true; repeat:true
            property int step:0
            property bool armed:false
            readonly property var palettes: [
                {bg:"#1e1e2e",fg:"#cdd6f4",fgMuted:"#a6adc8",surface:"#313244",surface1:"#45475a",accent:"#89b4fa"},
                {bg:"#fafafa",fg:"#20242b",fgMuted:"#535864",surface:"#eeeeee",surface1:"#dddddd",accent:"#193968"},
                {bg:"#707070",fg:"#808080",fgMuted:"#777777",surface:"#767676",surface1:"#787878",accent:"#797979"}
            ]
            function checkedInk(tone, ink, a) {
                return Theme.glassAgainstBoth(ink,tone,a) >= 4.5
            }
            onTriggered: {
                if (!armed) {
                    Theme.sheenEnabled=false
                    Theme.uiStyle=["glass","material","classic"][Math.floor(step/18)]
                    Theme.matugenColors=palettes[Math.floor(step/6)%3]
                    Theme.glassOpacity=[0.5,0.75,1][Math.floor(step/2)%3]
                    Theme.glassAdaptive=(step%2===0)
                    armed=true
                    return
                }
                let ok=String(nested.glassFace)===String(nested.base)
                    && String(custom.glassFace)===String(custom.base) && empty.glassCoverage===0
                    && fallback.width===180 && nativePanel.width===180
                if (Theme.glassManual) {
                    // Manual mode opts out of arbitrary-backdrop contrast at
                    // the outer face, not the local reading/control pigment.
                    const expected = [0.10,0.55,1][Math.floor(step/2)%3]
                    const card = Theme.glassControlFill(false)
                    const controlCoverage = card.a + fallback.glassCoverage*(1-card.a)
                    ok=ok && Math.abs(Theme.glassManualCoverage-expected)<0.001
                        && Math.abs(fallback.glassCoverage-expected)<0.005
                        && Math.abs(nativePanel.glassCoverage-expected)<0.005
                        && Math.abs(chrome.glassCoverage-expected)<0.005
                        && Math.abs(plainChrome.glassCoverage-expected)<0.005
                        && checkedInk(Theme.glassPanelTone,Theme.glassPanelInk,controlCoverage)
                        && checkedInk(Theme.glassPanelTone,Theme.glassPanelMutedInk,controlCoverage)
                        && checkedInk(Theme.glassPanelTone,Theme.glassPanelAccentInk,controlCoverage)
                        && String(nativePanel.glassFace)===String(Theme.glassPanelBacking(true))
                } else if (Theme.glassEnabled) {
                    // Center pigment with any underlying black-to-white
                    // pixel must preserve contrast of both public ink roles.
                    ok=ok && nativePanel.nativeBackdrop && !fallback.nativeBackdrop
                        && fallback.glassCoverage>=nativePanel.glassCoverage
                        && checkedInk(nativePanel.glassFace,Theme.glassPanelInk,nativePanel.glassCoverage)
                        && checkedInk(nativePanel.glassFace,Theme.glassPanelMutedInk,nativePanel.glassCoverage)
                        && checkedInk(nativePanel.glassFace,Theme.glassPanelAccentInk,nativePanel.glassCoverage)
                        && checkedInk(fallback.glassFace,Theme.glassPanelInk,fallback.glassCoverage)
                        && checkedInk(fallback.glassFace,Theme.glassPanelMutedInk,fallback.glassCoverage)
                        && checkedInk(fallback.glassFace,Theme.glassPanelAccentInk,fallback.glassCoverage)
                        && String(nativePanel.glassFace)===String(Theme.glassPanelBacking(true))
                } else {
                    ok=ok && !nativePanel.nativeBackdrop && !fallback.nativeBackdrop
                        && String(fallback.glassFace)===String(fallback.base)
                        && String(Theme.glassPanelInk)===String(Theme.fg)
                        && String(Theme.glassPanelMutedInk)===String(Theme.fgMuted)
                        && String(Theme.glassPanelAccentInk)===String(Theme.accent)
                }
                console.log("GLASS_ROLE",step,ok,Theme.renderStyle,Theme.glassOpacity,
                    Theme.glassAdaptive,fallback.glassCoverage,nativePanel.glassCoverage)
                if (!ok) { stop(); Qt.quit(); return }
                armed=false
                if (++step===54) {
                    // Clear can always return to the exact old Balanced /
                    // Vivid defaults. UI setter retains the saved domain.
                    Theme.uiStyle="glass"
                    Theme.applyGlassPreset("light")
                    const clear = !Theme.glassAdaptive && Theme.glassPreset==="light"
                        && Math.abs(Theme.glassManualCoverage-0.19)<0.001
                    Theme.setGlassManualCoverage(0.10)
                    const minimum = Theme.glassOpacity===0.5
                    Theme.setGlassManualCoverage(1)
                    const maximum = Theme.glassOpacity===1
                    Theme.applyGlassPreset("balanced")
                    const balanced = Theme.glassAdaptive && Theme.glassOpacity===0.75
                        && Theme.glassPreset==="balanced" && Math.abs(Theme.glassNativePanelCoverage
                        - Math.min(1,Math.max(Theme.glassPanelCoverageFloor,0.52+0.32*Theme.glassDensity,
                            Theme.glassPanelCoverageFloor+Math.max(0,Theme.glassDensity-0.74)*0.42)))<0.001
                    Theme.applyGlassPreset("strong")
                    const vivid = Theme.glassAdaptive && Theme.glassOpacity===1 && Theme.glassPreset==="strong"
                    stop()
                    if(clear && minimum && maximum && balanced && vivid) console.log("GLASS_ROLE_OK")
                    else console.error("GLASS_PRESET_FAIL",clear,minimum,maximum,balanced,vivid)
                    Qt.quit()
                }
            }
        }
    }
}
