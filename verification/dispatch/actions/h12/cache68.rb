load File.join(__dir__,"interval65.rb")
root = ARGV.fetch(0)
held = ENV.fetch("HOLD","").split(",") | JSON.parse(File.read("#{root}/connection55-proof.json")).fetch("held")
rules = {
  aggregates: %w[cache_fetch isolated_aggregate_key stable_serialization no_aggregate_mutation adapter standard_exec_query numeric_stddev float_stddev integer_sums numeric_flags standard_symbolize],
  commenters: %w[cache_fetch isolated_list_key stable_serialization no_list_mutation ordinary_user_ids standard_exec_query adapter numeric_stddev projected_aliases numeric_sql operations_supported stable_collection_dispatch],
  check: %w[user_input ordinary_id no_lookup_override]
}
ok = rules.transform_values { |ds| !held.intersect?(ds) }
ok[:check] &&= ok[:commenters]
path = "#{root}/sig/sigfactory/flagged_commenters.rbs"
text = File.read(path)
if ok[:aggregates]
  result(text,"aggregates","{ stddev: ::Float?, sum: ::Integer?, avg: ::Float?, n_comments: ::Float?, n_commenters: ::Integer }")
  %w[stddev_sum_flags avg_sum_flags].each { |key| result(text,key,"::Float") }
end
row = "{ username: ::String?, rank: ::Integer, sigma: (::Integer | ::Float)?, n_comments: ::Integer, n_stories: ::Integer, n_flags: ::Integer, average_flags: (::Integer | ::Float), stddev: ::Integer, percent_flagged: ::Float }"
result(text,"commenters","::Hash[::Integer, #{row}]") if ok[:commenters]
if ok[:check]
  text.sub!("untyped showing_user","::User showing_user") or raise
  result(text,"check_list_for","(#{row})?")
end
File.write(path,text)
File.write("#{root}/cache68-proof.json", JSON.pretty_generate({held:,rules:,ok:,requires:"interval65-proof.json",row:}))
