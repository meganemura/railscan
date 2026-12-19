# frozen_string_literal: true

require "tsort"
require "prism"

# Forwarding edges are equations between formal input domains. Only
# non-forwarding producers can seed a component. A component with no
# external evidence does not justify any type, even if internally consistent.
class ForwardingJobs < EnqueueFlow
  def initialize(boot,root)
    super(boot)
    @links = {}
    @jobs.each do |owner,job|
      file = job.fetch("file")
      path = File.join(root,file)
      raise unless Digest::SHA256.file(path).hexdigest == job.fetch("sha")
      ast = Prism.parse_file(path)
      raise path unless ast.success?
      all = [ast.value]
      all.each { all.concat(_1.compact_child_nodes) }
      methods = all.grep(Prism::DefNode).select { _1.name == :perform && _1.location.start_line == job.fetch("line") }
      next unless methods.one?
      nodes = [methods.first.body].compact
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      arg = job.fetch("parameter").to_sym
      next if nodes.any? { |n| n.class.name.include?("LocalVariable") && n.respond_to?(:name) && n.name == arg && !n.is_a?(Prism::LocalVariableReadNode) }
      nodes.grep(Prism::CallNode).each do |node|
        next unless node.name == :perform_later && !node.block && !node.safe_navigation?
        next unless Prism::ConstantReadNode === node.receiver || Prism::ConstantPathNode === node.receiver
        args = node.arguments&.arguments
        next unless args&.one? && Prism::LocalVariableReadNode === args.first && args.first.depth.zero? && args.first.name == arg
        line = node.location.start_line
        next unless all.grep(Prism::CallNode).count { _1.location.start_line == line && _1.name == node.name } == 1
        target = "::#{node.receiver.slice.delete_prefix('::')}"
        @links[[file,line,target]] = owner if @jobs.key?(target)
      end
    end
  end

  def decide(calls)
    deps = @jobs.keys.to_h { [_1,[]] }
    edges = []
    rest = calls.reject do |c|
      target = c.receiver_type.to_s[/\Asingleton\((::[\w:]+)\)\z/,1]
      source = @links[[c.path,c.line,target]]
      next false unless source && c.name == "perform_later" && c.kind == "typed" && !c.spread && c.keywords.empty? &&
        c.arguments.one? && c.arguments.first.first == "lvar" && c.reached == ["::ActiveJob::Enqueuing::ClassMethods#perform_later"]
      deps[target] << source
      edges << {source:,target:,call:c.to_h}
    end
    super(rest)
    data = rounds.last
    resolved = {}
    components = TSort.strongly_connected_components(deps.method(:each_key), ->(job,&b) { deps.fetch(job).each(&b) })
    components.each do |component|
      inputs = component.flat_map { deps.fetch(_1) }.uniq - component
      next if component.any? { data[:blocked].key?(_1) } || inputs.any? { !resolved.key?(_1) }
      evidence = component.flat_map { |job| data[:deliveries].fetch(job,[]).map { _1[:arguments].first.last } }
      types = (evidence + inputs.flat_map { resolved.fetch(_1) }).uniq.sort
      next if types.empty?
      component.each { resolved[_1] = types }
    end
    result = resolved.sort.map do |owner,types|
      Sigfactory::Parameters::Decision.new(owner:,method:"perform",parameter:@jobs.fetch(owner).fetch("parameter"),type:types.join(" | "),reason:nil)
    end
    data.merge!(components:,edges:,proposals:result.map(&:to_h))
    result
  end
end
