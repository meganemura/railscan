require "digest"
require "json"
require "prism"
root = ARGV.fetch(0)
file = "app/helpers/traffic_helper.rb"
source = File.read("#{root}/#{file}")
tree = Prism.parse(source)
raise unless tree.success?
pins = {}
tree.value.breadth_first_search do |n|
  pins[n.name] = Digest::SHA256.hexdigest(n.slice) if Prism::DefNode === n
  false
end
holds = ENV.fetch("HOLD","").split(",")
conn = JSON.parse(File.read("#{root}/connection55-proof.json"))
holds |= conn.fetch("held")
# SQLite ordinary table leaf cells are disjoint and occupy at least one
# byte each. The inner GROUP BY reduces each period to at most one row.
# No count after the join. See sqlite.org/limits.html, fileformat2.html.
bound = (2**32 - 2) * 65536 * (1 + 10 + 20)
raise unless bound < 2**63
shared = %w[adapter synchronous_select sqlite ordinary_btree_tables ordinary_interpolation standard_result_conversion stable_dispatch]
rules = {
  traffic_range: ["7c4b79a241407d1a06180da955af7f8584766d82db78bf1464eb0f1479c70860",
                  "[::Integer?, ::Integer?]",shared + %w[outer_min_max_no_group distinct_labels ordered_values]],
  current_activity: ["2ee2b9bc8d3281a0f4920c6b4e50f2b299548c7f82f1df7152974c76324b8c00",
                     "::Integer",shared + %w[scalar_counts_no_group pair_second]],
  cache_traffic!: ["f17209e84cceb1f0dee02c6e278d2f8d78034320aba86995134febe95456d4cb",
                   nil,%w[sole_intensity_entry stable_period_length]],
  current_intensity: ["85363676cc57ff839ce7902cbaf58a7eb7d857a6a1dc1b81fb051b67a3fb6118",
                      "(::Integer | ::Float)",%w[standard_numeric sort_three round_without_digits]]
}
if holds.include?("ordinary_btree_tables")
  shared_names = %i[traffic_range current_activity]
  shared_names.each do |key|
    rule = rules.fetch(key)
    rule[1] = rule[1].gsub("::Integer","(::Integer | ::Float)")
    rule[2] = (rule[2] - ["ordinary_btree_tables"]) + ["sqlite_real_fallback"]
  end
end
ok = rules.to_h { |k,(pin,_,deps)| [k, pins[k]==pin && !holds.intersect?(deps)] }
inputs = ok[:traffic_range] && ok[:cache_traffic!] && ok[:current_intensity]
ok[:current_intensity] &&= inputs && ok[:current_activity]
text = File.read("tmp/pre-traffic59.rbs")
rules.each do |k,(_,type,_)|
  next unless ok[k] && type
  text.sub!(/(def self\.#{k}: .* -> )untyped$/) { $1 + type } or raise
end
if inputs
  arg = rules.fetch(:traffic_range)[1].delete_prefix("[").split(", ").first
  text.sub!("untyped low, untyped high","#{arg} low, #{arg} high") or raise
end
File.write("#{root}/sig/sigfactory/traffic_helper.rbs", text)
File.write("#{root}/traffic59.json",JSON.pretty_generate({file:,bound:,pins:,rules:,holds:,ok:,inputs:,source: Digest::SHA256.hexdigest(source)}))
p [ok,inputs]
