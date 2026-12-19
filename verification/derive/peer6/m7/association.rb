require "active_record"
require "prism"
require "digest"
require "json"
raise unless ActiveRecord::VERSION::STRING == "8.1.4.1"
dir = ARGV.fetch(0)
root = "verification/targets/lobsters"
def pin(file, digest)
  text = File.read(file)
  raise file unless Digest::SHA256.hexdigest(text) == digest
  text
end
schema = pin("#{root}/db/schema.rb", "4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10")
inputs = JSON.parse(pin("#{dir}/lobsters.json", "e0b7b4a30828285fe1e9d426348e2ffc129ea44497ef2b2538fb00a57b2f8aa4"))
classes = {}
inputs.each do |path, sha, _|
  parsed = Prism.parse(pin("#{root}/#{path}", sha))
  raise path unless parsed.success?
  parsed.value.statements.body.grep(Prism::ClassNode).each do |c|
    next unless c.superclass&.slice == "ApplicationRecord"
    owner = c.constant_path.slice
    raise owner if classes.key?(owner)
    classes[owner] = [path,sha,c.body&.body || []]
  end
end

facts, skipped = [], []
classes.each do |owner, (path, sha, body)|
  body.grep(Prism::CallNode).select { |n| n.name == :belongs_to }.each do |n|
    reject = ->(reason) { skipped << [owner,n.location.start_line,reason] }
    sym, kw, *rest = n.arguments.arguments
    next reject.call("shape") unless !n.receiver && !n.block && rest.empty? && Prism::SymbolNode === sym &&
      (!kw || Prism::KeywordHashNode === kw)
    name = sym.unescaped
    opts = kw ? kw.elements.to_h { |pair| [pair.key.unescaped,pair.value] } : {}
    next reject.call("options") unless (opts.keys - %w[class_name foreign_key optional inverse_of touch counter_cache]).empty?
    next reject.call("dynamic") unless opts.values.all? { |v| %i[string_node symbol_node true_node false_node nil_node].include?(v.type) }
    target = opts["class_name"]&.unescaped || name.camelize
    key = opts["foreign_key"]&.unescaped || "#{name}_id"
    next reject.call("target") unless classes.key?(target)
    table = schema.split(%Q{create_table "#{owner.tableize}",},2)[1]&.split("\n  end",2)&.first
    next reject.call("schema") unless ((key == "id" && table && !table.lines.first.include?("id:")) || table&.match?(/^    t\.(bigint|integer) "#{Regexp.escape(key)}"/)) &&
      schema.include?(%Q{create_table "#{target.tableize}",})
    names = [name,"#{name}=","reload_#{name}","build_#{name}","create_#{name}","create_#{name}!","reset_#{name}","#{name}_changed?","#{name}_previously_changed?"]
    blocked = body.grep(Prism::DefNode).reject(&:receiver).map { |m| m.name.to_s } & names
    options = opts.transform_values(&:slice)
    facts << {owner:,name:,target:,key:,path:,sha:,line:n.location.start_line,names:,blocked:,options:}
  end
end
p [facts.size,skipped.map(&:last).tally]
File.write("#{dir}/assoc_skipped.json", JSON.generate(skipped))

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
names = facts.flat_map { |f| f.values_at(:owner,:target) }.uniq
names.each do |name|
  raise name if Object.const_defined?(name,false)
  klass = Object.const_set(name, Class.new(ActiveRecord::Base))
  ActiveRecord::Base.connection.create_table(klass.table_name) do |t|
    facts.select { |f| f[:owner] == name }.map { |f| f[:key] }.uniq.each { |k| t.integer k unless k == "id" }
  end
end
facts.each do |f|
  klass = Object.const_get(f[:owner])
  more = f[:options].slice("touch", "counter_cache").transform_keys(&:to_sym).transform_values { |v| v == "true" ? true : v.delete_prefix(":").to_sym }
  klass.belongs_to f[:name].to_sym, class_name: f[:target], foreign_key: f[:key], optional: true, inverse_of: false, **more
end
facts.each do |f|
  klass = Object.const_get(f[:owner])
  target = Object.const_get(f[:target])
  r = klass.reflect_on_association(f[:name].to_sym)
  raise f.inspect unless r.klass == target && r.foreign_key == f[:key] && !r.polymorphic?
  obj = klass.new
  owners = f[:names].map { |n| obj.method(n).owner }.uniq
  raise f.inspect unless owners == [klass.send(:generated_association_methods)]
  f[:binding] = owners.first.name
  get, set, reload, build, create, bang, reset, changed, previous = f[:names]
  raise unless obj.public_send(get).nil?
  raise unless obj.public_send(changed).nil? && obj.public_send(previous).equal?(false)
  f[:observed] = [obj.public_send(changed), obj.public_send(previous)]
  value = obj.public_send(build)
  raise unless obj.public_send(changed).equal?(true)
  raise unless target === value && obj.public_send(get).equal?(value)
  raise unless obj.public_send(set,nil).nil?
  raise unless obj.public_send(set,value).equal?(value)
  raise unless obj.public_send(reset).equal?(false)
  raise unless obj.public_send(reload).nil?
  [create,bang].each do |m|
    value = obj.public_send(m)
    raise unless target === value && value.persisted? && obj.public_send(reload) == value
  end
end
File.write("#{dir}/assoc.json", JSON.generate(facts))
