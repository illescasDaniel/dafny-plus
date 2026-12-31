// What the page in Events.dfy has in JavaScript: a drawing that says what was clicked, an answer, and a mistake.
scripts.draw = values => {
  const chart = document.getElementById("chart");
  chart.replaceChildren(...values.map((value, i) => {
    const bar = document.createElement("i");
    bar.textContent = "#".repeat(value);
    bar.onclick = () => chart.dispatchEvent(new CustomEvent("picked", { detail: i }));
    return bar;
  }));
};
scripts.count = async selector => document.querySelectorAll(selector).length;
scripts.broken = () => { throw new Error("out of ink"); };
