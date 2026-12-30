pragma Singleton
import QtQuick

QtObject {
    signal reported(string state, string message, var output)
    function report(state, message, output = null) {
        reported(state, message, output)
    }
}
