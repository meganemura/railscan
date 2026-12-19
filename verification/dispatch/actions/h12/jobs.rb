require "digest"
require "json"
out,base=ARGV
held=ENV.fetch("HOLD","").split(",")
root="#{out}/sig/sigfactory"
rows=[]
pins={"prefill_page_cache_job"=>"93100e2a3b384f7a4350d80bc21fc14869b36dd84313f5f306414baee8045e07","refill_story_page_cache_job"=>"ecb2688f979601c1d995f2ec978cccb41ef79b30d36f5a5c4a25c8c8b9918994"}
pins.each{|job,digest|raise unless Digest::SHA256.file("#{out}/app/jobs/#{job}.rb").hexdigest==digest}
changes=[
  ["active_job/enqueuing/class_methods","perform_later","(instance | false)",%w[direct_job enqueue ordinary_constructor]],
  ["active_job/core","set","self",%w[instance_set]],
  ["active_job/core/class_methods","set","::ActiveJob::ConfiguredJob[instance]",%w[class_set]],
  ["active_job","self.perform_all_later","nil",%w[bulk]],
  ["active_job/enqueue_after_transaction_commit/active_job_methods","perform_all_later","nil",%w[deferred_bulk]],
  ["prefill_page_cache_job","paths","::Array[::String]",%w[route_strings ordinary_array]],
  ["prefill_page_cache_job","perform","nil",%w[bulk deferred_bulk standard_entry]],
  ["refill_story_page_cache_job","perform","nil",%w[topic_relation ordinary_batches no_nonlocal_exit]]
]
changes.group_by(&:first).each do |file,group|
  src=File.read("#{base}/#{file}.rbs")
  group.each do |_,name,type,needs|
    pattern=/^(  def #{Regexp.escape(name)}: .* -> )(?:untyped|::Array\[untyped\])$/
    raise file unless src.scan(pattern).one?
    active=(needs & held).empty?
    src.sub!(pattern){$1+type} if active
    rows<<{file:,name:,type:,needs:,active:}
  end
  if file=="active_job" && !held.include?("class_set")
    src<<"\nclass ::ActiveJob::ConfiguredJob[Job]\n"
    if (held & %w[enqueue ordinary_constructor]).empty?
      src<<"  def perform_later: (*untyped, **untyped) ?{ (Job) -> untyped } -> (Job | false)\n"
    else
      src<<"  def perform_later: (*untyped, **untyped) ?{ (untyped) -> untyped } -> untyped\n"
    end
    src<<"end\n"
  end
  File.write("#{root}/#{file}.rbs",src)
end
File.write("#{out}/job-flow.json",JSON.pretty_generate({pins:,rows:,held:,configured_later:%w[class_set enqueue ordinary_constructor],verified:false}))
