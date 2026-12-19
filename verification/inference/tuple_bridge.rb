# frozen_string_literal: true
require_relative "short_exits"
require "rbs"

module TupleBridge
  module_function
  def audit(root)
    sites = Hash.new { |h,k| h[k] = [] }
    manifest = {}
    Dir["#{root}/**/*.{rb,erb}"].sort.each do |src|
      path = src.delete_prefix("#{root}/")
      manifest[path] = Digest::SHA256.file(src).hexdigest
      if path.end_with?(".erb")
        File.read(src).scan(/[a-zA-Z_]\w*[!?]?/).uniq.each { sites[_1] << [path,nil] }
        next
      end
      tree = Prism.parse_file(src)
      raise path unless tree.success?
      nodes(tree.value).grep(Prism::CallNode).each do |call|
        loc = call.location
        if !call.receiver || Prism::SelfNode === call.receiver
          sites[call.name.to_s] << [path,loc.start_line,loc.start_character_column]
        end
        next unless [:send,:public_send,:__send__,:method,:public_method].include?(call.name)
        arg = call.arguments&.arguments&.first
        sites[arg.unescaped] << [path,nil] if Prism::SymbolNode === arg || Prism::StringNode === arg
      end
    end
    [sites,Digest::SHA256.hexdigest(manifest.to_json)]
  end

  def unique?(sites,path,hit)
    name,loc = hit.fetch(:key)
    sites[name] == [[path,loc.fetch("line"),loc.fetch("column")]]
  end

  # A direct reference can escape through a local alias, a container, or a send.
  # Keep comparison operands as an explicit purity premise in the evidence.
  def other_uses(fn, arg)
    checks = []
    ns = nodes(fn)
    ns.grep(Prism::LocalVariableReadNode).each do |read|
      next unless read.name == arg.name && read != arg
      args = ns.grep(Prism::ArgumentsNode).find { _1.arguments == [read] }
      return unless args
      parent = ns.grep(Prism::CallNode).find { _1.arguments == args }
      return unless parent && parent.name == :== && !parent.block && parent.receiver
      checks << {line:read.location.start_line, assumes:"comparison neither changes nor retains the tuple"}
    end
    checks
  end


  def nodes(n)
    list = [n]
    list.each { list.concat(_1.compact_child_nodes) }
  end

  def local?(n, name)
    Prism::LocalVariableReadNode === n && n.name == name && n.depth.zero?
  end

  def bare_edges(ns, name)
    ns.grep(Prism::CallNode).select { _1.name == name && !_1.receiver }
  end

  def route(fns, mid, owner, path, indexes)
    return unless mid.parameters&.requireds&.one? && Prism::StatementsNode === mid.body
    input = mid.parameters.requireds.first
    return unless Prism::RequiredParameterNode === input
    split = mid.body.body.first
    return unless Prism::MultiWriteNode === split && local?(split.value,input.name) &&
      split.lefts.size >= 2 && !split.rest && split.rights.empty? &&
      split.lefts.all? { Prism::LocalVariableTargetNode === _1 }
    ns = fns.flat_map { nodes(_1) }
    callers = bare_edges(ns,mid.name)
    return unless callers.one?
    edge = callers.first
    return unless edge.arguments&.arguments&.one? && !edge.block
    arg = edge.arguments.arguments.first
    return unless Prism::LocalVariableReadNode === arg && arg.depth.zero?
    from = fns.find { nodes(_1).include?(edge) }
    return unless from && Prism::StatementsNode === from.body
    write = from.body.body.first
    return unless Prism::LocalVariableWriteNode === write && write.name == arg.name &&
      Prism::ArrayNode === write.value && write.value.elements.size == split.lefts.size &&
      write.value.elements.none? { Prism::SplatNode === _1 }
    return unless nodes(from).count { |n| n.type.to_s.start_with?("local_variable") && !n.is_a?(Prism::LocalVariableReadNode) && n.name == arg.name } == 1
    checks = other_uses(from,arg)
    return unless checks
    via = ShortExits.witness(edge,path,indexes)
    return unless via && via[:call]["method_decls"] == ["::#{owner}.#{mid.name}"]
    split.lefts.each_with_index.filter_map do |target,i|
      v = write.value.elements[i]
      next unless Prism::CallNode === v && v.name == :presence && !v.arguments && !v.block && !v.safe_navigation?
      hit = ShortExits.witness(v,path,indexes)
      next unless hit && hit[:call]["method_decls"] == ["::Object#presence"] &&
        ["(::String | nil)","(nil | ::String)","::String"].include?(hit[:call]["receiver_type"])
      next unless nodes(mid).count { |n| n.type.to_s.start_with?("local_variable") && !n.is_a?(Prism::LocalVariableReadNode) && n.name == target.name } == 1
      used = nodes(mid).grep(Prism::CallNode).select { |c| !c.receiver && !c.block &&
        c.arguments&.arguments&.one? && local?(c.arguments.arguments.first,target.name) }
      next unless used.one? && bare_edges(ns,used.first.name).one?
      call = used.first
      last = ShortExits.witness(call,path,indexes)
      next unless last && last[:call]["method_decls"] == ["::#{owner}.#{call.name}"]
      {key:[owner,"singleton",call.name.to_s],via:,hit:,last:,checks:,index:i,width:split.lefts.size,local:target.name}
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root,full,counter,prior,out,*reports = ARGV
  require File.expand_path(counter)
  raise unless reports.size == 2
  indexes = reports.map { ShortExits.index(_1) }
  data = JSON.parse(File.read(prior))
  file = "#{full}/facts.json"
  raise unless data["boot"] == Digest::SHA256.file(file).hexdigest
  facts = JSON.parse(File.read(file))
  base = ModelCoverage.index("#{full}/sig/sigfactory")
  sites, manifest = TupleBridge.audit(root)
  data["sources"].each do |path,sha|
    next unless path.start_with?("app/models/")
    src = "#{root}/#{path}"
    raise unless sha == Digest::SHA256.file(src).hexdigest && sha == facts["inputs"]["files"][path]
    tree = Prism.parse_file(src)
    raise unless tree.success?
    tree.value.statements.body.grep(Prism::ClassNode).each do |cls|
      owner = cls.constant_path.slice
      ns = facts["namespaces"].select { _1["name"] == owner }
      next unless ns.one? && Prism::StatementsNode === cls.body
      fns = cls.body.body.grep(Prism::SingletonClassNode).select { Prism::SelfNode === _1.expression && Prism::StatementsNode === _1.body }
        .flat_map { _1.body.body.grep(Prism::DefNode) }
      fns.each do |mid|
        Array(TupleBridge.route(fns,mid,owner,path,indexes)).each do |route|
          next unless [:via,:last].all? { TupleBridge.unique?(sites,path,route.fetch(_1)) }
          key = route[:key]
          next unless [mid.name.to_s,key.last].all? { |n| ns.first["defined_methods"].one? { _1["singleton"] && _1["name"] == n && _1["visibility"] == "private" } }
          next if data["evidence"].any? { _1["key"] == key }
          next unless base[key].one? && base[key].first.overloads.one? && !base[key].first.overloading?
          before = base[key].first.overloads.first.method_type.to_s
          next unless /\A\(untyped [a-z_]\w*\)/.match?(before)
          after = before.sub("untyped","::String?")
          RBS::Parser.parse_method_type(after)
          origin = {path:,sha:,route:,manifest:,assumes:"all calls to both private methods are these direct sends; no external edges, alias mutation, reentry or replacement; standard presence and array destructuring"}
          data["evidence"] << {key:,boot:data["boot"],before:,after:,origin:,verified:false}
          p [key,after]
        end
      end
    end
  end
  Dir.mkdir(out)
  File.write("#{out}/evidence.json",JSON.pretty_generate(data))
end
