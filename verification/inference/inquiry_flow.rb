# frozen_string_literal: true
require_relative "helper_exits"
require_relative "exit_ledger"

module InquiryFlow
  module_function

  def plain?(n, method)
    Prism::CallNode === n && n.name == method && !n.arguments && !n.block && !n.safe_navigation?
  end

  def source(fn, call)
    return unless plain?(call,:inquiry)
    value = call.receiver
    return :literal if Prism::StringNode === value
    if plain?(value,:to_s) && Prism::LocalVariableReadNode === value.receiver
      return :stringify if fn.parameters&.requireds&.one? && fn.parameters.requireds.first.name == value.receiver.name
    end
    return unless plain?(value,:singular)
    ctor = value.receiver
    return unless Prism::CallNode === ctor && ctor.name == :new && !ctor.block && !ctor.safe_navigation? &&
      ctor.receiver&.slice == "ActiveModel::Name" && ctor.arguments&.arguments&.one? && Prism::SelfNode === ctor.arguments.arguments.first
    :model_name
  end

  def writes(nodes)
    nodes.select { _1.type.to_s.start_with?("instance_variable_") && !_1.is_a?(Prism::InstanceVariableReadNode) }
  end

  def collect(tree,path,sha,groups,counts)
    nodes = [tree]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    writes(nodes).each { counts[_1.name] += 1 }
    tree.statements.body.grep(Prism::ModuleNode).each do |mod|
      next unless Prism::StatementsNode === mod.body
      name = mod.constant_path.slice
      body = mod.body.body
      exports = HelperExits.exports(body)
      scopes = {name=>body}
      body.grep(Prism::CallNode).each do |c|
        next unless c.name == :class_methods && !c.receiver && !c.arguments && Prism::BlockNode === c.block &&
          Prism::StatementsNode === c.block.body
        scopes[name+"::ClassMethods"] = c.block.body.body
      end
      scopes.each do |owner,statements|
        statements.grep(Prism::DefNode).each do |fn|
          next unless !fn.receiver && Prism::StatementsNode === fn.body && fn.body.body.one?
          n = fn.body.body.first
          next unless Prism::InstanceVariableOrWriteNode === n || Prism::InstanceVariableWriteNode === n
          kind = source(fn,n.value)
          next unless kind
          groups[n.name] << {key:[owner,"instance",fn.name.to_s],path:,sha:,line:n.location.start_line,
            kind:,op:n.type,export:owner == name && exports.include?(fn.name.to_s)}
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root,full,counter,prior,out = ARGV
  require File.expand_path(counter)
  data = JSON.parse(File.read(prior))
  file = "#{full}/facts.json"
  raise unless data["boot"] == Digest::SHA256.file(file).hexdigest
  facts = JSON.parse(File.read(file))
  spaces = facts["namespaces"]
  base = ModelCoverage.index("#{full}/sig/sigfactory")
  groups = Hash.new { |h,k| h[k] = [] }
  counts = Hash.new(0)
  manifest = {}
  Dir["#{root}/**/*.rb"].sort.each do |src|
    path = src.delete_prefix("#{root}/")
    sha = manifest[path] = Digest::SHA256.file(src).hexdigest
    raise if path.start_with?("app/") && data["sources"][path] != sha
    tree = Prism.parse_file(src)
    raise path unless tree.success?
    InquiryFlow.collect(tree.value,path,sha,groups,counts)
  end
  raise unless (data["sources"].keys - manifest.keys).empty?
  groups.each do |ivar,edges|
    next unless counts[ivar] == edges.size && edges.any? { _1[:op] == :instance_variable_or_write_node }
    targets = edges.map { _1[:key] }
    edges.select { _1[:export] }.each do |e|
      owner,_,name = e[:key]
      spaces.each do |host|
        next unless host["includes"].include?(owner)
        next if host["defined_methods"].any? { !_1["singleton"] && _1["name"] == name }
        next if HelperExits.overridden?(spaces,host["name"],name)
        targets << [host["name"]+"::HelperMethods","instance",name]
      end
    end
    targets.uniq.each do |key|
      next unless spaces.one? { |s| s["name"] == key.first && s["defined_methods"].one? { !_1["singleton"] && _1["name"] == key.last } }
      next if data["evidence"].any? { _1["key"] == key }
      next unless base[key].one? && base[key].first.overloads.one? && !base[key].first.overloading?
      before = base[key].first.overloads.first.method_type.to_s
      next unless before.end_with?(" -> untyped")
      after = before.delete_suffix("untyped")+"::ActiveSupport::StringInquirer"
      origin = {ivar:,edges:,manifest:Digest::SHA256.hexdigest(manifest.to_json),
        assumes:"ordinary to_s and model name singular return String, String#inquiry returns StringInquirer, initially nil, no reflection, template, generated or external writes, exact helper delegation; global ivar still nullable"}
      data["evidence"] << {key:,boot:data["boot"],before:,after:,origin:,verified:false}
      p [key,ivar]
    end
  end
  Dir.mkdir(out)
  File.write("#{out}/evidence.json",JSON.pretty_generate(data))
end
