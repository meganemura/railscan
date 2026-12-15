# The numbers of the targets

The last 20 scheduled runs of `verification/targets/run.sh`, newest first.
Each cell is the errors of the last stage and the untyped calls, then what the gem itself says on the target: its check lines and untyped calls, and the methods and instance variables of the app whose types it would write; then the methods tydy can rename with the run's signatures.
`runs/<run>/<target>.json` lists each error and each check line.

| Run | sigfactory | codetriage | lobsters | writebook |
| --- | --- | --- | --- | --- |
| 2026-12-15T1720Z-fa64fb7 | fa64fb7 | 94 errors, 1279 untyped; gem 66 lines, 829 untyped, methods 72/318, ivars 39/123; renamable 165/318 | 242 errors, 3669 untyped; gem 345 lines, 3847 untyped, methods 164/778, ivars 97/225; renamable 525/776 | failed (exit 1) |
| 2026-12-15T1648Z-79d88ae | 79d88ae | 94 errors, 1279 untyped; gem 66 lines, 841 untyped, methods 72/318, ivars 39/123; renamable 165/318 | 242 errors, 3669 untyped; gem 345 lines, 4010 untyped, methods 164/778, ivars 97/225; renamable 525/776 | failed (exit 1) |
| 2026-12-15T1607Z-6328f51 | 6328f51 | 94 errors, 1279 untyped; gem 66 lines, 849 untyped, methods 71/318, ivars 39/123; renamable 165/318 | 242 errors, 3669 untyped; gem 345 lines, 4041 untyped, methods 164/778, ivars 97/225; renamable 525/776 | failed (exit 1) |
| 2026-12-15T1508Z-13c1942 | 13c1942 | 78 errors, 1299 untyped; gem 66 lines, 849 untyped, methods 71/318, ivars 39/123; renamable 165/318 | 240 errors, 3709 untyped; gem 345 lines, 4041 untyped, methods 164/778, ivars 97/225; renamable 522/776 |  |
| 2026-12-15T1414Z-43e15ac | 43e15ac | 78 errors, 1299 untyped; gem failed (exit 1); renamable failed (exit 1) | 240 errors, 3709 untyped; gem failed (exit 1); renamable failed (exit 1) |  |
| 2026-12-15T1357Z-e9c91b6 | e9c91b6 | 78 errors, 1299 untyped | 240 errors, 3709 untyped |  |
| 2026-12-15T1343Z-9283db8 | 9283db8 | failed (exit 1) |  |  |
