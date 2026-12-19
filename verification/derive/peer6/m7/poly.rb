require_relative "association"
dir = ARGV.fetch(0)
root = "verification/targets/lobsters"
schema = pin("#{root}/db/schema.rb","4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10")
inputs = JSON.parse(pin("#{dir}/lobsters.json","e0b7b4a30828285fe1e9d426348e2ffc129ea44497ef2b2538fb00a57b2f8aa4"))
rows = JSON.load_file("#{dir}/assoc_skipped.json").map do |owner,line,reason|
  raise unless reason == "options"
  path = "app/models/#{owner.underscore}.rb"
  sha = inputs.assoc(path).fetch(1)
  node = Prism.parse(pin("#{root}/#{path}",sha)).value.statements.body.find do |c|
    Prism::ClassNode === c && c.constant_path.slice == owner
  end
  body = node.body.body
  macro = body.find { |n| n.location.start_line == line }
  m = /\Abelongs_to :([a-z_]+), polymorphic: true\z/.match(macro.slice)
  name = m[1]
  methods = ["#{name}_changed?", "#{name}_previously_changed?", "reset_#{name}"]
  raise owner unless (body.grep(Prism::DefNode).map { |n| n.name.to_s } & methods).empty?
  table = schema.split(%Q{create_table "#{owner.tableize}",},2).fetch(1).split("\n  end",2).first
  key = "#{name}_id"
  tag = "#{name}_type"
  raise owner unless table.match?(/^    t\.(integer|bigint) "#{key}"/) && table.include?(%Q{t.string "#{tag}"})
  db = ActiveRecord::Base.connection
  klass = if Object.const_defined?(owner,false)
    Object.const_get(owner)
  else
    db.create_table(owner.tableize)
    Object.const_set(owner, Class.new(ActiveRecord::Base))
  end
  db.add_column(klass.table_name, key, :integer)
  db.add_column(klass.table_name, tag, :string)
  klass.reset_column_information
  klass.belongs_to name.to_sym, polymorphic: true
  r = klass.reflect_on_association(name.to_sym)
  raise owner unless r.polymorphic? && r.foreign_key == key && r.foreign_type == tag
  obj = klass.new
  bindings = methods.map { |method| obj.method(method).owner }.uniq
  raise owner unless bindings == [klass.send(:generated_association_methods)]
  read = -> { methods.map { |method| obj.public_send(method) } }
  raise owner unless read.call == [false,false,false]
  obj[tag] = "User"
  raise owner unless read.call == [true,false,false]
  obj.save!(validate: false)
  raise owner unless read.call == [false,true,false]
  {owner:,line:,path:,sha:,name:,key:,tag:,binding:bindings.first.name}
end
File.write("#{dir}/poly.json", JSON.generate(rows))

# Tag validation on save does not imply that a transient target passes it.
rows.each do |f|
  klass = Object.const_get(f.fetch(:owner))
  name = f.fetch(:name)
  obj = klass.new
  extra = [name, "#{name}=", "reload_#{name}"]
  raise unless extra.all? { |m| obj.method(m).owner == klass.send(:generated_association_methods) }
  [User,Story,Comment].each do |target|
    record = target.new
    record.save!(validate: false)
    raise unless obj.public_send("#{name}=", record).equal?(record)
    raise unless obj.public_send(name).equal?(record)
    raise unless obj.public_send("reload_#{name}") == record
    raise unless obj.public_send("#{name}=", nil).nil? && obj.public_send(name).nil?
  end
end
pin("#{root}/app/models/application_record.rb","1391abfef91cecf4d0169db546297cf73c18324679ccd8da9bc191ecc882720e")
derived = inputs.filter_map do |path, sha, _|
  next unless path.start_with?("app/models/")
  c = Prism.parse(pin("#{root}/#{path}",sha)).value.statements.body.first
  next unless Prism::ClassNode === c && c.superclass&.slice == "ApplicationRecord"
  next unless Prism::ConstantReadNode === c.constant_path
  [c.constant_path.slice,path,sha]
end
raise unless (%w[Comment User Story] - derived.map(&:first)).empty?
File.write("#{dir}/parents.json", JSON.generate(derived))
