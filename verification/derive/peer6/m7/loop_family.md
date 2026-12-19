# RBS inheritance boundary

    bash verification/derive/peer6/m7/loop_family.sh tmp/r91/family1

    93817f748bbdeaec8f06694a91b5bf667b8093a81c0c7ddfa2f30bd37610308c  extend.json
    90bdd9ead693d4a1ade463871309e1e212b4f0efc7d51abb781b0463a7c94d1f  singleton.json

Each of five receiver classes has a synthetic child and grandchild.
RBS 4.3.0 DefinitionBuilder gives 15 effective singleton signatures
both when extending the declaring module and when writing a direct
singleton declaration. Removal of one family removes exactly three.
The five observed base receivers therefore justify zero whole-family
exports in this experiment. Do not consume live5.rbs as a general contract.

An initial check equating the RBS origin with each receiver incorrectly
rejected even a fully witnessed inherited singleton. Inherited signatures
retain the root origin. The revised gate checks the root declaration and
the individual receiver separately. Synthetic complete evidence passes
and each of 30 individual losses fails. No synthetic descendant is counted
as an observation.

LoopFamily.every proves every listed effective row in an accepted family
has matching receiver evidence and model return membership. The closed
bit is a premise, including completeness of subclasses, extensions and
later dynamic dispatches. It cannot be inferred from this finite scan.
Evidence authenticity and the mapping to the particular model run remain
external. An unresolved family requires withholding the declaration or
limiting its use to proven calls without global installation.

## Limited use without global installation

    bash verification/derive/peer6/m7/loop_site.sh tmp/r91/siteprobe1

    0631018ad7220749a4760c30794be3969cc7152fb1760b384b4f0b143635f366  sites.json
    72e040e726bbecd08028a9848a3ff02494b8f55bc7027e0402bf9ee949783c62  extend.tsv and singleton.tsv

The 25 synthetic expressions are independent syntax inputs, not a program
executed in sequence. Both encodings yield the same five conditional
call signatures. Twenty cases with unverified descendants, dynamic receivers
or untyped inputs are withheld. Duplicate rows are rejected. The sidecar
does not install inherited signatures. The resolved bit asserts the exact
singleton set of runtime receivers at that site under stable constant lookup.
The fixture observes those receivers and dispatch in one Ruby process.
LoopSite.localResult checks an exact effective row and model result given
this evidence. It cannot justify reusing the bit for an arbitrary source
expression or an execution after rebinding. No application slot credit.
