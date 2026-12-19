# frozen_string_literal: true
require "digest"
require "json"
require "prism"

# Research only. A receiver witness by itself does not exclude future
# includes, object extensions, anonymous subclasses, or rebound constants.
module DynamicHost
  module_function

  def trace
    hits = []
    TracePoint.new(:c_call) do |event|
      next unless event.method_id == :define_method && Module === event.self
      hits << [event.path,event.lineno,event.self]
    end.enable { yield }
    hits
  end

  def witness(hits)
    return unless hits.uniq.size == 1
    file,line,target = hits.first
    tree = Prism.parse_file(file)
    return unless tree.success?
    nodes = [tree.value]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    calls = nodes.grep(Prism::CallNode)
    defs = calls.select { _1.name == :define_method && _1.location.start_line == line }
    return unless defs.one? && !defs.first.receiver
    contexts = calls.select do |c|
      c.name == :module_exec && Prism::BlockNode === c.block &&
        Prism::StatementsNode === c.block.body && c.block.body.body.include?(defs.first)
    end
    return unless contexts.one? && contexts.first.receiver&.slice == target.name
    {file:,line:,digest:Digest::SHA256.file(file).hexdigest,host:target.name,
      offset:defs.first.location.start_offset,hits:hits.size,verified:false,
      requires:"exact module_exec target on all calls and stable ancestry of every possible receiver"}
  end

  def disjoint?(name,target)
    singleton = name.start_with?("singleton(") && name.end_with?(")")
    path = singleton ? name.delete_prefix("singleton(").delete_suffix(")") : name
    return false unless path.match?(/\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/)
    type = Object
    path.delete_prefix("::").split("::").each do |key|
      return false unless Module === type && type.const_defined?(key,false) && !type.autoload?(key)
      type = type.const_get(key,false)
    end
    return false unless Module === type
    type = type.singleton_class if singleton
    return false unless Class === type
    descendants = ObjectSpace.each_object(Class).select { |cls| cls <= type }
    descendants.include?(type) && descendants.none? { _1.ancestors.include?(target) }
  end

  module Overlay
    def initialize(texts,hierarchy)
      super
      evidence = JSON.parse(File.read(ENV.fetch("HOST_WITNESS")))
      path = "lib/"+File.basename(evidence.fetch("file"))
      return unless texts[path] && Digest::SHA256.hexdigest(texts[path]) == evidence["digest"]
      label = "define_method at #{path}:#{evidence.fetch("line")}"
      return unless @names[["*",nil]] == label
      @dynamic_target = Object.const_get(evidence.fetch("host"))
      @dynamic_label = @names.delete(["*",nil])
      @disjoint = {}
      @patterns["*"] ||= []
    end

    def matching(host,name)
      if @dynamic_label && host != "*"
        unless @disjoint.key?(host)
          @disjoint[host] = DynamicHost.disjoint?(host,@dynamic_target)
        end
        return @dynamic_label unless @disjoint.fetch(host)
      end
      super
    end
  end
end
