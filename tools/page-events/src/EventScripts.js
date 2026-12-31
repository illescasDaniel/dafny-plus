// What the page in Events.dfy has in JavaScript: a drawing that says what was clicked, an answer, and a mistake.
// As people write it: some have no semicolons, and names such as root are also in the script of plus-ui. In a page "</script>" would end it.
const root = "chart", end = "</script>"

scripts.draw = values => {
  const chart = document.getElementById(root)
  chart.replaceChildren(...values.map((value, i) => {
    const bar = document.createElement("i")
    bar.textContent = "#".repeat(value)
    bar.onclick = () => chart.dispatchEvent(new CustomEvent("picked", { detail: i }))
    return bar
  }))
  return window   // no JSON, as with the charts of a library
}
scripts.count = async selector => document.querySelectorAll(selector).length;
scripts.broken = function () { this.stop() }
scripts.stop = () => { throw new Error("out of ink" + end.slice(9)) }
