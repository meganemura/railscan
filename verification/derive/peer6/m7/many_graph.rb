require "active_record"
require "prism"
require "json"
require "digest"
raise unless ActiveRecord::VERSION::STRING == "8.1.4.1"
dir = ARGV.fetch(0)
root = "verification/targets/lobsters"
def pin(path,digest)
  bytes = File.read(path)
  raise path unless Digest::SHA256.hexdigest(bytes) == digest
  bytes
end
schema = pin("#{root}/db/schema.rb","4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10")
sources = JSON.parse(pin("#{dir}/lobsters.json","e0b7b4a30828285fe1e9d426348e2ffc129ea44497ef2b2538fb00a57b2f8aa4"))
pending = JSON.parse(pin("#{dir}/many_proxy.json","ac804e35e995ed13ab0112b0e3555bb66e6188fea50307b2d217db421bb89dc4"))
scoped = ARGV[1] == "--scopes"
scopes = []
models = {}
sources.each do |path,sha,_|
  parsed = Prism.parse(pin("#{root}/#{path}",sha))
  raise unless parsed.success?
  parsed.value.statements.body.grep(Prism::ClassNode).each do |c|
    next unless c.superclass&.slice == "ApplicationRecord"
    models[c.constant_path.slice] = c.body&.body || []
  end
end

ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
db = ActiveRecord::Base.connection
models.each_key do |name|
  raise name if Object.const_defined?(name,false)
  klass = Object.const_set(name,Class.new(ActiveRecord::Base))
  raw = schema.split(%Q{create_table "#{klass.table_name}",},2)[1]&.split("\n  end",2)&.first
  next unless raw
  raise name if raw.lines.first.include?("id:")
  db.create_table(klass.table_name) do |t|
    raw.scan(/^    t\.(\w+) "(\w+)"/).each do |ty,col|
      t.column(col,ty) unless col == "id"
    end
  end
end
models.each do |name,body|
  klass = Object.const_get(name)
  body.grep(Prism::CallNode).each do |n|
    next unless [:belongs_to,:has_many,:has_one].include?(n.name) && !n.receiver
    sym,*args = n.arguments.arguments
    next unless Prism::SymbolNode === sym
    opts = {}
    if Prism::KeywordHashNode === args.last
      args.pop.elements.each do |pair|
        k = pair.key.unescaped.to_sym
        if ARGV[1] == "--one" && n.name == :has_one && k == :dependent
          opts[k] = pair.value.unescaped.to_sym
          next
        end
        next unless %i[class_name foreign_key inverse_of through source source_type polymorphic as primary_key].include?(k)
        opts[k] = case pair.value
                  when Prism::SymbolNode then pair.value.unescaped.to_sym
                  when Prism::StringNode then pair.value.unescaped
                  when Prism::TrueNode then true
                  when Prism::FalseNode then false
                  when Prism::NilNode then nil
                  else raise pair.slice
                  end
      end
    end
    if scoped && n.name == :has_many && !args.empty?
      raise n.slice unless args.one? && Prism::LambdaNode === args.first
      raise unless pending.any? { |f| f["owner"] == name && f["source"] == n.slice }
      scopes << [name,sym.unescaped,args.first.slice]
      proc = klass.class_eval(args.first.slice, name, n.location.start_line)
      klass.has_many(sym.unescaped.to_sym,proc,**opts)
    else
      klass.public_send(n.name,sym.unescaped.to_sym,**opts)
    end
  end
end
if ARGV[1] == "--one"
  require_relative "one_direct"
  OneDirect.check(dir,models)
  exit
end
if scoped
  raise unless scopes.size == 11
  require_relative "many_scopes"
  ManyScopes.exercise(dir,scopes,pending)
  exit
end
out = pending.map do |f|
  owner = Object.const_get(f["owner"])
  name = f["name"]
  r = owner.reflect_on_association(name.to_sym)
  r.check_validity!
  target = r.klass
  raise name unless r.collection? && target.primary_key == "id" && target.type_for_attribute("id").type == :integer
  ids = "#{name.singularize}_ids"
  names = [name,"#{name}=",ids,"#{ids}="]
  raise name unless names.all? { |m| owner.instance_method(m).owner == owner.send(:generated_association_methods) }
  raise name if models.fetch(owner.name).grep(Prism::DefNode).any? { |m| names.include?(m.name.to_s) }
  chain = r.chain.map { |x| [x.klass.name,x.join_foreign_key,x.join_primary_key] }
  raise name unless owner.new.public_send(name).is_a?(ActiveRecord::Associations::CollectionProxy)
  current = owner
  chain.reverse_each do |child,fk,pk|
    dest = Object.const_get(child)
    raise [current,child,fk,pk].inspect unless current.columns_hash.fetch(fk).type == :integer &&
      dest.columns_hash.fetch(pk).type == :integer
    current = dest
  end
  raise unless current == target
  instance = owner.create!
  raise name unless instance.public_send(ids) == []
  raise name unless instance.public_send("#{name}=",[]) == []
  raise name unless instance.public_send("#{ids}=",[]) == []
  f.merge(target:target.name,names:,chain:chain.map { |a,b,c| [a,[b,c]] },key:r.foreign_key)
end
p out.map { |f| f[:chain].length }.tally
File.write("#{dir}/many_graph.json",JSON.generate(out))
columns = models.keys.flat_map do |name|
  model = Object.const_get(name)
  next [] unless model.table_exists?
  model.columns.select { |col| col.type == :integer }.map { |col| [name,col.name] }
end
File.write("#{dir}/many_columns.json",JSON.generate(columns))
