// What the page sends as JSON, and gets back.
module OrderModel {
  datatype {:json} Item = Item(
    id: nat,
    name: string,

    {:decimals 2}
    price: int)

  datatype {:json} Order = Order(items: seq<Item>)

  datatype {:json} Total = Total(
    count: nat,

    {:decimals 2}
    sum: int)

  function Sum(items: seq<Item>): int {
    if items == [] then 0 else items[0].price + Sum(items[1..])
  } by method {
    var sum := 0;
    for i := |items| downto 0
      invariant sum == Sum(items[i..])
    {
      sum := items[i].price + sum;
    }
    return sum;
  }
}
