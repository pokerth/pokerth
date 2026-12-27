.pragma library
// The manual blinds list: always ascending numbers. Every change returns a new
// array, so that bindings on the list notice it.

// also from a QList<int> sequence of the settings
function sorted(list) {
    return Array.from(list || [], Number).sort(function(a, b) { return a - b })
}
function added(list, value) { return sorted(Array.from(list).concat([value])) }
function without(list, index) {
    return Array.from(list).filter(function(v, i) { return i !== index })
}
