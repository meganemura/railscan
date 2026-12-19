# frozen_string_literal: true
ENV["SIGFACTORY_CHECKER"] = ARGV.fetch(0)
require "test_helper"
require "json"
require "digest"
Dir.mktmpdir do |root|
  Shop.copy(root,database:true)
  FileUtils.remove_entry(File.join(root,"sig"))
  File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "Sigfactory.types_from_bodies = true" }
  path = "app/models/order.rb"
  file = File.join(root,path)
  File.open(file,"a") do |f|
    f.puts <<~APP
      class Order
        def ranking
          counts = {}
          line_items.each do |row|
            counts[row.sku] ||= 0
            counts[row.sku] += 1
          end
          counts.sort_by { |_key, n| n }.reverse_each do |pair|
            if pair[1] >= 3
              break
            end
          end
        end
        def top_count = ranking&.last&.last
        def top_code = ranking&.last&.first
      end
    APP
  end
  if ENV["KEY_CASE"]
    File.open(file,"a") { _1.puts File.read(File.join(__dir__,"association_keys.txt")) }
  end
  if ENV["COUNT_ONLY"]
    File.open(file,"a") { _1.puts "class Order\n  def next_count = top_count&.succ\n  def first_letter = top_code&.upcase\nend" }
  end
  File.open(file,"a") { _1.puts File.read(File.join(__dir__,"histogram_alias.txt")) } if ENV["ALIAS_CASE"]
  File.open(file,"a") { _1.puts File.read(File.join(__dir__,"histogram_branch.txt")) } if ENV["BRANCH_CASE"]
  File.open(file,"a") { _1.puts File.read(File.join(__dir__,"grouped_keys.txt")) } if ENV["GROUP_CASE"]
  if ENV["POLICY_CASE"]
    policy = File.read(File.join(__dir__,"grouped_policy.txt"))
    access = {"safe"=>"groups[key]&.size","rescue"=>"(groups[key].size rescue nil)","1"=>"groups[key].size"}.fetch(ENV["POLICY_CASE"])
    File.open(file,"a") { _1.puts policy.sub("groups[key].size") { access } }
    File.open(file,"a") { _1.puts File.read(File.join(__dir__,"grouped_pipeline.txt")) } if ENV["PIPELINE_CASE"]
  end
  status,out,err = Shop.sigfactory(root,"rbs")
  raise out+err unless status.zero?
  source = File.read(file)
  rbs = File.join(root,"sig/sigfactory/order.rbs")
  raw = File.read(rbs)
  facts = File.join(root,".sigfactory/facts.json")
  boot = Digest::SHA256.file(facts).hexdigest
  model = JSON.parse(File.read(facts)).fetch("models").find { _1["name"] == "LineItem" }
  snapshot = lambda do |text|
    File.write(rbs,text)
    project = Shop.project(root)
    project.returning_nil(true)
    {detail:(project.call_files([path]).first if ENV["DETAIL_CASE"]),results:project.results([path]).map(&:to_h),calls:project.calls([path]).map(&:to_h),
     diagnostics:project.diagnostics([path]).map { |d,_| [d.line,d.message] },failed:project.failed.keys}
  end
  before = snapshot.call(raw)
  puts JSON.generate(source:,model:,boot:,raw:,before:)
  if ENV["POLICY_CASE"]
    require_relative "grouped_keys"
    fn = Prism.parse(source).value.statements.body.grep(Prism::ClassNode).flat_map { _1.body.body.grep(Prism::DefNode) }.find { _1.name == :grouped }
    raise if GroupedKeys.derive(fn,"Order",model,before[:calls],boot)
    fact = GroupedKeys.derive(fn,"Order",model,before[:calls],boot,normal_only:true) or raise
    proposed = raw.sub(/(def grouped: .* -> )::Array\[untyped\]$/) { $1+fact[:result] }
    after = snapshot.call(proposed)
    puts JSON.generate(fact:,proposed:,after:)
    if ENV["PIPELINE_CASE"]
      require_relative "collection_pipeline"
      facts = CollectionPipeline.solve(source,"Order",model,after[:calls],boot,detail:after[:detail])
      input = proposed.dup
      facts.each do |name,proof|
        next if name == fn.name
        input.sub!(/(def #{name}: .* -> )(?:untyped|::Array\[untyped\])$/) { $1+proof[:result] } or raise name.to_s
      end
      final = snapshot.call(input)
      puts JSON.generate(facts:,input:,final:)
    end
    next
  end
  if ENV["GROUP_CASE"]
    require_relative "grouped_keys"
    fn = Prism.parse(source).value.statements.body.last.body.body.first
    fact = GroupedKeys.derive(fn,"Order",model,before[:calls],boot) or raise
    proposed = raw.sub(/(def grouped: .* -> )::Array\[untyped\]$/) { $1+fact[:result] }
    after = snapshot.call(proposed)
    puts JSON.generate(fact:,proposed:,after:)
    reader = Prism.parse(source).value.statements.body.last.body.body[1]
    first = GroupedKeys.first(reader,fn,"Order",model,after[:calls],boot) or raise
    derived = proposed.sub(/(def first_group: .* -> )untyped$/) { $1+first[:result] }
    final = snapshot.call(derived)
    puts JSON.generate(first:,derived:,final:)
    next
  end
  if ENV["KEY_CASE"]
    require_relative "association_keys"
    fn = Prism.parse(source).value.statements.body.last.body.body.first
    fact = AssociationKeys.derive(fn,"Order",model,before[:calls],boot) or raise
    proposed = raw.sub(/(def counts: .* -> )::Hash\[untyped, untyped\]$/) { $1+fact[:result] }
    raise if proposed == raw
    after = snapshot.call(proposed)
    puts JSON.generate(fact:,proposed:,after:)
    derived = proposed.dup
    extras = {}
    Prism.parse(source).value.statements.body.last.body.body.each do |consumer|
      edge = AssociationKeys.consumer(consumer,fn,fact,"Order",after[:calls]) or next
      extras[consumer.name] = edge
      derived.sub!(/(def #{consumer.name}: .* -> )(?:untyped|::Array\[\[untyped, untyped\]\])$/) { $1+edge[:result] } or raise
    end
    raise unless extras.size == 2
    final = snapshot.call(derived)
    puts JSON.generate(extras:,derived:,final:)
    next
  end
  require_relative "histogram"
  if ENV["BRANCH_CASE"]
    require_relative "histogram_alias"
    classes = Prism.parse(source).value.statements.body
    fn = classes.last.body.body.first
    producer = classes[-2].body.body.first
    fact = HistogramAlias.derive(fn,producer,"Order",model,before[:calls],boot,standard_tuple:true,recompute:true) or raise
    proposed = raw.sub(/(def conditional_count: .* -> )untyped$/) { $1+fact[:result] }
    after = snapshot.call(proposed)
    puts JSON.generate(fact:,proposed:,after:)
    next
  end
  if ENV["ALIAS_CASE"]
    require_relative "histogram_alias"
    all = Prism.parse(source).value.statements.body.grep(Prism::ClassNode).flat_map { _1.body.body.grep(Prism::DefNode) }
    producer = all.find { _1.name == :ranking }
    sparse = model.merge("attributes"=>model["attributes"].reject { _1["name"] == "sku" })
    proposed = raw.dup
    facts = {}
    all.each do |method|
      next unless [:tagged_count,:changed_count,:appended_count].include?(method.name)
      fact = HistogramAlias.derive(method,producer,"Order",sparse,before[:calls],boot,standard_tuple:true,recompute:!!ENV["RECOMPUTE"]) or next
      facts[method.name] = fact
      proposed.sub!(/(def #{method.name}: .* -> )untyped$/) { $1+fact[:result] } or raise
    end
    expected = ENV["RECOMPUTE"] ? [:tagged_count,:changed_count,:appended_count] : [:tagged_count]
    raise facts.keys.inspect unless facts.keys == expected
    after = snapshot.call(proposed)
    puts JSON.generate(facts:,proposed:,after:)
    next
  end
  if ENV["COUNT_ONLY"]
    methods = Prism.parse(source).value.statements.body.grep(Prism::ClassNode).flat_map { _1.body.body.grep(Prism::DefNode) }
    producer = methods.find { _1.name == :ranking }
    sparse = model.merge("attributes"=>model["attributes"].reject { _1["name"] == "sku" })
    raise if Histogram.derive(producer,"Order",sparse,before[:calls],boot)
    fn = methods.find { _1.name == :top_count }
    fact = Histogram.count_read(fn,producer,"Order",sparse,before[:calls],boot) or raise
    proposed = raw.sub(/(def top_count: .* -> )untyped$/) { $1+fact[:result] }
    after = snapshot.call(proposed)
    puts JSON.generate(fact:,proposed:,after:)
    next
  end
  fn = Prism.parse(source).value.statements.body.last.body.body.first
  fact = Histogram.derive(fn,"Order",model,before[:calls],boot) or raise
  proposed = raw.sub(/(def ranking: .* -> )::Array\[\[untyped, untyped\]\]$/) { $1+fact[:result] }
  raise if proposed == raw
  after = snapshot.call(proposed)
  puts JSON.generate(fact:,proposed:,after:)
end
