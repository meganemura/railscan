require "active_record"
require "active_support/inflector"
require "typeid"
require "prism"
require "digest"
require "json"
dir=ARGV.fetch(0)
root="verification/targets/lobsters"
def pin(file,sha)
  raw=File.read(file)
  raise file unless Digest::SHA256.hexdigest(raw)==sha
  raw
end
raise unless ActiveRecord::VERSION::STRING=="8.1.4.1"
schema=pin("#{root}/db/schema.rb","4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10")
{"token"=>"06625c765a192db56de4ef50a2c4fb7d5d965091dedbef2e99b835f21f99ef44",
 "username_attribute"=>"f1549a0f9377a0098f6add4b99d0d5bdb68802304c22340fda8508488d1ce348"}.each do |name,sha|
  file=File.expand_path("#{root}/app/models/concerns/#{name}.rb")
  pin(file,sha)
  require file
end
inputs=JSON.parse(pin("#{dir}/lobsters.json","e0b7b4a30828285fe1e9d426348e2ffc129ea44497ef2b2538fb00a57b2f8aa4"))
hosts=[]
inputs.each do |path,sha,_|
  tree=Prism.parse(pin("#{root}/#{path}",sha))
  raise path unless tree.success?
  tree.value.statements.body.grep(Prism::ClassNode).each do |c|
    next unless c.superclass&.slice=="ApplicationRecord" && Prism::StatementsNode===c.body
    owner=c.constant_path.slice
    table=owner.tableize
    c.body.body.grep(Prism::CallNode).each do |n|
      next unless ["include Token","include UsernameAttribute"].include?(n.slice)
      field=n.slice=="include Token" ? "token" : "username"
      block=schema.split(%Q{create_table "#{table}",},2).fetch(1).split("\n  end",2).first
      column=block.lines.grep(/^    t\.string "#{field}"(?:,|$)/)
      raise [owner,column].inspect unless column.one?
      hosts<<{owner:,field:,table:,path:,sha:,line:n.location.start_line,required:column.first.include?("null: false")}
    end
  end
end
raise unless hosts.map{|h|h[:field]}.tally=={"token"=>19,"username"=>2}
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
db=ActiveRecord::Base.connection
hosts.group_by{|h|h[:owner]}.each do |name,rows|
  raise name if Object.const_defined?(name,false)
  table=rows.first[:table]
  db.create_table(table){|t|rows.each{|h|t.string h[:field],null:!h[:required]}}
  klass=Object.const_set(name,Class.new(ActiveRecord::Base))
  raise name unless klass.table_name==table
  rows.each{|h|klass.include(h[:field]=="token" ? Token : UsernameAttribute)}
  record=klass.new
  rows.each do |h|
    if h[:field]=="token"
      raise name unless h[:required] && record.token.is_a?(String) && record.method(:token=).owner==Token
      begin
        record.token="another"
        raise name
      rescue ArgumentError
      end
      t=record.token
      record[:token]=nil
      raise name unless record.token.nil?
      record[:token]=t
      record.save!(validate:false)
      raise name unless klass.find(record.id).token==t
    else
      raise name unless record.username.nil?
      record.underscores_and_dashes_in_username
      record.username="abc"
      record.underscores_and_dashes_in_username
    end
  end
end
p hosts.map{|h|[h[:field],h[:required]]}.tally
File.write("#{dir}/hosts.json",JSON.generate(hosts))

# A persisted object can differ from its stored row.
persisted=User.first
raise unless persisted.persisted? && persisted.token.is_a?(String)
persisted[:token]=nil
raise unless persisted.persisted? && persisted.token.nil?
raise unless persisted.reload.token.is_a?(String)
[User,Username].each do |host|
  record=host.new
  reads=["abc",nil]
  record.define_singleton_method(:username){reads.shift}
  begin
    record.underscores_and_dashes_in_username
    raise "unexpected stable read"
  rescue NoMethodError => e
    raise unless e.name==:gsub && e.receiver.nil? && reads.empty?
  end
  reads=["abc","def"]
  raise unless record.underscores_and_dashes_in_username.nil? && reads.empty?
end
raise if /\A#{UsernameAttribute::VALID_USERNAME}\z/o.match?(nil.to_s)
raise unless /\A.*\z/.match?(nil.to_s)

hosts.each do |h|
  klass = Object.const_get(h.fetch(:owner))
  field = h.fetch(:field)
  [nil, false, 42, "text", TypeID.new("test")].each do |value|
    instance = klass.new
    instance[field] = nil
    writer = instance.method("#{field}=")
    generated = field == "token" ? writer.super_method : writer
    raise unless generated.owner == klass.send(:generated_attribute_methods)
    result = instance.public_send(writer.name, value)
    raise unless value.equal?(result)
    read = instance.public_send(field)
    raise unless value.nil? ? read.nil? : String === read
  end
end

# Same primary key need not mean shared storage. Different objects can share it.
samples = []
hosts.select { |h| h[:field] == "token" }.each do |h|
  klass = Object.const_get(h[:owner])
  %w[alias becomes find].each do |mode|
    x = klass.first!
    y = case mode
        when "alias" then x
        when "becomes" then x.becomes(klass)
        when "find" then klass.find(x.id)
        end
    raise unless (x.equal?(y) == (mode == "alias")) && x.id == y.id
    raise unless x.token.is_a?(String)
    y[:token] = nil
    after = x.token
    raise unless (after.nil? && mode != "find") || (String === after && mode == "find")
    x[:token] = "restore"
    raise unless x.token == "restore"
    samples << [h[:owner], [mode, [after.nil?, x.token.nil?]]]
  end
end
File.write("#{dir}/alias.json", JSON.generate(samples))
