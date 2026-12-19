# frozen_string_literal: true
require_relative "inventory"
require "open3"
require "active_support/inflector"

root,chain,out = ARGV
Dir.mkdir(out)
files = %w[nav pages graphs actions pairs keys].map { File.realpath("#{chain}/#{_1}/#{_1}.json") }
prior = JSON.parse(File.read(files.first)).fetch("arms").first.fetch("actual")
schema = File.read("#{root}/db/schema.rb")
raise unless Digest::SHA256.hexdigest(schema) == JSON.parse(File.read(files.last)).fetch("schema_sha")
base = File.read("#{chain}/nav/arm0.rbs")
rows = Inventory.sources(root)
def slots_for(r)
  (0..r[:params].size).map { JSON.generate([*r.values_at(:key,:path,:sha,:site),_1]) }
end
raise unless rows.flat_map { slots_for(_1) } == prior.map(&:first)
counts = rows.map { _1[:key] }.tally
plans = rows.filter_map do |r|
  next unless r[:key].take(2) == ["::Story",:instance] && counts[r[:key]] == 1 && r[:params] == ["user"]
  body = r[:node].body
  next unless Prism::StatementsNode === body && body.body.one?
  expr = body.body.first
  next unless Prism::CallNode === expr && expr.name == :exists? && !expr.block && !expr.safe_navigation? &&
    Prism::ConstantReadNode === expr.receiver && expr.arguments&.arguments&.one?
  hash = expr.arguments.arguments.first
  next unless Prism::KeywordHashNode === hash && hash.elements.size == 2 &&
    hash.elements.all? { Prism::AssocNode === _1 && Prism::SymbolNode === _1.key }
  foreign,owner = hash.elements
  next unless foreign.value.slice == "user.id" && owner.value.slice == "id" &&
    Prism::LocalVariableReadNode === foreign.value.receiver &&
    foreign.key.unescaped == "user_id" && owner.key.unescaped == "story_id"
  model = expr.receiver.slice
  table = ActiveSupport::Inflector.tableize(model)
  source = "app/models/#{ActiveSupport::Inflector.underscore(model)}.rb"
  src = File.read("#{root}/#{source}")
  classes = Prism.parse(src).value.statements.body.grep(Prism::ClassNode)
  next unless classes.one? && classes.first.constant_path.slice == model &&
    classes.first.superclass&.slice == "ApplicationRecord" && !src.include?("self.table_name")
  facts = classes.first.body.body.map(&:slice)
  tables = schema.scan(/^  create_table "#{Regexp.escape(table)}".*?^  end$/m)
  next unless tables.one? && %w[user story].all? { |a|
    facts.include?("belongs_to :#{a}") && tables.first.lines.include?("    t.bigint \"#{a}_id\", null: false\n")
  }
  arg,ret = slots_for(r)
  {name:r[:key].last,arg:arg,ret:ret,parameter:r[:params].first,
    receiver:foreign.value.receiver.slice,foreign:foreign.key.unescaped,owner:owner.key.unescaped,
    model:model,table:table,source:source,sha:Digest::SHA256.hexdigest(src)}
end
raise if plans.empty?
calls = []
rows.each do |r|
  r[:node].body&.breadth_first_search do |n|
    if Prism::CallNode === n && plans.any? { _1[:name] == n.name }
      calls << [r[:path],r[:sha],r[:site],n.location.start_offset,n.slice]
    end
    false
  end
end
method = rows.find { _1[:key] == ["::StoriesController",:instance,:load_user_votes] }
raise unless Digest::SHA256.hexdigest(method[:node].slice) ==
  "742e62ead872c36cc6ae90d0db8189f367787f84e49d4acc2bb4f8d6170032b1"
guard = method[:node].body.body.first
raise unless guard.predicate.slice == "@user"
statements = guard.statements.body
prefixes = statements.take(4).map { [_1.name,_1.location.start_offset] }
raise unless statements[3,2].map { _1.arguments.arguments.first.slice } == calls.map(&:last)
probes = [
  [%w[keep keep keep keep],[true,true]],
  [%w[unknown keep keep keep],[false,false]],
  [%w[keep clear keep keep],[false,false]],
  [%w[keep keep unknown keep],[false,false]],
  [%w[keep keep keep clear],[true,false]]
].map { |ops,expected| {effects:ops,expected:expected} }
deps = %w[association schema exists? dispatch]
arms = [nil,*deps].map.with_index do |drop,i|
  text = drop ? "" : plans.map { |p| "class ::Story\n  def #{p[:name]}: (::User) -> bool\nend\n" }.join
  File.write("#{out}/arm#{i}.rbs",base+text)
  added = {}
  RBS::Parser.parse_signature(text).last.each do |d|
    m = d.members.first
    raise unless d.name.to_s == "::Story" && m.kind == :instance && !m.visibility &&
      d.members.one? && m.overloads.one? && !m.overloading?
    mt = m.overloads.first.method_type
    raise unless !mt.block && mt.type_params.empty? && mt.type.required_positionals.one? &&
      mt.type.param_to_s == "::User"
    p = plans.find { _1[:name] == m.name }
    raise if added.key?(p[:arg])
    added[p[:arg]] = mt.type.param_to_s
    added[p[:ret]] = mt.type.return_type.to_s
  end
  actual = prior.map { |id,t| [id,t || added.delete(id)] }
  raise unless added.empty?
  p [drop,actual.count(&:last)]
  {available:deps-[drop],actual:actual}
end
arms << arms.first.merge(available:deps-["association"])
bad = arms.first[:actual].map(&:dup)
bad.assoc(plans.first[:arg])[1] = "::User?"
arms << arms.first.merge(actual:bad)
path = "#{out}/predicates.json"
File.write(path,JSON.generate({probes:probes,prefixes:prefixes,plans:plans,calls:calls,arms:arms}))
log,ok = Open3.capture2("bash","#{__dir__}/joint_lean.sh",path,"predicates",*files)
File.write("#{out}/audit.log",log)
raise log unless ok.success? && JSON.parse(log.lines.last) == [true]*5+[false]*3
puts log.lines.last
