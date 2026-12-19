# frozen_string_literal: true
require "json"
require "digest"
require "prism"
require "rbs"
require_relative "filter_exit"
require_relative "inherited_exit"

module PermitExit
  module_function
  def project(defs, spaces, owner = nil, filters = {})
    nodes = defs.dup
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    blocked = nodes.grep(Prism::CallNode).filter_map do |node|
      next unless Prism::ConstantReadNode === node.receiver && [:new, :create!, :create].include?(node.name)
      arg = node.arguments&.arguments&.first
      arg.name if Prism::CallNode === arg && !arg.receiver
    end
    helpers = {}
    defs.each do |fn|
      fields = derive(fn) { |name| FilterExit.resolve(owner, spaces, filters, name) }
      helpers[fn.name] = fields if fields && defs.one? { _1.name == fn.name }
    end
    defs.each do |fn|
      if (fields = helpers[fn.name])
        if blocked.include?(fn.name)
          next unless ENV["RESEARCH_H9_INPUTS"] == "1"
          fields = fields.merge(projection:"R5-H9-MASS-ASSIGN where consumed by model attribute APIs; withdraw if missing")
        end
        yield fn, fields, "::ActionController::Parameters"
        next
      end
      next unless !fn.receiver && !fn.parameters && Prism::StatementsNode === fn.body && fn.body.body.one?
      call = fn.body.body.first
      next unless call?(call, :new) && Prism::ConstantReadNode === call.receiver && call.arguments&.arguments&.one?
      arg = call.arguments.arguments.first
      next unless Prism::CallNode === arg && !arg.receiver && !arg.arguments && !arg.block && helpers.key?(arg.name)
      model = call.receiver.name.to_s
      chain = []
      name = model
      until !name || chain.include?(name) || name == "ActiveRecord::Base"
        chain << name
        matches = spaces.select { _1["name"] == name }
        break unless matches.one? && matches.first["defined_methods"].none? { _1["singleton"] && _1["name"] == "new" }
        name = matches.first["superclass"]
      end
      next unless name == "ActiveRecord::Base"
      yield fn, {chain:, via:arg.name, helper:helpers.fetch(arg.name),
        premise:"same receiver helper dispatch, lexical model resolution, standard AR.new with non-array Parameters returns model on normal exit"}, "::#{model}"
    end
  end

  def call?(node, name)
    Prism::CallNode === node && node.name == name && !node.block && !node.safe_navigation?
  end

  def derive(fn)
    return unless !fn.receiver && !fn.parameters && Prism::StatementsNode === fn.body && fn.body.body.one?
    node = fn.body.body.first
    filter = nil
    if Prism::CallNode === node && !node.receiver && !node.block && node.arguments && block_given?
      filter = yield node.name
      return unless filter && node.arguments.arguments.drop(1).all? { Prism::SymbolNode === _1 }
      node = node.arguments.arguments.first
    end
    defaults = call?(node, :with_defaults)
    if defaults
      args = node.arguments&.arguments
      return unless args&.one? && Prism::KeywordHashNode === args.first
      return unless args.first.elements.all? { |e| Prism::AssocNode === e && Prism::SymbolNode === e.key &&
        Prism::CallNode === e.value && !e.value.receiver && !e.value.block && !e.value.arguments }
      node = node.receiver
    end
    return unless call?(node, :permit)
    keys = node.arguments&.arguments
    return unless keys&.any? && keys.all? { Prism::SymbolNode === _1 }
    read = node.receiver
    route = [:require, :fetch].find { call?(read, _1) }
    if route
      args = read.arguments&.arguments
      return unless args && Prism::SymbolNode === args.first
      return unless route == :require ? args.one? : args.size == 2 && Prism::HashNode === args.last && args.last.elements.empty?
      read = read.receiver
    end
    return unless call?(read, :params) && !read.receiver && !read.arguments
    {route:route || :direct, key:args&.first&.unescaped, permitted:keys.map(&:unescaped), defaults:, filter:}
  end
end

if $PROGRAM_NAME == __FILE__
  root,full,counter,prior,out = ARGV
  require File.expand_path(counter)
  data = JSON.parse(File.read(prior))
  file = "#{full}/facts.json"
  raise unless data["boot"] == Digest::SHA256.file(file).hexdigest
  facts = JSON.parse(File.read(file))
  base = ModelCoverage.index("#{full}/sig/sigfactory")
  filters = FilterExit.index(root, data["sources"], facts)
  [false, true].each do |inherited|
    data["sources"].each do |path,sha|
      next unless path.start_with?("app/controllers/")
      src = "#{root}/#{path}"
      raise unless sha == Digest::SHA256.file(src).hexdigest && sha == facts["inputs"]["files"][path]
      tree = Prism.parse_file(src)
      raise unless tree.success?
      tree.value.statements.body.grep(Prism::ClassNode).each do |cls|
        owner = cls.constant_path.slice
        ns = facts["namespaces"].select { _1["name"] == owner }
        next unless ns.one? && Prism::StatementsNode === cls.body
        defs = cls.body.body.grep(Prism::DefNode)
        rows = []
        if inherited
          defs.each do |fn|
            type, fields = InheritedExit.union(fn, defs, owner, facts["namespaces"], data["evidence"])
            rows << [fn, fields, type] if type
          end
        else
          PermitExit.project(defs, facts["namespaces"], owner, filters) { |*args| rows << args }
        end
        rows.each do |fn, fields, type|
          next unless fields && defs.one? { _1.name == fn.name }
          key = [owner,"instance",fn.name.to_s]
          next unless ns.first["defined_methods"].one? { !_1["singleton"] && _1["name"] == key.last }
          next if data["evidence"].any? { _1["key"] == key }
          next unless base[key].one? && base[key].first.overloads.one? && !base[key].first.overloading?
          before = base[key].first.overloads.first.method_type.to_s
          next unless before.end_with?(" -> untyped")
          after = before.delete_suffix("untyped")+type
          RBS::Parser.parse_method_type(after)
          origin = {path:,sha:,line:fn.location.start_line,fields:,assumes:"standard Rails controller params, ordinary parsed requests only, no other permit implementation on extracted values, Rails permit and with_defaults preserve Parameters on normal exit, contents unknown"}
          data["evidence"] << {key:,boot:data["boot"],before:,after:,origin:,verified:false}
          p [key,after]
        end
      end
    end
  end
  Dir.mkdir(out)
  File.write("#{out}/evidence.json",JSON.pretty_generate(data))
end
