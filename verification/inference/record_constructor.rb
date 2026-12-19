require_relative "document_record"

module RecordConstructor
  module_function
  def readers(cls,fields,sig)
    init = cls.body.body.grep(Prism::DefNode).select { _1.name==:initialize && !_1.receiver }
    return unless init.one? && Prism::StatementsNode === init.first.body
    keys = init.first.parameters.keywords
    return unless keys.map { _1.name.to_s }.sort==fields.keys.sort
    return unless keys.all? { |k| Prism::RequiredKeywordParameterNode === k ||
      (Prism::NilNode === k.value && fields.fetch(k.name.to_s).end_with?("?")) }
    nodes = [cls]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    return unless nodes.grep(Prism::CallNode).count { _1.name==:new && !_1.receiver }==1
    return if nodes.grep(Prism::CallNode).any? { |n| %i[attr_writer attr_accessor instance_variable_set remove_instance_variable].include?(n.name) }
    return if nodes.grep(Prism::DefNode).any? { |n| fields.key?(n.name.to_s) }
    attrs = cls.body.body.grep(Prism::CallNode).select { _1.name==:attr_reader && !_1.receiver }
      .flat_map { _1.arguments.arguments.grep(Prism::SymbolNode).map(&:unescaped) }
    writes = init.first.body.body
    return unless writes.size==fields.size && writes.all? { Prism::InstanceVariableWriteNode === _1 }
    types = {}
    writes.each do |write|
      name = write.name.to_s.delete_prefix("@")
      return unless attrs.include?(name) && fields.key?(name)
      return unless nodes.count { |n| n.type.to_s.start_with?("instance_variable_") &&
        n.type!=:instance_variable_read_node && n.name==write.name }==1
      text = write.value.slice
      types[name] = case text
      when name then fields[name]
      when /\AArray\(#{name}\)\.map \{ \|(\w+)\| (\w+)\(\1\) \}\z/
        fn = Regexp.last_match(2)
        return unless sig.lines.one? { _1.include?("def #{fn}:") && _1.end_with?(" -> ::String\n") }
        "::Array[::String]"
      when /\A\(#{name} \|\| (\w+)\) & \1\z/
        const = Regexp.last_match(1)
        return unless fields[name]=="::Array[::String]?"
        return unless cls.body.body.one? { _1.slice.match?(/\A#{const} = %w\[[\w\s]+\]\.freeze\z/) }
        "::Array[::String]"
      else return
      end
    end
    types
  end
end

if $PROGRAM_NAME==__FILE__
  app,dir,ledger,rel,out = ARGV
  d = JSON.parse(File.read(ledger))
  row = d["evidence"].find { _1.dig("origin","record","fields") } or raise
  owner = row["key"].first
  path = row["origin"]["document_flow"]["path"]
  fields = row["origin"]["record"]["fields"]
  sig = File.read(File.join(dir,rel))
  raise unless sig.lines.include?("class ::#{owner}\n") && sig.include?(row["after"])
  d["sources"].each do |p,sha|
    text = File.read(File.join(app,p))
    raise p unless Digest::SHA256.hexdigest(text)==sha
    raise p if text.match?(/\b#{Regexp.escape(owner)}\s*\.\s*(new|allocate)\b/)
  end
  tree = Prism.parse_file(File.join(app,path))
  raise unless tree.success?
  cls = tree.value.statements.body.first
  raise unless cls.constant_path.slice==owner
  types = RecordConstructor.readers(cls,fields,sig) or raise
  types.merge("initialize"=>"void").each do |name,type|
    rows = sig.lines.grep(/^  def #{name}: /)
    raise unless rows.one?
    old = rows.first.chomp
    next if name!="initialize" && old.end_with?(" -> "+type)
    fresh = old.dup
    if name=="initialize"
      fields.each { |k,v| fresh.sub!("#{k}: untyped","#{k}: #{v}") or raise }
    else
      raise unless old.end_with?(" -> untyped")
      fresh = old.delete_suffix("untyped")+type
    end
    key = [owner,"instance",name]
    raise if d["evidence"].any? { _1["key"]==key }
    d["evidence"] << {"key"=>key,"before"=>old,"after"=>fresh,"boot"=>d["boot"],"origin"=>{
      path:,record:row["key"],writes:types,assumes:"single closed new(**record) entry from filter_map, normal initialize, standard readers and Array intersection, no reflective writes, bypass, subclass or later element mutation; revoke on factory, record, helper or writer changes"}}
    puts fresh
    sig = sig.sub(old,fresh)
  end
  raise if File.exist?(out)
  FileUtils.mkdir_p(out)
  File.write(File.join(out,rel),sig)
  File.write(out+".json",JSON.generate(d))
end
