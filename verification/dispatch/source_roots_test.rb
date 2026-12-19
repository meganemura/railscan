# Both inventories can lose the same root or omit a whole subtree.
require_relative "source_roots"
files = {b: "class B < A; end", a: "class A < Base; end", base: "class Base < Framework::C; end"}
roots = %w[::A ::B ::Base]
files.to_a.permutation.each { |pairs| raise unless SourceRoots.inventory(pairs.to_h, "Base").sort == roots }
raise unless SourceRoots.inventory(files.merge(c: "class B; end"), "Base") == :ambiguous
raise unless SourceRoots.inventory(files.merge(c: "class C < factory(); end"), "Base") == :unsupported
raise unless SourceRoots.inventory(files.merge(c: "class"), "Base") == :invalid_source
raise unless SourceRoots.inventory({}, "Base") == :missing_base
puts "source inventory ok"
