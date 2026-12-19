require_relative "roots"
require_relative "site_paths"
require "active_support"
require "action_view"

# Supplied object IDs belong to one activation. Resolve the bound method's
# field at receiver evaluation. Its argument must be separately effect-safe.
module FieldGraph
  module_function
  def field(source,owner,name)
    parsed = Prism.parse(source)
    return unless parsed.success?
    nodes,parents = SitePaths.walk(parsed.value)
    defs = nodes.select do |d|
      next false unless Prism::DefNode === d && !d.receiver && d.name == name
      scope = parents[d]
      names = []
      while scope
        if Prism::ClassNode === scope || Prism::ModuleNode === scope
          names.unshift(scope.constant_path.slice)
        end
        scope = parents[scope]
      end
      names.join("::") == owner
    end
    return unless defs.size == 1
    d = defs.first
    return unless Prism::StatementsNode === d.body && d.body.body.size == 1
    call = d.body.body.first
    return unless Prism::CallNode === call && call.name == :call && !call.block && !call.safe_navigation?
    return unless Prism::InstanceVariableReadNode === call.receiver
    [call.receiver.name,call.receiver.location.start_offset,call.arguments&.slice]
  end

  def snapshot(field,active,root,arguments:)
    return {} unless field && arguments == :stable
    {
      registry: [:edges,root],
      bound: [:edges,:receiver],
      receiver: [:edges,field.first],
      field.first => [:edges,active],
      saved: [:edges,:inner],
      result_alias: [:edges,:object2],
      inner: [:edges,:object2],
      outer: [:append,1],
      object2: [:append,2],
      original: [:append,0]
    }
  end
end

stream = ActionView::StreamingBuffer.new(->(v){ v })
source = File.binread(stream.method(:safe_concat).source_location.first)
field = FieldGraph.field(source,stream.method(:safe_concat).owner.name,:safe_concat)
raise unless field.first == :@block && field.last == "value.to_s"
[:bound,:saved,:result_alias].each do |root|
  last = nil
  [:inner,:outer,:original].each_with_index do |active,index|
    graph = FieldGraph.snapshot(field,active,root,arguments: :stable)
    proof = Roots.resolve(graph,epoch:1)
    raise unless proof.destinations == [root == :bound ? 2-index : 2]
    raise if last && last.valid?(graph,epoch:1) != (root != :bound)
    last = proof
    puts JSON.generate(root:,active:,field:,proof:proof.to_h,sha:Digest::SHA256.hexdigest(source))
  end
end

# Reentrant conversion changes the field before Proc#call. The current
# send retains the old receiver. Re-reading after conversion is unsound.
old = []
fresh = []
carrier = ActionView::StreamingBuffer.new(->(v){ old << v })
argument = Object.new
argument.define_singleton_method(:to_s) do
  carrier.instance_variable_set(:@block, ->(v){ fresh << v })
  "first"
end
ref = carrier.method(:safe_concat)
ref.call(argument)
ref.call("second")
raise unless old == ["first"] && fresh == ["second"]
raise if Roots.resolve(FieldGraph.snapshot(field,:inner,:bound,arguments: :unknown),epoch:1)
warn [old,fresh].inspect
