require "prism"
require "digest"
require "rbs"
require "json"
require "active_support/inflector"
archive,original,out=ARGV
raise if File.identical?(original,out)
# Restore the whole previous projection before re-selection, even for removed columns.
previous="#{out}/db-proof.json"
if File.exist?(previous)
  JSON.parse(File.read(previous)).fetch("rows").map{|r|r.fetch("owner")}.uniq.each do |owner|
    raise unless /\A[A-Z]\w*\z/.match?(owner)
    path="sig/sigfactory/#{owner.underscore}.rbs"
    File.write("#{out}/#{path}.next",File.read("#{original}/#{path}"))
    File.rename("#{out}/#{path}.next","#{out}/#{path}")
  end
end
schema="#{archive}/db/schema.rb"
tree=Prism.parse_file(schema)
raise unless tree.success?
tables={}
tree.value.breadth_first_search do |node|
  if Prism::CallNode===node && node.name==:create_table && node.block
    table=node.arguments.arguments.first.unescaped
    fields={}
    fields["id"]=[node.location.start_line,:integer] if node.slice.lines.first.match?(/", force: :cascade do/)
    node.block.body.body.each do |col|
      next unless Prism::CallNode===col && %i[integer bigint string text boolean datetime date decimal float json].include?(col.name) && col.receiver.slice=="t"
      fields[col.arguments.arguments.first.unescaped]=[col.location.start_line,col.name]
    end
    tables[table]=fields
  end
  false
end
held=ENV.fetch("HOLD","").split(",")
hash=->(path){Digest::SHA256.file(path).hexdigest}
pins={schema=>hash.call(schema)}
rows=[]
Dir["#{archive}/app/models/*.rb"].sort.each do |src|
  stem=File.basename(src,".rb")
  table=stem.pluralize
  next unless fields=tables[table]
  owner=stem.camelize
  body=File.read(src)
  next unless body.lines.any?{|l|l.strip=="class #{owner} < ApplicationRecord"}
  next if body.match?(/self\.table_name\s*=/)
  ast=Prism.parse(body)
  raise unless ast.success?
  klass=ast.value.statements.body.find{|n|Prism::ClassNode===n && n.constant_path.slice==owner}
  next unless klass
  calls=klass.body.body.grep(Prism::CallNode)
  keys=calls.select{|n|n.name==:primary_key= && n.receiver&.slice=="self"}
  next unless keys.size==body.scan(/self\.primary_key\s*=/).size && keys.size<=1
  literal=->(n){n.unescaped if Prism::SymbolNode===n || Prism::StringNode===n}
  primary=keys.empty? ? "id" : literal.call(keys.first.arguments.arguments.first)
  next unless primary
  virtual={}
  calls.each do |n|
    next unless n.name==:attribute && !n.receiver && n.arguments
    a,b,c,*rest=n.arguments.arguments
    next unless rest.empty? && (!c || c.slice=="default: false")
    attr=literal.call(a)
    tag=literal.call(b)
    next unless attr && %w[integer string boolean].include?(tag) && !fields.key?(attr)
    virtual[attr]=[n.location.start_line,tag.to_sym]
  end
  path="sig/sigfactory/#{stem}.rbs"
  next unless File.exist?("#{original}/#{path}")
  pins[src]=hash.call(src)
  raise unless pins[src]==hash.call("#{out}/app/models/#{stem}.rb")
  source=File.read("#{original}/#{path}")
  pins["#{original}/#{path}"]=hash.call("#{original}/#{path}")
  current=false
  sig=source.lines.map do |line|
    current=line.strip=="class ::#{owner} < ::ApplicationRecord" unless line.start_with?(" ","\n","#")
    next line unless current && line =~ /^  def (\w+)_for_database: \(\) -> untyped$/
    name=$1
    storage=name=="id" ? primary : name
    declared=virtual.key?(storage)
    loc,kind=fields[storage] || virtual[storage]
    next line unless kind
    codec={integer:"integer",bigint:"integer",boolean:"boolean",string:"string",text:"string",datetime:"datetime",date:"date",decimal:"decimal",float:"float",json:"json"}.fetch(kind)
    type={"integer"=>"::Integer","boolean"=>"bool","string"=>"::String","datetime"=>"::ActiveSupport::TimeWithZone","date"=>"::Date","float"=>"::Float","decimal"=>"::BigDecimal","json"=>"::String"}.fetch(codec)
    extra=[]
    stores=calls.select{|n|n.name==:typed_store && n.arguments && literal.call(n.arguments.arguments.first)==storage}
    reader=klass.body.body.grep(Prism::DefNode).find{|n|n.name.to_s==storage && !n.receiver}
    if stores.any?
      next line unless kind==:text && stores.one? && stores.first.arguments.arguments.one? && stores.first.block
      extra=%w[typed_store_default yaml_column text_subtype]
    elsif kind==:json
      extra=%w[json_encoder standard_json_type]
    elsif kind==:text && reader && reader.body&.slice=="super&.html_safe"
      extra=%w[direct_attribute_storage]
    else
      next line unless source.match?(/^  (?:%a\{pure\} )?def #{storage}: \(\) -> #{type}\??$/)
    end
    next line if body.match?(/(?:enum|serialize|encrypts)\s+:#{storage}\b|def #{name}_for_database\b/)
    declarations=body.scan(/attribute\s+:#{storage}\b/).size
    next line unless declarations==(declared ? 1 : 0)
    origin=declared ? "attribute:#{owner}.#{storage}" : "column:#{table}.#{storage}"
    deps=["table:#{table}",origin,"lookup:#{owner}",name=="id" ? "primary_key" : "generated_attribute","#{codec}_codec","descendant_codecs:#{owner}.#{name}","ordinary_cast_inputs","stable_cache"]
    deps.concat(extra)
    deps<<"canonical_#{codec}_inputs" if %i[date decimal float].include?(kind)
    deps<<"virtual_attribute" if declared
    deps<<"primary_key:#{owner}" if name=="id"
    if kind==:datetime
      deps+=%w[time_zone_converter temporal_inputs_only standard_zone_conversion]
      type="(::Time | ::ActiveSupport::TimeWithZone)"
    end
    active=(held&deps).empty?
    rows<<{owner:,table:,name:,storage:,extra:,schema_line:declared ? nil : loc,model_line:declared ? loc : nil,kind:,deps:,active:,type:type+"?"}
    active ? line.sub(/untyped$/,type+"?") : line
  end.join
  next if rows.none?{|r|r[:owner]==owner}
  RBS::Parser.parse_signature(sig)
  File.write("#{out}/#{path}.next",sig)
  File.rename("#{out}/#{path}.next","#{out}/#{path}")
end
File.write("#{out}/db-proof.json",JSON.pretty_generate({pins:,rows:,held:,verified:false}))
p [rows.size,rows.count{|r|r[:active]},rows.map{|r|r[:owner]}.uniq.size,rows.count{|r|r[:name]=="id"}]
