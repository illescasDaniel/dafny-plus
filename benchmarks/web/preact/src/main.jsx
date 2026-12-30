// Follows frameworks/keyed/preact-hooks of js-framework-benchmark.
import { render } from "preact";
import { useState } from "preact/hooks";
import { nextLabel, rowsAtStart } from "../data.js";

let nextId = 1;

const buildData = (count) => {
  const data = new Array(count);
  for (let i = 0; i < count; i++) data[i] = { id: nextId++, label: nextLabel() };
  return data;
};

const Button = ({ id, text, fn }) => (
  <div class="col-sm-6 smallpad">
    <button id={id} class="btn btn-primary btn-block" type="button" onClick={fn}>{text}</button>
  </div>
);

const App = () => {
  const [data, setData] = useState(() => buildData(rowsAtStart));
  const [selected, setSelected] = useState(null);

  const run = () => setData(buildData(1000));
  const runLots = () => setData(buildData(10000));
  const add = () => setData((prevData) => [...prevData, ...buildData(1000)]);
  const update = () => {
    const newData = data.slice(0);
    for (let i = 0; i < data.length; i += 10) newData[i] = { id: data[i].id, label: data[i].label + " !!!" };
    setData(newData);
  };
  const swapRows = () => {
    const d = data.slice();
    if (d.length > 998) {
      const tmp = d[1];
      d[1] = d[998];
      d[998] = tmp;
      setData(d);
    }
  };
  const clear = () => setData([]);
  const remove = (id) => setData((prevData) => prevData.filter((d) => d.id !== id));

  return (
    <div class="container">
      <div class="jumbotron">
        <div class="row">
          <div class="col-md-6">
            <h1>Rows</h1>
          </div>
          <div class="col-md-6">
            <div class="row">
              <Button id="run" text="Create 1,000 rows" fn={run} />
              <Button id="runlots" text="Create 10,000 rows" fn={runLots} />
              <Button id="add" text="Append 1,000 rows" fn={add} />
              <Button id="update" text="Update every 10th row" fn={update} />
              <Button id="clear" text="Clear" fn={clear} />
              <Button id="swaprows" text="Swap Rows" fn={swapRows} />
            </div>
          </div>
        </div>
      </div>
      <table class="table table-hover table-striped test-data">
        <tbody>
          {data.map(({ id, label }) => (
            <tr key={id} class={selected === id ? "danger" : ""}>
              <td class="col-md-1">{id}</td>
              <td class="col-md-4">
                <a onClick={() => setSelected(id)}>{label}</a>
              </td>
              <td class="col-md-1">
                <a onClick={() => remove(id)}>
                  <span class="glyphicon glyphicon-remove" aria-hidden="true" />
                </a>
              </td>
              <td class="col-md-6" />
            </tr>
          ))}
        </tbody>
      </table>
      <span class="preloadicon glyphicon glyphicon-remove" aria-hidden="true" />
    </div>
  );
};

render(<App />, document.getElementById("main"));
