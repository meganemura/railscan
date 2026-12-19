# frozen_string_literal: true
require_relative "factory_fallback"
module CoreWriter
  module_function
  def declarations(cls)
    return [] unless Prism::StatementsNode === cls.body
    nodes = [cls]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    return [] if nodes.grep(Prism::CallNode).any? { %i[define_method alias_method module_eval class_eval prepend remove_method undef_method].include?(_1.name) }
    names = cls.body.body.grep(Prism::CallNode).flat_map do |call|
      next [] unless !call.receiver && !call.block && %i[attr_accessor attr_writer].include?(call.name)
      args = call.arguments&.arguments
      next [] unless args && args.all? { Prism::SymbolNode === _1 && _1.unescaped.match?(/\A[a-z_]\w*\z/) }
      args.map { [_1.unescaped+"=",call.location.start_offset] }
    end
    names.select { |name,_| names.count { _1.first==name }==1 &&
      nodes.grep(Prism::DefNode).none? { _1.name.to_s==name } &&
      nodes.none? { |n| Prism::AliasMethodNode === n || Prism::UndefNode === n } }
  end
end
if $PROGRAM_NAME==__FILE__
  app,root,input,boot,out = ARGV
  raise if File.exist?(out)
  d = JSON.parse(File.read(input))
  raise unless Digest::SHA256.file(boot).hexdigest==d["boot"]
  facts = JSON.parse(File.read(boot))
  d.fetch("factory_scan").each do |p,h|
    next unless p.start_with?("app/models/") && p.end_with?(".rb")
    src = File.read(File.join(app,p))
    raise unless Digest::SHA256.hexdigest(src)==h
    next unless src.match?(/\battr_(?:accessor|writer)\b/)
    Prism.parse(src).value.statements.body.grep(Prism::ClassNode).each do |cls|
      owner = cls.constant_path.slice
      ns = facts["namespaces"].select { _1["name"]==owner }
      next unless ns.one? && ns.first["prepends"]==[]
      file = p.delete_prefix("app/models/").delete_suffix(".rb")+".rbs"
      orig = sig = File.read(File.join(root,file))
      next unless sig.lines[1].split[1]=="::"+owner
      CoreWriter.declarations(cls).each do |name,offset|
        matches = ns.first["defined_methods"].select { _1["name"]==name && !_1["singleton"] }
        next unless matches.one? && matches.first["parameters"]==[["req"]]
        next if facts["models"].any? { |m| m["name"]==owner && m["attributes"].any? { _1["name"]==name.chop } }
        key = [owner,"instance",name]
        next if d["evidence"].any? { _1["key"]==key }
        before = "  def #{name}: (untyped) ?{ (?) -> untyped } -> untyped"
        next unless sig.lines.map(&:chomp).count(before)==1
        after = "  def #{name}: [Value] (Value) ?{ (?) -> untyped } -> Value"
        puts [owner,after].join(" ")
        sig = sig.sub(before){ after }
        d["evidence"] << {"key"=>key,"boot"=>d["boot"],"before"=>before,"after"=>after,"verified"=>false,
          "origin"=>{path:p,offset:,method:matches.first,assumes:"Standard Module attribute writer returns supplied value on normal method exit, independently of assignment syntax. No override or runtime replacement. Revoke on owner, macro, dispatch or boot change. No read claim."}}
      end
      next if orig==sig
      RBS::Parser.parse_signature(sig)
      FileUtils.mkdir_p(File.dirname(File.join(out,file)))
      File.write(File.join(out,file),sig)
    end
  end
  File.write(out+".json",JSON.generate(d))
end
