# Role 6 handover

The first commit above 16aa64ff contains the complete verification/execution subtree of the local research/ruby-semantics tip 9c2ae6732d8606cc68e0d1c538b1e085698693de. No product files have been edited. Read ledger.tsv and batch/report.md first. The ledger describes 397a1404, not the later handover base. Candidate counts and observed rule applications are different quantities.

The nine top-level patches are archived increments already contained in the first commit. Do not reapply them. The patches under the stage directories are historical experiments and peer inputs. They belong to different bases. Verify them from this directory with `sha256sum -c PATCHES.sha256`. Do not apply the directory as a series. batch/p0 and batch/p1 are the two ordered B228 inputs.

## Replaying the latest audit

Use a disposable directory. Copy verification/execution/m8 into it and overlay the contents of research/role6. Copy verification/execution/{Body,SourceExits}.lean into its lean directory. Use Ruby 3.4, Lean 4.36, rbs-inline, Steep, Rails 8.1.4.1, SQLite and the project test dependencies. The original environment used /workspace/.devtools/activate. Adjust the Scarp 0.3.2 installation path in the disposable copy of batch/env.sh as needed.

Populate the following directories from Git archives of meganemura/sigfactory, including lib, test, sig and CHANGELOG.md. Use the indicated historical commits even when main has moved.

- gate/main at 1f0c526b
- batch/main at 397a1404
- batch/off at 1f0ebe3b
- batch/on at cd70db95ae047825850eb4be21d56c42727a6057 (reachable via claude/project-thread-ogwnfk)

From batch, make copies of main named hold and hashfix. Apply p0 in hold, then copy hold to recover and apply p1 in recover. Copy on to fixed. Run ruby fix.rb and ruby hashfix.rb from batch to reconstruct the isolated counterexample experiments. Run bash apply.sh and bash check.sh. The latter regenerates the parent ledger. Its recorded SHA-256 is 7593a81fd3c826902d33269e3374ab43b4f296dba739918b361743da728b2871. The checks intentionally assert the observed defects on historical revisions. Some Shop boot tests were skipped. Application inputs and installed libraries are external to this branch.
