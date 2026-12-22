// Arithmetic grammar only. Never executes input as JavaScript or shell.
function preprocessExpr(expr) {
    var s = String(expr || "").trim()
    s = s.replace(/[×·]/g, "*").replace(/÷/g, "/").replace(/[−–]/g, "-")
    s = s.replace(/(\d),(\d)/g, "$1.$2")
    s = s.replace(/\s*процент(?:ов|а)?\s*/gi, "%")
    s = s.replace(/(\d+(?:\.\d+)?)\s*%\s*(?:от|of)\s*/gi, "($1/100)*")
    s = s.replace(/(\d+(?:\.\d+)?)\s*\+\s*(\d+(?:\.\d+)?)\s*%/g, "($1*(1+$2/100))")
    s = s.replace(/(\d+(?:\.\d+)?)\s*-\s*(\d+(?:\.\d+)?)\s*%/g, "($1*(1-$2/100))")
    s = s.replace(/(\d+(?:\.\d+)?)\s*%/g, "($1/100)")
    return s
}

function evalMath(input) {
    var s = String(input || "")
    var pos = 0
    var len = s.length
    if (!len || len > 1024) return NaN
    var depth = 0
    function skip() { while (pos < len && /\s/.test(s.charAt(pos))) pos++ }
    function peek() { skip(); return pos < len ? s.charAt(pos) : "" }
    function parseExpr() {
        var v = parseTerm()
        while (true) {
            let c = peek()
            if (c === "+") { pos++; v += parseTerm() }
            else if (c === "-") { pos++; v -= parseTerm() }
            else break
        }
        return v
    }
    function parseTerm() {
        var v = parseUnary()
        while (true) {
            let c = peek()
            if (c === "*") { pos++; v *= parseUnary() }
            else if (c === "/") { pos++; v /= parseUnary() }
            else break
        }
        return v
    }
    function parsePower() {
        var v = parsePrimary()
        if (peek() === "^") { pos++; v = Math.pow(v, parseUnary()) }
        return v
    }
    function parseUnary() {
        if (++depth > 40) return NaN
        var c = peek()
        var value
        if (c === "+") { pos++; value = parseUnary() }
        else if (c === "-") { pos++; value = -parseUnary() }
        else value = parsePower()
        depth--
        return value
    }
    function parsePrimary() {
        var c = peek()
        if (c === "(") {
            pos++
            let v = parseExpr()
            if (peek() !== ")") return NaN
            pos++
            return v
        }
        if (/[0-9.]/.test(c)) {
            let m = s.substring(pos).match(/^(?:\d+(?:\.\d*)?|\.\d+)/)
            if (!m) return NaN
            pos += m[0].length
            return parseFloat(m[0])
        }
        if (/[a-zA-Z]/.test(c)) {
            let mi = s.substring(pos).match(/^[a-zA-Z]+/)
            let name = mi[0].toLowerCase()
            pos += mi[0].length
            if (name === "pi") return Math.PI
            if (name === "e") return Math.E
            if (peek() !== "(") return NaN
            pos++
            let arg = parseExpr()
            if (peek() !== ")") return NaN
            pos++
            if (name === "sqrt") return Math.sqrt(arg)
            if (name === "sin") return Math.sin(arg)
            if (name === "cos") return Math.cos(arg)
            if (name === "tan") return Math.tan(arg)
            if (name === "ln" || name === "log") return Math.log(arg)
            if (name === "lg") return Math.log10 ? Math.log10(arg) : Math.log(arg) / Math.LN10
            if (name === "abs") return Math.abs(arg)
            if (name === "round") return Math.round(arg)
            if (name === "floor") return Math.floor(arg)
            if (name === "ceil") return Math.ceil(arg)
            return NaN
        }
        return NaN
    }
    var result = parseExpr()
    skip()
    if (pos < len || !isFinite(result)) return NaN
    return result
}
