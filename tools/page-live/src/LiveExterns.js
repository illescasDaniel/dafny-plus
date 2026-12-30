// What the page asks: what is in the document now, and what a program prints.
globalThis.dafny = {
  look() {
    // One line for each look, in the order of their names.
    const looks = Array.from(document.head.querySelectorAll("style"), sheet => sheet.textContent).join("\n").split("\n").filter(line => line.includes("[data-look="));
    const css = name => looks[name].replaceAll(`[data-look="${name}"]`, "\u0001");
    const say = node => {
      if (node.nodeType === 3) return `'${node.data}'`;
      const all = Array.from(node.attributes, a => a.name === "data-look" ? `data-look=${css(a.value)}` : a.value === "" && a.name === "hidden" ? a.name : `${a.name}=${a.value}`);
      if (node.localName === "input") all.push(`value=${node.value}`);
      return `${node.localName}{${all.sort().join(";")}}[${Array.from(node.childNodes, say).join("")}]`;
    };
    return Array.from(document.getElementById("tree").childNodes, say).join("");
  },
  values() {
    const lines = [], log = console.log;
    console.log = line => lines.push(line);
    try { LiveValues$Show(); } finally { console.log = log; }
    return lines.join("\n");
  },
};
