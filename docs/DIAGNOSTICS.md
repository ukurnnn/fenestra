# Shell diagnostics

Open **Control Center → Diagnostics**, or use `qs ipc call controlcenter open diagnostics`. Files and executable availability are checked once on entry and when you press **Check again**. Active compositor connection status and logical display geometry follow local events. Display scale is the Qt device-pixel ratio, not a physical DPI measurement. Nothing is uploaded or changed by the check.

From the repository these commands provide the same file and tool checks without needing the GUI:

```sh
python3 -B shell/tools/maintenance.py compositor  # environment selection, not a live IPC probe
python3 -B shell/tools/maintenance.py doctor
python3 -B shell/tools/maintenance.py doctor --json
```

The report describes the installation under `$XDG_CONFIG_HOME/quickshell` (`~/.config/quickshell` by default), which may differ from the source passed to `qs -p`. It lists whether known utilities are on PATH, not whether the associated services are running. Absent optional utilities are not themselves a failure. For known settings, **unset** means there is no override, **invalid** means the file is not a JSON object, and **unchecked** means it could not be read safely (including linked, non-regular or over-512-KiB files). A linked installation directory is supported. Profile contents, arbitrary filenames, logs, monitor serials, setting values and executable paths are not reported. This is a structure check, not full schema validation.

Safe mode explicitly disables Fenestra extension loading, automation rules and the shell update check. For the temporary Classic launch and atomic install rollback, see [update and rollback](FENESTRA-2.md#update-and-rollback). Rollback preserves the original text of a relative installation link. If an update process stops before exchanging the two trees, a new but incomplete stage is rejected as a recovery copy; if it stops just after exchange, the actual former installation can still be restored. This handles process interruptions, not storage failures or loss of the original linked checkout.
