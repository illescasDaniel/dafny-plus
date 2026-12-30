// Follows frameworks/keyed/vanillajs of js-framework-benchmark: one listener for the table, rows cloned from a template, each change made by hand.
import { nextLabel, rowsAtStart } from "../data.js";

const table = document.querySelector("table");
const tbody = document.querySelector("tbody");
const template = document.createElement("tr");
template.innerHTML = `<td class="col-md-1"> </td><td class="col-md-4"><a> </a></td><td class="col-md-1"><a>`
  + `<span class="glyphicon glyphicon-remove" aria-hidden="true"></span></a></td><td class="col-md-6"></td>`;

let nextId = 1;
let rows = [];       // { id, label, tr }, in the order of the table
let selected = null; // a tr

function createRow() {
  const row = { id: nextId++, label: nextLabel(), tr: template.cloneNode(true) };
  const id = row.tr.firstChild;
  id.firstChild.nodeValue = row.id;
  id.nextSibling.firstChild.firstChild.nodeValue = row.label;
  row.tr.rowId = row.id;
  return row;
}

function append(count) {
  // An empty body is filled outside of the page.
  const empty = rows.length === 0;
  if (empty) tbody.remove();
  for (let i = 0; i < count; i++) {
    const row = createRow();
    rows.push(row);
    tbody.appendChild(row.tr);
  }
  if (empty) table.appendChild(tbody);
}

function clear() {
  tbody.textContent = "";
  rows = [];
  selected = null;
}

function replace(count) {
  clear();
  append(count);
}

function update() {
  for (let i = 0; i < rows.length; i += 10) {
    const row = rows[i];
    row.label += " !!!";
    row.tr.childNodes[1].firstChild.firstChild.nodeValue = row.label;
  }
}

function swapRows() {
  if (rows.length > 998) {
    const a = rows[1], b = rows[998];
    tbody.insertBefore(b.tr, rows[2].tr);
    tbody.insertBefore(a.tr, rows[999]?.tr ?? null);
    rows[1] = b;
    rows[998] = a;
  }
}

function select(tr) {
  if (selected) selected.className = "";
  selected = tr;
  tr.className = "danger";
}

function remove(tr) {
  rows.splice(rows.findIndex((row) => row.id === tr.rowId), 1);
  tr.remove();
  if (selected === tr) selected = null;
}

const buttons = { run: () => replace(1000), runlots: () => replace(10000), add: () => append(1000), update, clear, swaprows: swapRows };
for (const [id, action] of Object.entries(buttons)) document.getElementById(id).addEventListener("click", action);

tbody.addEventListener("click", (event) => {
  const link = event.target.closest("a");
  if (!link) return;
  const td = link.parentNode, tr = td.parentNode;
  if (td === tr.childNodes[1]) select(tr);
  else remove(tr);
});

if (rowsAtStart) append(rowsAtStart);
