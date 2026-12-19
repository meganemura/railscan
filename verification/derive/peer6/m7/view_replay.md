# Conditional view interfaces

Use the pinned inputs from attribute_replay.md through register_path.rb.
Run the following at repository root with fresh output directories.

```sh
d=verification/derive/peer6/m7
bash "$d/view_replay.sh" tmp/r91 tmp/r91/compact tmp/r91/render tmp/r91/views
```

The script downloads pinned public Rails sources and two locked gems.
The final signature tree is views/request/sig. The per-projection record
views/request/view.json contains provider, context and original signature.
The complete denominator is views/audit/ledger.json including held methods.
Views are repeated use sites. Their counts must stay separate from the
943 authored slots. Count required, optional, rest and keyword parameters
and return types. The same convention excludes block internals at all stages.
A bot rest argument is uncredited. A fully covered row need not have a
typed block. No application signature is supplied manually.

|Stage|Conditional slots out of 3733|
|---|---:|
|Input interfaces|0|
|Existing authored contracts|1164|
|Action View normal exits|1359|
|Turbo and Importmap terminal calls|1659|
|Action Text and controller helpers|1799|
|Request contracts|1874|

The 16 interfaces contain 1501 declarations across 101 method names.
There are 487 full, 762 partial and 252 uncovered rows. 85 providers
account for all changes. Unknown configuration accessors, flash, cookies,
cache and arbitrary output buffers are held. Most missing parameters
belong to open forwarding signatures. The original 613 authored definitions
and 616 branches remain independent of the view count.

## What the checks mean

* ViewProjection.transport requires a normal call to resolve to the
  provider under the same input assumptions. The helper list is only
  a coverage check. It does not prove the receiver or method identity.
  The initial use of object stringification for blocks rejected all 539
  eligible declarations. RBS structural equality repairs the comparison.
* ViewApi checks normal exits for the selected public contracts. ViewChain
  propagates a result only across agreeing alternatives. An unknown action
  branch removes the result for both the action and the refresh wrapper.
  These guarantees depend on the extracted tails being complete, ordinary
  dispatch, standard buffers and no nonlocal transfer from blocks.
* ViewRequest checks a finite request model. The policy predicate returns
  a policy object or nil. Its spelling cannot establish a Boolean result.
* Whole checks all 1501 effective interface declarations after emission.
  It does not prove the Ruby parser, RBS decoder, request configuration,
  dependency coverage or correspondence with the product.
* FixtureHead separately validates a nonempty first element under a stable
  fixture binding, successful setup, standard access and faithful decoding.
  The 17 test call sites are excluded from the interface and authored gains.
  The fixture and validation proofs have distinct premises.

## Simulated withdrawal

```sh
ruby "$d/view_cut.rb" tmp/r91/views/request tmp/r91/allcut
ruby "$d/view_audit.rb" tmp/r91/compact tmp/r91/allcut tmp/r91/allcheck
ruby "$d/view_cut.rb" tmp/r91/views/request tmp/r91/onecut '::BooksHelper#book_toc_tag'
ruby "$d/view_audit.rb" tmp/r91/compact tmp/r91/onecut tmp/r91/onecheck
```

Both cuts keep the first controller in the context set. Removing all its
coverage evidence retains 129/3733 slots. Removing only one method's
evidence retains 1861/3733 slots. The projections are shared, so one missing
context affects every shared interface that requires it. Each cut starts
from the fixed accepted ledger, taking prior API shape checks as premises.
No change is made to the authored source contracts.
