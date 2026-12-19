# frozen_string_literal: true
require_relative "keys"

root,input,out = ARGV
Dir.mkdir(out)
file = File.realpath("#{input}/keys.json")
keys = JSON.parse(File.read(file))
prior = keys.fetch("arms").first
rows = Inventory.sources(root)
ids = rows.flat_map do |r|
  (0..r[:params].size).map { JSON.generate([*r.values_at(:key,:path,:sha,:site),_1]) }
end
raise unless ids == prior["actual"].map(&:first)
schema = File.read("#{root}/db/schema.rb")
raise unless Digest::SHA256.hexdigest(schema) == keys.fetch("schema_sha")
types = {"string"=>"::String","float"=>"::Float","bigint"=>"::Integer","integer"=>"::Integer"}
counts = rows.map { _1[:key] }.tally
plans = rows.filter_map do |r|
  method = r[:node]
  next unless counts[r[:key]] == 1 && Prism::SelfNode === method.receiver && r[:params].empty?
  next unless Prism::StatementsNode === method.body && method.body.body.one?
  call = method.body.body.first
  next unless Prism::CallNode === call && call.name == :to_h && !call.block &&
    !call.arguments && !call.safe_navigation?
  pluck = call.receiver
  next unless Prism::CallNode === pluck && pluck.name == :pluck && !pluck.block && !pluck.receiver
  args = pluck.arguments&.arguments
  next unless args&.size == 2 && args.all? { Prism::SymbolNode === _1 }
  name = r[:key].first.delete_prefix("::")
  src = File.read("#{root}/#{r[:path]}")
  classes = Prism.parse(src).value.statements.body.grep(Prism::ClassNode)
  next unless classes.one? && classes.first.constant_path.slice == name &&
    classes.first.superclass&.slice == "ApplicationRecord" &&
    classes.first.body.body.any? { |m| Prism::DefNode === m && m.location.start_offset == r[:site][1] } &&
    !src.match?(/self\.table_name|private_class_method/)
  table = ActiveSupport::Inflector.tableize(name)
  tables = schema.scan(/^  create_table "#{Regexp.escape(table)}".*?^  end$/m)
  next unless tables.one?
  cols = args.map do |arg|
    lines = tables.first.lines.filter_map do |line|
      line.match(/^    t\.(\w+) "(#{Regexp.escape(arg.unescaped)})"(, null: false)?$/)
    end
    next unless lines.one? && types.key?(lines.first[1])
    m = lines.first
    {requested:arg.unescaped,name:m[2],sql:m[1],nonnull:!!m[3],table:tables.first.split('"')[1]}
  end
  next if cols.include?(nil)
  {slot:JSON.generate([*r.values_at(:key,:path,:sha,:site),0]),table:table,left:cols.first,right:cols.last}
end
raise if plans.empty?
base = File.read("#{input}/arm0.rbs")
deps = %w[schema pluck to_h dispatch]
arms = [nil,*deps].map.with_index do |withdraw,i|
  text = base + plans.filter_map do |p|
    next if withdraw
    owner,_,name = JSON.parse(p[:slot]).first
    pair = p.values_at(:left,:right).map { types.fetch(_1[:sql]) + (_1[:nonnull] ? "" : "?") }
    "class #{owner}\n  def self.#{name}: () -> ::Hash[#{pair.join(", ")}]\nend\n"
  end.join
  File.write("#{out}/arm#{i}.rbs",text)
  index = Keys.parse(text)
  actual = ids.map do |id|
    key,_,_,_,slot = JSON.parse(id)
    [id,index[key]&.fetch(slot)]
  end
  raise unless actual.count(&:last) == index.values.sum(&:size)
  p [withdraw,actual.count(&:last),index.size]
  {available:deps-[withdraw],actual:actual}
end
["::Hash[::Float, ::String]","::Hash[::String, ::Float?]"].each do |t|
  bad = arms.first[:actual].map(&:dup)
  bad.assoc(plans.first[:slot])[1] = t
  arms << arms.first.merge(actual:bad)
end
arms << arms.first.merge(available:[])
path = "#{out}/pairs.json"
# Exclude every projection-dependent declaration, including earlier stages.
origin = keys.fetch("prior").fetch("base").fetch("actual")
wanted = origin.filter_map { |id,t| JSON.parse(id).first if t }.uniq
src = File.read("#{out}/arm0.rbs")
retained = RBS::Parser.parse_signature(src).last.filter_map do |d|
  m = d.members.first
  d.location.source if wanted.include?([d.name.to_s,m.kind.to_s,m.name.to_s])
end
rollback = retained.join("\n") + "\n"
File.write("#{out}/no_schema.rbs",rollback)
index = Keys.parse(rollback)
without = ids.map do |id|
  key,_,_,_,slot = JSON.parse(id)
  [id,index[key]&.fetch(slot)]
end
raise unless without == origin
withdrawn = {available:(deps+prior.fetch("available")).uniq-["schema"],actual:without}
p ["all projections withdrawn",without.count(&:last)]
File.write(path,JSON.generate({prior:prior,plans:plans,arms:arms,withdrawn:withdrawn}))
log,ok = Open3.capture2("bash","#{__dir__}/joint_lean.sh",path,"pairs",file)
File.write("#{out}/audit.log",log)
raise log unless ok.success? && JSON.parse(log.lines.last) == [true]*5+[false]*3+[true,false]
puts log.lines.last
