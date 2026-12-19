# Search and attribute projection

From the repository root on Lobsters 264d5897677300c3bea944ac4e6aa5fa54bf1d62
use Ruby 3.4.8, Prism 2.1.0, RBS 4.3.0, ActiveRecord/Model/Support 8.1.4.1,
sqlite3 2.10.2, Lean 4.36, a fresh output directory and the locked gem.

    d=verification/derive/peer6/m7
    bash "$d/search_bundle.sh" tmp/r91/bypass12 tmp/r48/parslet-2.0.0.gem

Expected SHA256

    e2724c039f03d7517440d1d60ff8b5625fcf235ed0a6abe53c77d05948bbe08a  search_bundle.rbs
    8a1ae8aac3cb863d0c0f3d9b1c21fc00115d4d30a45c8076f588fe88bbf85250  search_names.json
    6c91d1e2e8e242c56f8472c218c50d407561a8241bcaa4bee1df79d8d5e04939  bundle.json

Inputs exclude previous proposed type files. See reader_paths.md,
search_exit.md and attribute_sites.md for each contract and limitation.
The projection combines 30 of 33 ordinary macro readers, 22 of 22 reader
and writer declarations from 11 virtual attributes, and 5 of 5 deliberately
selected existing methods. The 57 declarations do not measure application
coverage. The three frame-only results stay out. The 22 declarations do not
overlap the historical candidate in the separate comparison.

Re-reading only the concatenation succeeded but standalone validation
failed on eight names. Add four class headers from the application and
seven external headers including three containing modules. NameClosure
checks provider order and dependency cuts. Removing parslet loses both
its module and nested Slice. These are nominal references only. No claim
about complete ancestors, external methods or nominal subtyping. Do not
install these headers over product signatures. Validate the isolated file.

Bundle.unique and preserves check owner/name keys, overload list and
membership on both sides. Bundle.compose transports a supplied predicate
from components. It does not establish that all their assumptions hold
simultaneously in Ruby. 171 negative controls replace signatures, drop
one row or introduce a duplicate. Parsing and normalization remain trusted.
For example, the offset path assumes a stable reader and correct dispatch.
The paired assignment assumes no interference. Neither is verified for an
arbitrary booted app. No product export or safe rename follows.
