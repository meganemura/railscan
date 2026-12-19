# frozen_string_literal: true
require_relative "aligned_exit"
module AssociationMatrix
  module_function
  def project(inputs,models)
    inputs.flat_map do |key,allowed|
      models.map do |model,writers|
        {dispatch:key,model:,allowed:,missing:allowed-writers,checked:"key presence only; permission, values and overload unresolved"}
      end
    end
  end

  def derive(src)
    tree = Prism.parse(src)
    return unless tree.success?
    mod = tree.value.statements.body.first
    return unless Prism::ModuleNode === mod && Prism::StatementsNode === mod.body
    methods = mod.body.body.grep(Prism::DefNode).reject(&:receiver)
    return unless methods.map(&:name).uniq.size==methods.size
    bodies = methods.filter_map do |fn|
      next unless !fn.parameters && Prism::StatementsNode === fn.body && fn.body.body.one?
      [fn.name.to_s,fn.body.body.first]
    end.to_h
    naming = bodies.select { |_,n| n.slice=='self.class.to_s.remove("Controller").demodulize.singularize' }
    return unless naming.one?
    first = naming.keys.first
    underscored = bodies.select { |_,n| n.slice=="#{first}.underscore" }
    return unless underscored.one?
    second = underscored.keys.first
    assignments = bodies.select do |_,node|
      next unless Prism::CallNode === node && !node.receiver && !node.block && node.name==:instance_variable_set
      args = node.arguments&.arguments.to_a
      next unless args.size==2 && args.first.slice == '"@#{'+second+'}"'
      value = args.last
      Prism::CallNode === value && Prism::InstanceVariableReadNode === value.receiver &&
        !value.safe_navigation? && !value.arguments && !value.block
    end
    return unless assignments.one?
    name,send = assignments.first
    value = send.arguments.arguments.last
    [mod.constant_path.slice,first,second,name,value.name.to_s,value.receiver.slice]
  end
end

if $PROGRAM_NAME==__FILE__
  app,dir,ledger,facts,path,rel,helper,out = ARGV
  data = JSON.parse(File.read(ledger))
  raise unless Digest::SHA256.file(facts).hexdigest == data.fetch("boot")
  src = File.read(File.join(app,path))
  raise unless Digest::SHA256.hexdigest(src)==data["sources"].fetch(path)
  owner,first,second,name,role,ivar = AssociationMatrix.derive(src)
  raise unless role
  spaces = JSON.parse(File.read(facts))["namespaces"]
  hosts = spaces.select { _1["includes"].include?(owner) }
  raise unless hosts.one?
  children = spaces.select { _1["superclass"]==hosts.first["name"] }.map { _1["name"] }
  entries = data.fetch("evidence")
  inputs = children.to_h do |child|
    key = [child,"instance",helper]
    row = entries.find { _1["key"]==key }
    [key,row.fetch("origin").fetch("fields").fetch("permitted")]
  end
  deps = entries.select { ivar=="@"+_1["key"].first.downcase && _1.dig("origin","role")==role && _1.dig("origin","hosts") }
  raise unless deps.one? && inputs.any?
  dep = deps.first
  raise unless ivar=="@"+dep["key"].first.downcase
  targets = dep["origin"]["hosts"]
  models = targets.to_h do |model|
    sig = File.read(File.join(dir,model.downcase+".rbs"))
    methods = RBS::Parser.parse_signature(sig).last.flat_map do |d|
      next [] unless ["::"+model,"::"+model+"::_Record"].include?(d.name.to_s)
      d.members.grep(RBS::AST::Members::MethodDefinition).select { _1.name==:update! && _1.kind==:instance }
    end
    raise unless methods.one?
    keys = methods.first.overloads.flat_map { _1.method_type.type.optional_keywords.keys.map(&:to_s) }.uniq
    raise if keys.empty?
    [model,keys]
  end
  matrix = AssociationMatrix.project(inputs,models)
  sig = File.read(File.join(dir,rel))
  types = {first=>"::String",second=>"::String",name=>"("+targets.map { "::"+_1 }.join(" | ")+")?"}
  types.each do |selector,type|
    key = [owner,"instance",selector]
    raise if entries.any? { _1["key"]==key }
    old = "  private def #{selector}: () ?{ (?) -> untyped } -> untyped"
    raise unless sig.lines.map(&:chomp).count(old)==1
    fresh = old.delete_suffix("untyped")+type
    sig = sig.sub(old,fresh)
    edges = if selector==first
      []
    elsif selector==second
      [{dispatch:[owner,"instance",first]}]
    else
      [{dispatch:[owner,"instance",second]},{dispatch:dep["key"],role:,targets:}]
    end
    entries << {key:,boot:data["boot"],before:old,after:fresh,origin:{path:,edges:,ivar:,
      assumes:"standard inflection and Kernel instance_variable_set returning assigned value. Normal callback receiver is the declared model; closed delegated types plus nil. No narrowing by variable name. Revoke on association, callback, target list or lookup change."}}
    puts fresh
  end
  raise if File.exist?(out)
  FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
  File.write(File.join(out,rel),sig)
  File.write(out+".json",JSON.generate(data))
  File.write(out+".matrix.json",JSON.pretty_generate(matrix))
  p matrix.map { [_1[:dispatch].first,_1[:model],_1[:missing]] }
end
