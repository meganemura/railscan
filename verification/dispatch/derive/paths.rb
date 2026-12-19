# Runs only inside isolated shop. Evidence is conditional on normal dispatch.
require "prism"
require "digest"
Rails.application.eager_load!
require_relative "exits"
class Paths
  include Exits
  attr_reader :edges, :args
  def initialize
    @edges = []
  end

  def fact(rule,type)
    @edges << rule
    type
  end

  def read(m)
    path,line = m.source_location
    return unless path && path.start_with?(Rails.root.to_s + "/")
    src = File.read(path)
    tree = Prism.parse(src)
    return unless tree.success?
    node = tree.value.breadth_first_search do |n|
      n.is_a?(Prism::DefNode) && n.location.start_line == line && n.name == m.original_name
    end
    return unless node
    @edges << {file:path.delete_prefix(Rails.root.to_s+"/"),sha:Digest::SHA256.hexdigest(src),
      owner:m.owner.to_s,method:m.name,span:[node.location.start_offset,node.location.end_offset]}
    node
  end

  def resolve(owner,name)
    return unless name.match?(/\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/)
    prefixes = owner.name.split("::")
    loop do
      key = (prefixes+[name]).join("::")
      if Object.const_defined?(key,false)
        value = Object.const_get(key,false)
        file,line = Object.const_source_location(key,false)
        if file && file.start_with?(Rails.root.to_s+"/") && File.file?(file)
          @edges << {file:file.delete_prefix(Rails.root.to_s+"/"),sha:Digest::SHA256.file(file).hexdigest,constant:key,line:}
        end
        return value
      end
      break if prefixes.empty?
      prefixes.pop
    end
  rescue NameError
    nil
  end

  def infer(owner,singleton,m,depth=0)
    return if depth > 3
    node = read(m)
    return unless node
    @args = m.parameters if depth.zero?
    body = node.body
    return unless body.is_a?(Prism::StatementsNode) && body.body.one?
    n = body.body.first
    extra = alternatives(owner,n) || contextual(owner,singleton,n,depth,m.name)
    return extra if extra
    case n
    when Prism::StringNode,Prism::InterpolatedStringNode
      return fact("Ruby string construction on normal exit","::String")
    when Prism::SymbolNode
      return fact("literal symbol",n.slice) if n.slice.match?(/\A:\w+\z/)
    when Prism::ConstantReadNode,Prism::ConstantPathNode
      value = resolve(owner,n.slice)
      return fact(["frozen string",n.slice],"::String") if value.is_a?(String) && value.frozen?
      if value.is_a?(Array) && value.frozen? && !value.empty? && value.all? { _1.is_a?(String) }
        return fact(["frozen string array",n.slice],"::Array[::String]")
      end
    when Prism::OrNode
      return
    when Prism::AndNode
      # Each normal String conversion either returns a String or raises.
      l,r = n.left,n.right
      if [l,r].all? { |x| x.is_a?(Prism::CallNode) && x.receiver&.slice&.match?(/\AString\(\w+\)\z/) }
        a = infer(String,false,String.instance_method(l.name),depth+1)
        if a == "bool" && String.instance_method(r.name) == String.instance_method(:start_with?)
          return fact("false short-circuits, start_with? returns bool","bool")
        end
      end
    when Prism::CallNode
      recv = n.receiver&.slice
      if n.attribute_write? && n.receiver.is_a?(Prism::SelfNode) &&
          n.arguments.arguments.one? && n.arguments.arguments.first.slice.match?(/\AInteger\(\w+, exception: false\) \|\| 0\z/)
        return fact("attribute assignment returns RHS; Integer conversion or nil fallback","::Integer")
      end
      if recv == "Rails.application.routes.url_helpers" && n.name.to_s.end_with?("_path") &&
          Rails.application.routes.url_helpers.respond_to?(n.name)
        return fact(["named route helper",n.name],"::String")
      end
      if recv == "Rails.application.config" && n.arguments.nil? &&
          Rails.application.config.respond_to?(n.name) && Rails.application.config.public_send(n.name).is_a?(String)
        return fact(["stable config option",n.name],"::String")
      end
      if !singleton && owner == String && recv.nil? && n.name == :match? && n.arguments&.arguments&.first.is_a?(Prism::RegularExpressionNode)
        return fact("String#match?","bool")
      end
      if !singleton && owner == Integer && recv == "self" && n.name == :* && n.arguments.arguments.first.is_a?(Prism::IntegerNode)
        return fact("Integer multiplication","::Integer")
      end
      return fact("Time.now plus seconds","::Time") if owner == Time && singleton && n.slice.match?(/\A(?:Time\.)?now \+ \d+\z/)
      if singleton && owner.is_a?(Class) && owner < ActiveRecord::Base && recv.nil? && n.name == :find_by &&
          owner.method(:find_by).owner == ActiveRecord::Base.method(:find_by).owner && owner.primary_key == "id" &&
          n.arguments&.arguments&.first&.slice&.start_with?("id: ")
        return fact(["Rails find_by normal hit or miss",owner.name,owner.primary_key],"::#{owner.name} | nil")
      end
      return fact("Array#hash","::Integer") if n.name == :hash && n.receiver.is_a?(Prism::ArrayNode)
      if recv && (target = resolve(owner,recv)).is_a?(Module) && target.respond_to?(n.name)
        return infer(target,true,target.method(n.name),depth+1)
      elsif n.receiver.is_a?(Prism::IntegerNode)
        return infer(Integer,false,Integer.instance_method(n.name),depth+1)
      elsif !recv && !n.block
        child = singleton ? owner.method(n.name) : owner.instance_method(n.name)
        return infer(owner,singleton,child,depth+1)
      end
    end
    nil
  rescue NameError
    nil
  end
end

require_relative "internal"
probe = Internal.new(JSON.parse(File.read("chain.json"))) if File.exist?("chain.json")
rows = JSON.parse(File.read(".sigfactory/results.json")).fetch("methods")
out = rows.map do |r|
  x = Paths.new
  owner = Object.const_get(r["owner"])
  m = r["singleton"] ? owner.method(r["name"]) : owner.instance_method(r["name"])
  type = x.infer(owner,r["singleton"],m)
  if probe && owner.name == "DispatchProbe"
    type = probe.project(x.read(m),x.edges)
  end
  r.merge("candidate"=>r["type"] ? nil : type,"dependencies"=>x.edges,"args"=>m.parameters)
rescue NameError
  defs = Dir["test/support/**/*.rb"].flat_map do |file|
    Prism.parse_file(file).value.statements.body.grep(Prism::ClassNode).select { "::"+_1.constant_path.slice == r["owner"] }.flat_map do |cls|
      cls.body.body.grep(Prism::DefNode).select { _1.name.to_s == r["name"] && !_1.receiver }
    end
  end
  r.merge("gap"=>"unresolved boot owner","args"=>(defs.one? ? defs.first.parameters.requireds.map { ["req",_1.name] } : nil))
end
File.write("paths.json",JSON.pretty_generate(out))
out.each { |r| puts r.values_at("owner","name","candidate").inspect if r["candidate"] }
