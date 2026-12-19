# Search observation after projection

After both steps in extended_cuts.md, run:

    bash verification/derive/peer6/m7/search_sites.sh tmp/r91/bypass14

search_sites.json SHA256 db1c4072b41dba897b9a919d3bee214282dc29448844d41198b84cd5ea48c1b5.

In the isolated source load, check the 23 Search RBS rows (including private
initialize) for fixed positional shape, visibility, lexical owner, original
name, line, path and source digest. This extends observation from 20/57
to 31/68 with 37 still unknown. No application boot or new slot claims.

SearchSites.surviving connects re-parsed survivors in each accepted scenario
to their original evidence and excludes paths to revoked nodes. The suite
also rejects 69 individual substitutions of visibility, presence and signature.
Evidence describes the original load. Carrying it forward assumes stability of
unaffected sites, completeness of cuts and edges, faithful extraction, reflection,
visibility checks and RBS decoding. No guarantee of the values returned by
those methods follows solely from this theorem.
