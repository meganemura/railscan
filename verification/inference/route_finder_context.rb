# frozen_string_literal: true
require "prism"
require "json"
require "digest"
require "active_support/inflector"

# Contextual only: a routed call is not the method's whole input domain.
module RouteFinderContext
  module_function
  def segments(src)
    tree = Prism.parse(src)
    raise "routes" unless tree.success?
    result = {}
    visit = lambda do |body,parents|
      next unless Prism::StatementsNode === body
      body.body.grep(Prism::CallNode).each do |call|
        next if call.receiver && call.name!=:draw
        args = call.arguments&.arguments.to_a
        keys = parents.dup
        child = keys.dup
        case call.name
        when :draw
          next unless call.receiver&.slice=="Rails.application.routes"
        when :namespace
          next unless args.one? && Prism::SymbolNode === args.first
        when :scope
          next unless args.all? { Prism::KeywordHashNode === _1 && _1.elements.all? { |e| Prism::AssocNode === e && e.key.slice=="module:" } }
        when :resources,:resource
          next unless Prism::SymbolNode === args.first && args.size<=2
          next unless args.size==1 || (Prism::KeywordHashNode === args.last && args.last.elements.all? { |e| Prism::AssocNode === e && %w[only: except: controller: module:].include?(e.key.slice) })
          if call.name==:resources
            child << ActiveSupport::Inflector.singularize(args.first.unescaped)+"_id"
            keys << "id"
          end
        when :get,:post
          next unless Prism::StringNode === args.first && args.first.unescaped.match?(%r{\A/?[\w:/.-]+\z})
          keys.concat(args.first.unescaped.split("/").grep(/\A:\w+\z/).map { _1.delete_prefix(":") })
        else
          next
        end
        if %i[resources resource get post].include?(call.name)
          line = call.location.start_line
          raise "ambiguous route" if result.key?(line)
          result[line] = [keys,call.name.to_s]
        end
        visit.call(call.block.body,child) if Prism::BlockNode === call.block
      end
    end
    visit.call(tree.value.statements,[])
    result
  end
  def scalar?(definition,action,key)
    return false unless definition
    keys,kind = definition
    return false if kind=="resources" && key=="id" && !%w[show edit update destroy].include?(action)
    keys.count(key)==1
  end
  def hosts(spaces,owner)
    names = [owner]
    loop do
      add = spaces.select { |s| s["includes"].include?(owner) || names.include?(s["superclass"]) }.map { _1["name"] } - names
      break if add.empty?
      names.concat(add)
    end
    names.map { "::"+_1 }
  end
end

if $PROGRAM_NAME==__FILE__
  boot,ledger,app,out = ARGV
  facts = JSON.parse(File.read(boot))
  data = JSON.parse(File.read(ledger))
  raise unless Digest::SHA256.file(boot).hexdigest==data["boot"]
  read = lambda do |path|
    src = File.read(File.join(app,path))
    raise path unless Digest::SHA256.hexdigest(src)==data["sources"].fetch(path)
    src
  end
  routes = "config/routes.rb"
  segments = RouteFinderContext.segments(read.call(routes))
  rows = []
  data["evidence"].each do |entry|
    owner,kind,name = entry["key"]
    next unless kind=="instance" && entry["after"].include?("::Array[") && entry["origin"]["path"]
    path = entry["origin"]["path"]
    next unless path.start_with?("app/controllers/")
    tree = Prism.parse(read.call(path))
    raise unless tree.success?
    mod = tree.value.statements.body.first
    next unless mod.constant_path.slice==owner
    defs = mod.body.body.grep(Prism::DefNode).select { !_1.receiver && _1.name.to_s==name }
    next unless defs.one?
    q = [defs.first]
    q.each { q.concat(_1.compact_child_nodes) }
    finds = q.grep(Prism::CallNode).select { _1.name==:find && !_1.block && _1.arguments&.arguments&.one? }
    next unless finds.one?
    key = finds.first.arguments.arguments.first.slice[/\Aparams\[:(\w+)\]\z/,1]
    next unless key
    type = entry["after"][/::Array\[(::[\w:]+)\]/,1] or next
    narrow = type+(entry["after"].include?(" | nil") ? "?" : "")
    hosts = RouteFinderContext.hosts(facts["namespaces"],owner)
    facts["controllers"].select { hosts.include?(_1["name"]) }.each do |controller|
      callbacks = controller["callbacks"].select { _1["method"]==name }
      next unless callbacks.one?
      cb = callbacks.first
      facts["routes"].select { _1["controller"]==controller["name"] }.each do |route|
        action = route["action"]
        next if (cb["only"] && !cb["only"].include?(action)) || cb["except"].include?(action)
        definition = (route["path"]==routes && !route["reason"]) ? segments[route["line"]] : nil
        declared = controller.fetch("actions").include?(action)
        ok = declared && !cb["conditional"] && route["path"]==routes && !route["reason"] && RouteFinderContext.scalar?(definition,action,key)
        rows << {key:entry["key"],callback:cb,route:,declared:,param:key,segments:definition,context:ok ? narrow : nil,general:entry["after"],source:data["sources"][path]}
      end
    end
  end
  File.write(out,JSON.pretty_generate({boot:data["boot"],routes:data["sources"][routes],rows:,
    assumes:"standard Rails resource paths, inflections and path precedence, ordinary router entry, callback lookup unchanged, no mutation of path params before read. Keep array alternatives elsewhere."}))
  p [rows.size,rows.count { _1[:context] },rows.group_by { _1[:key] }.transform_values { |v| [v.size,v.count { _1[:context] }] }]
end
