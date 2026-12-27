import QtQuick
import Quickshell.Io

// Keep the last reading across quick reopenings. Hidden surfaces have no
// timer, and a device change invalidates even a probe already in flight.
Process {
    id: root
    required property bool active
    required property var sink
    property var readings: []
    property double sampledAt: 0

    function schedule() {
        refresh.stop()
        if (!active || running) return
        const elapsed = Date.now() - sampledAt
        if (elapsed >= 0 && elapsed < 15000) {
            refresh.interval = 15000 - elapsed
            refresh.start()
        } else {
            sampledAt = Date.now()
            running = true
        }
    }
    readonly property Timer refresh: Timer { onTriggered: root.schedule() }
    onActiveChanged: schedule()
    onSinkChanged: {
        sampledAt = 0
        readings = []
        schedule()
    }

    environment: ({ LC_ALL: "C" })
    command: ["bash", "-c",
        "sinks=$(pactl list sinks 2>/dev/null); " +
        "if [[ $sinks == *battery*%* ]]; then " +
        "def_sink=$(pactl get-default-sink 2>/dev/null || pactl info 2>/dev/null | awk -F': ' '/Default Sink:/{print $2; exit}'); " +
        "out=$(awk -v def=\"$def_sink\" ' " +
        "  $1==\"Sink\"{inb=0} " +
        "  $1==\"Name:\"{inb=1; sname=$2; desc=sname; pr=(sname==def?0:1)} " +
        "  inb && $1==\"Description:\"{sub(/^.*Description: /,\"\"); desc=$0} " +
        "  inb && index($0,\"battery\") && $0 ~ /%/{ " +
        "    line=$0; gsub(/^[ \\t]+/,\"\",line); " +
        "    if (match(line,/[0-9]+%/)) pct=substr(line,RSTART,RLENGTH-1); else pct=\"\"; " +
        "    sub(/:.*/,\"\",line); lbl=line; " +
        "    gsub(/bluetooth\\\\.battery\\\\.percentage|\\\\.percentage|\\\\.battery/,\"\",lbl); " +
        "    gsub(/[_\\\\.]+/,\" \",lbl); gsub(/^[ \\t]+|[ \\t]+$/,\"\",lbl); " +
        "    if (lbl==\"\") lbl=\"Battery\"; " +
        "    if (pct!=\"\") print pr \"\\t\" desc \"\\t\" lbl \"\\t\" pct; " +
        "  } " +
        "' <<< \"$sinks\" | sort -n | cut -f2-); " +
        "if [ -n \"$out\" ]; then printf '%s\\n' \"$out\"; exit 0; fi; " +
        "fi; " +
        "if command -v headsetcontrol >/dev/null 2>&1; then " +
        "  hc=$(headsetcontrol -b 2>/dev/null || true); " +
        "  if [[ $hc =~ ([0-9]{1,3})% ]]; then printf 'Headset\\t\\t%s\\n' \"${BASH_REMATCH[1]}\"; exit 0; fi; " +
        "fi; " +
        "for dev in $(upower -e 2>/dev/null); do " +
        "  info=$(upower -i \"$dev\" 2>/dev/null) || continue; " +
        "  pct=$(printf '%s\\n' \"$info\" | awk '/^[[:space:]]*percentage:/{gsub(/%/,\"\",$2); print $2; exit}'); " +
        "  [ -z \"$pct\" ] && continue; " +
        "  model=$(printf '%s\\n' \"$info\" | awk -F: '/^[[:space:]]*model:/{sub(/^[^:]*:/,\"\",$0); gsub(/^[ \\t]+|[ \\t]+$/, \"\", $0); print $0; exit}'); " +
        "  icon=$(printf '%s\\n' \"$info\" | awk -F: '/^[[:space:]]*icon-name:/{sub(/^[^:]*:/,\"\",$0); gsub(/^[ \\t]+|[ \\t]+$/, \"\", $0); print $0; exit}'); " +
        "  np=$(printf '%s\\n' \"$info\" | awk -F: '/^[[:space:]]*native-path:/{sub(/^[^:]*:/,\"\",$0); gsub(/^[ \\t]+|[ \\t]+$/, \"\", $0); print $0; exit}'); " +
        "  low=$(printf '%s' \"$dev $model $icon $np\" | tr '[:upper:]' '[:lower:]'); " +
        "  case \"$low\" in " +
        "    *displaydevice*|*line_power*|*/ac*|*battery_bat*) continue ;; " +
        "  esac; " +
        "  case \"$low\" in " +
        "    *headset*|*headphone*|*earbud*|*airpod*|*buds*|*handsfree*|*audio-head*|*headset_dev*|*audio*) " +
        "      name=\"$model\"; [ -z \"$name\" ] && name=$(basename \"$dev\"); " +
        "      printf '%s\\t%s\\t%s\\n' \"$name\" \"\" \"${pct%.*}\" ;; " +
        "  esac; " +
        "done | awk -F'\\t' '!seen[$1\"\\t\"$3]++'"
    ]
    stdout: StdioCollector { id: output }
    onExited: {
        if (sampledAt !== 0) readings = parse(output.text)
        Qt.callLater(schedule)
    }

    function parse(text) {
        var lines = (text || "").trim().split("\n")
        var out = []
        for (let i = 0; i < lines.length; i++) {
            let line = (lines[i] || "").trim()
            if (line === "") continue
            let parts = line.split("\t")
            let name = (parts[0] || I18n.headphones).trim()
            let label = ""
            let pct = NaN
            if (parts.length >= 3) {
                label = (parts[1] || "").trim()
                pct = parseInt(parts[2])
            } else {
                pct = parseInt(parts[1])
            }
            if (isNaN(pct)) continue
            let shownName = label && label !== "" && label.toLowerCase() !== "battery"
                ? name + " (" + label + ")"
                : name
            out.push({ name: shownName, percent: pct })
        }
        return out
    }
}
