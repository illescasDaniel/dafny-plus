# Plus.Sort

Sorting, searching, duplicates and groups for `seq`. Pure Dafny, no externs.

```dafny
import Plus.Sort

Sort.Sorted([3, 1, 2], Sort.Numbers())                       // [1, 2, 3]
Sort.Sorted(names, Sort.Texts())                             // by code point
Sort.Sorted(users, Sort.OnKey((u: User) => u.age, Sort.Numbers()))
Sort.Sorted([3, 1, 2], Sort.Descending(Sort.Numbers()))      // [3, 2, 1]
Sort.Find([1, 3, 5], 3, Sort.Numbers())                      // Some(1), binary search in a sorted seq
Sort.LowerBound([1, 3, 5], 4, Sort.Numbers())                // 2: where to insert
Sort.Distinct([2, 1, 2])                                     // [2, 1]
Sort.Groups(users, (u: User) => u.city)                      // map from city to its users, in order
```

An order is a function `lessOrEqual: (T, T) -> bool`. The lemmas need it to be a total order
(`IsTotalOrder`), which is proved for the ones above. `Numbers` is for `int`.

| Lemma | Statement |
|---|---|
| `SortedIsSorted` | the result is in order |
| `SortedIsPermutation` | with the same elements, repetitions included |
| `SortedIsStable` | equal elements keep their order |
| `FindIsCorrect`, `LowerBoundIsCorrect` | binary search finds the first match, and `None` means there is none |
| `GroupsAreCorrect` | the group of `k` is exactly the elements with key `k`, in order |

Merge sort, *n* log *n*.
