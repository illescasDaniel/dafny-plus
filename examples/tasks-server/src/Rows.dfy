// The rows of the tables. The notes in {: } are for `derive`, which writes Rows.derived.dfy from them: the tables Accounts,
// Projects and Tasks, with columns such as TaskId and TaskTitle.
module TasksRows {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened TasksModel

  datatype {:table "accounts"} AccountRow = AccountRow(
    {:generated}
    id: nat,

    {:unique}
    name: string,

    {:unique}
    tokenHash: seq<uint8>,

    created: int)

  datatype {:table "projects"} ProjectRow = ProjectRow(
    {:generated}
    id: nat,

    {:references AccountId, Cascade}
    account: nat,

    name: string)

  // TaskChanges is what a TaskChange does to a row.
  datatype
    {:table "tasks"}
    {:changes "TaskChange"}
  TaskRow = TaskRow(
    {:generated}
    id: nat,

    {:references AccountId, Cascade}
    account: nat,

    {:references ProjectId, SetNull}
    project: Option<nat>,

    title: string,

    {:stored T.As(T.Ints(), OfRank, Rank)}
    priority: Priority,

    due: Option<int>,
    done: bool,
    created: int)

  // As numbers, so that the database can sort by priority.
  function Rank(p: Priority): int { match p case Low => 0 case Normal => 1 case High => 2 }
  function OfRank(n: int): Priority { if n <= 0 then Low else if n == 1 then Normal else High }
}
