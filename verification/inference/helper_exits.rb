# frozen_string_literal: true
require_relative "exit_ledger"

module HelperExits
  module_function
  def overridden?(spaces, host, name)
    queue = [host]
    queue.each do |parent|
      spaces.each do |child|
        next unless child["superclass"] == parent
        return true if queue.include?(child["name"])
        return true if child["defined_methods"].any? { !_1["singleton"] && _1["name"] == name }
        queue << child["name"]
      end
    end
    false
  end

  def present?(node)
    return present?(node.left) && present?(node.right) if Prism::AndNode === node || Prism::OrNode === node
    return false unless Prism::CallNode === node && node.name == :present? && node.receiver
    while Prism::CallNode === node
      return false if node.arguments || node.block || node.safe_navigation?
      node = node.receiver
    end
    node.nil? || Prism::ConstantReadNode === node
  end

  def exports(body)
    nodes = body.flat_map do |n|
      if Prism::CallNode === n && !n.receiver && n.name == :included && !n.arguments &&
          Prism::BlockNode === n.block && Prism::StatementsNode === n.block.body
        n.block.body.body
      else
        [n]
      end
    end
    nodes.grep(Prism::CallNode).flat_map do |n|
      next [] unless n.name == :helper_method && n.arguments && !n.receiver && !n.block
      n.arguments.arguments.grep(Prism::SymbolNode).map(&:unescaped)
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
  emit = lambda do |key,type,origin|
    next if data["evidence"].any? { _1["key"] == key }
    next unless base[key].one? && base[key].first.overloads.one? && !base[key].first.overloading?
    next unless spaces.one? { |ns| ns["name"] == key.first &&
      ns["defined_methods"].one? { !_1["singleton"] && _1["name"] == key.last } }
    before = base[key].first.overloads.first.method_type.to_s
    next unless before.end_with?(" -> untyped")
    after = before.delete_suffix("untyped")+type
    RBS::Parser.parse_method_type(after)
    data["evidence"] << {"key"=>key,"boot"=>data["boot"],"before"=>before,"after"=>after,"origin"=>origin,"verified"=>false}
    p [key,after]
  end
  data["sources"].each do |path,sha|
    next unless path.start_with?("app/controllers/")
    src = "#{root}/#{path}"
    raise unless sha == Digest::SHA256.file(src).hexdigest && sha == facts["inputs"]["files"][path]
    tree = Prism.parse_file(src)
    raise unless tree.success?
    tree.value.statements.body.each do |cls|
      next unless (Prism::ClassNode === cls || Prism::ModuleNode === cls) && Prism::StatementsNode === cls.body
      owner = cls.constant_path.slice
      body = cls.body.body
      defs = body.grep(Prism::DefNode)
      HelperExits.exports(body).uniq.each do |name|
        matches = defs.select { !_1.receiver && _1.name.to_s == name }
        next unless matches.one?
        fn = matches.first
        next if fn.parameters || !fn.body.is_a?(Prism::StatementsNode) || !fn.body.body.one?
        key = [owner,"instance",name]
        if HelperExits.present?(fn.body.body.first)
          emit.call(key,"bool",{path:,sha:,line:fn.location.start_line,assumes:"standard ActiveSupport present? on all normal exits including short circuit"})
        end
        entry = data["evidence"].find { _1["key"] == key }
        next unless entry
        ret = RBS::Parser.parse_method_type(entry["after"]).type.return_type.to_s
        next unless ["bool","::ActiveSupport::HashWithIndifferentAccess"].include?(ret)
        spaces.each do |host|
          next unless host["name"] == owner || host["includes"].include?(owner)
          next if host["name"] != owner && host["defined_methods"].any? { !_1["singleton"] && _1["name"] == name }
          dest = [host["name"]+"::HelperMethods","instance",name]
          next if HelperExits.overridden?(spaces,host["name"],name)
          emit.call(dest,ret,{path:,sha:,line:fn.location.start_line,dependency:key,host:host["name"],
            assumes:"Rails helper_method returns delegated controller result, exact owner across all hosts and subclasses; no replacement or override"})
        end
      end
    end
  end
  Dir.mkdir(out)
  File.write("#{out}/evidence.json",JSON.pretty_generate(data))
end
