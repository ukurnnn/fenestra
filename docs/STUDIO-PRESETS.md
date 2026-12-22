# Portable Theme Studio looks

In **Theme → Theme Studio → My presets**, enter a name and choose **Save to file** to export the appearance you are previewing. This writes a new `.fenestra-look.json` under `$XDG_DATA_HOME/fenestra/studio/` (normally `~/.local/share/fenestra/studio/`). Existing names are never overwritten. The message shows the exact file to share.

Select a saved name and choose **Preview**, or enter the absolute path (or `~/…`) of a received file and choose **Preview file**. No appearance settings change on disk until **Apply**. **Cancel**, Escape after closing the dialog, or leaving Studio discards the preview. To keep an imported recipe in your shelf, open **My presets** again and save the preview under a new name. The preset picker supports Tab, Shift+Tab, Enter and Escape; the page actions also work with the Control Center's existing arrow-key navigation.

Version 1 recipes store a style (Glass, Classic, Material UI), a supported UI font family, its scale, and an optional fixed Studio palette. A selected built-in palette is portable. A palette already applied is recognized only when both the selected variant and all its actual swatches match. Otherwise the recipe leaves the recipient's current colors alone. It never writes the wallpaper, runs Matugen or includes paths/commands. Use **Colors → Export theme** for an exact snapshot of configured color values and advanced glass settings, or a full settings profile for layout and other preferences.

## Widget sizing

**Widgets** has independent clock and statistics size controls. Use the slider, the **− / +** buttons in 5-point steps, or **100%** to reset just that widget. **Edit widgets** enables dragging, snapping and corner resizing on the desktop, including in the minimal styles. **Reset positions** moves the widgets without changing their scales.

Corner presets keep the widget clear of the bar and dock. Manually placed widgets can use the whole output: drag a resize handle to change its size while the opposite corner stays put, even at the screen edge. Placement and size are saved together on release. On a smaller output, the displayed size is limited to the available space without changing the saved preference.
