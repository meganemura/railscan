require "active_record"
require "prism"
require "json"
require "digest"
raise unless ActiveRecord::VERSION::STRING == "8.1.4.1"
dir = ARGV.fetch(0)
root = "verification/targets/lobsters"
def pin(file,sha)
  raw = File.read(file)
  raise file unless Digest::SHA256.hexdigest(raw) == sha
  raw
end
schema = pin("#{root}/db/schema.rb","4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10")
sources = JSON.parse(pin("#{dir}/lobsters.json","e0b7b4a30828285fe1e9d426348e2ffc129ea44497ef2b2538fb00a57b2f8aa4"))
models = {}
sources.each do |path,sha,_|
  parsed = Prism.parse(pin("#{root}/#{path}",sha))
  raise unless parsed.success?
  parsed.value.statements.body.grep(Prism::ClassNode).each do |c|
    next unless c.superclass&.slice == "ApplicationRecord"
    models[c.constant_path.slice] = [c.body&.body || [],path,sha]
  end
end
rows = []
skips = []
models.each do |owner,(body,path,sha)|
  body.grep(Prism::CallNode).select { |n| n.name == :has_many }.each do |node|
    line = node.location.start_line
    skip = ->(why) { skips << [owner,line,why] }
    sym,*args = node.arguments.arguments
    next skip.call("shape") unless !node.block && !node.receiver && Prism::SymbolNode === sym
    name = sym.unescaped
    opts = Prism::KeywordHashNode === args.last ? args.pop.elements.to_h { |pair| [pair.key.unescaped,pair.value] } : {}
    next skip.call("through") if opts.key?("through")
    next skip.call("scope") unless args.empty?
    next skip.call("option") unless (opts.keys - %w[dependent inverse_of class_name foreign_key autosave]).empty?
    next skip.call("dynamic") unless opts.values.all? { |v| %i[string_node symbol_node true_node false_node nil_node].include?(v.type) }
    target = opts["class_name"]&.unescaped || name.classify
    key = opts["foreign_key"]&.unescaped || owner.foreign_key
    table = schema.split(%Q{create_table "#{target.tableize}",},2)[1]&.split("\n  end",2)&.first
    next skip.call("schema") unless table && models.key?(target) && !table.lines.first.include?("id:") &&
      table.match?(/^    t\.(bigint|integer) "#{Regexp.escape(key)}"/)
    next skip.call("primary") if models[target].first.any? { |n| n.slice.start_with?("self.primary_key") }
    ids = "#{name.singularize}_ids"
    names = [name,"#{name}=",ids,"#{ids}="]
    next skip.call("override") unless (names & body.grep(Prism::DefNode).map { |m| m.name.to_s }).empty?
    rows << {owner:,target:,name:,names:,key:,path:,sha:,line:,source:node.slice}
  end
end
p [rows.size,skips.map(&:last).tally]
File.write("#{dir}/many_skips.json",JSON.generate(skips))
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
rows.flat_map { |r| r.values_at(:owner,:target) }.uniq.each do |n|
  raise n if Object.const_defined?(n,false)
  klass = Object.const_set(n,Class.new(ActiveRecord::Base))
  ActiveRecord::Base.connection.create_table(klass.table_name) do |t|
    rows.select { |r| r[:target] == n }.map { |r| r[:key] }.uniq.each { |k| t.integer k }
  end
end
rows.each do |r|
  klass = Object.const_get(r[:owner])
  klass.has_many r[:name].to_sym, class_name: r[:target], foreign_key: r[:key], inverse_of: false
end
rows.each do |r|
  klass = Object.const_get(r[:owner])
  target = Object.const_get(r[:target])
  owner = klass.new
  get, set, ids, set_ids = r[:names]
  reflection = klass.reflect_on_association(get.to_sym)
  raise r.inspect unless reflection.klass == target && reflection.foreign_key == r[:key] && reflection.association_primary_key == "id"
  raise r.inspect unless r[:names].all? { |m| owner.method(m).owner == klass.send(:generated_association_methods) }
  r[:binding] = owner.method(get).owner.name
  proxy = owner.public_send(get)
  raise unless ActiveRecord::Associations::CollectionProxy === proxy
  proxy.build
  raise r.inspect unless owner.public_send(ids) == [nil]
  owner.public_send(set, [])
  owner.save!(validate:false)
  item = target.create!
  raise r.inspect unless owner.public_send(set_ids,[item.id]) == [item] && owner.public_send(ids) == [item.id]
  raise r.inspect unless owner.public_send(set,[]) == []
end
File.write("#{dir}/many.json",JSON.generate(rows))

row = rows.first
klass = Object.const_get(row[:owner])
target = Object.const_get(row[:target])
get, set, ids, set_ids = row[:names]
owner = klass.create!
owner.public_send(ids) << "foreign"
raise if owner.public_send(ids).all? { |x| x.nil? || Integer === x }
owner.reload
item = target.create!
assoc = owner.association(get.to_sym)
assoc.define_singleton_method(:replace_records) { |*| raise ActiveRecord::Rollback }
raise unless owner.public_send(set,[item]).nil?
raise unless owner.public_send(set_ids,[item.id]).nil?
puts "cached mutation and rollback"

# Owner check only for residual shapes. Do not invoke unresolved scopes.
residual = skips.map do |name,line,reason|
  body,path,sha = models.fetch(name)
  node = body.find { |n| n.location.start_line == line }
  raise unless node.name == :has_many && !node.receiver && !node.block
  field = node.arguments.arguments.first.unescaped
  raise field if body.grep(Prism::DefNode).any? { |m| m.name.to_s == field }
  unless Object.const_defined?(name,false)
    host = Object.const_set(name,Class.new(ActiveRecord::Base))
    ActiveRecord::Base.connection.create_table(host.table_name)
  end
  host = Object.const_get(name)
  host.has_many field.to_sym
  binding = host.instance_method(field).owner
  raise field unless binding == host.send(:generated_association_methods)
  {owner:name,name:field,line:,path:,sha:,reason:,binding:binding.name,source:node.slice}
end
File.write("#{dir}/many_proxy.json", JSON.generate(residual))
