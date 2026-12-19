require "digest"
require "json"
root = ARGV.fetch(0)
file = "app/models/comment_vote_hydrator.rb"
pin = Digest::SHA256.file("#{root}/#{file}").hexdigest
raise unless pin == "a747ceafa52f8b1c4fdf3fcf4d032a321c443e16337ff4cc5aa6d31fb9a074dc"
held = ENV.fetch("HOLD","").split(",")
rules = {
  normal_yield: %w[no_nonlocal_block_exit standard_integer_times],
  window: %w[stable_dispatch sole_window_constructor story_id_match_count_integer no_ivar_writes],
  index: %w[stable_dispatch integer_window_index],
  elements: %w[stable_dispatch ordinary_comment_array_or_relation comment_or_nil_after_alias_writes integer_outer_index closed_hydrate_inputs no_ivar_writes],
  delegates: %w[stable_dispatch ordinary_comment_array_or_relation standard_delegate ungrouped_relation ordinary_delegate_arguments no_ivar_writes]
}
ok = rules.transform_values { |ds| !held.intersect?(ds) }
paths = %w[comment_vote_hydrator.rbs comment_vote_hydrator/story_thread_window.rbs]
outer,inner = paths.map { |path| File.read("tmp/pre-window62/#{path}") }
def result(text,name,type)
  text.sub!(/(def #{Regexp.escape(name)}: .* -> )untyped$/) { $1 + type } or raise name
end
if ok[:window]
  inner.sub!("untyped hydrator, untyped from, untyped size","::CommentVoteHydrator hydrator, ::Integer from, ::Integer size") or raise
  inner.sub!("  @looped:", "  @hydrator: ::CommentVoteHydrator\n  @size: ::Integer\n  @from: ::Integer\n  @looped:") or raise
  %w[size length].each { |name| result(inner,name,"::Integer") }
  result(inner,"empty?","bool")
  result(inner,"each","::Integer") if ok[:normal_yield]
end
inner.sub!("untyped index","::Integer index") if ok[:index]
if ok[:delegates]
  %w[length size].each { |name| result(outer,name,"::Integer") }
  %w[empty? any?].each { |name| result(outer,name,"bool") }
end
if ok[:elements]
  outer.sub!("untyped index","::Integer index") or raise
  outer.sub!("untyped comment)","::Comment? comment)") or raise
  result(outer,"hydrate","::Comment?")
  [outer,inner].each do |text|
    next if text.equal?(inner) && !(ok[:window] && ok[:index])
    %w[`[]` first last].each { |name| result(text,name,"::Comment?") }
  end
end
paths.zip([outer,inner]).each { |path,text| File.write("#{root}/sig/sigfactory/#{path}",text) }
File.write("#{root}/window62-proof.json", JSON.pretty_generate({file:,pin:,rules:,ok:,held:}))
