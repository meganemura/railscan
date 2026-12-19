# Interpret only a closed grammar. The chain receipt is internal to the fixture.
require_relative "../../../tmp/two/result_graph"
class Internal
  def initialize(chain)
    @chain = chain
    %w[caller callee].each do |k|
      meta = chain.fetch(k)
      file = File.read(meta.fetch("file"))
      raise unless Digest::SHA256.hexdigest(file) == meta.fetch("sha")
      lo,hi = meta.fetch("span")
      src = file.byteslice(lo...hi)
      expected = k == "caller" ? 'def self.delivered?(number) = Tracking::Shipment.find_by!(number: number).delivered?' :
        'def delivered? = scans.exists?(place: "door")'
      raise unless src == expected
    end
  end

  def local?(node)
    case node
    when Prism::StringNode then true
    when Prism::IfNode
      node.predicate.is_a?(Prism::LocalVariableReadNode) && node.subsequent.is_a?(Prism::ElseNode) &&
        [node.statements,node.subsequent.statements].all? { _1.body.one? && local?(_1.body.first) }
    else false
    end
  end

  def project(node,edges)
    body = node.body
    nullable = false
    if body.is_a?(Prism::BeginNode)
      return if body.else_clause
      if (arm = body.rescue_clause)
        return unless arm.slice.strip == "rescue ActiveRecord::RecordNotFound\n    nil" && !arm.subsequent
        nullable = true
        edges << "missing row rescued to nil"
      end
      if body.ensure_clause
        return unless body.ensure_clause.statements&.body&.map(&:slice) == ["nil"]
        edges << "normal ensure preserves incoming exit"
      end
      body = body.statements
    end
    return unless body.is_a?(Prism::StatementsNode)
    steps = body.body.dup
    tail = steps.pop
    return unless tail.is_a?(Prism::CallNode) && tail.name.to_s == @chain["name"] &&
      tail.receiver&.slice == @chain["owner"] && !tail.block && tail.arguments.arguments.one?
    locals = {}
    steps.each do |s|
      case s
      when Prism::LocalVariableWriteNode
        return unless local?(s.value)
        locals[s.name] = true
        edges << ["local literal on every assignment path",s.slice]
      when Prism::UnlessNode
        return unless s.predicate.is_a?(Prism::LocalVariableReadNode) && !s.else_clause &&
          s.statements.body.map(&:slice) == ["return nil"]
        nullable = true
        edges << "early nil exit"
      else return
      end
    end
    arg = tail.arguments.arguments.first
    return unless local?(arg) || (arg.is_a?(Prism::LocalVariableReadNode) && locals[arg.name])
    edges.concat([@chain["caller"],@chain["callee"],"internal fresh literal, uncontaminated earlier effects",
      "standard find_by! miss raises, hit dispatches through association exists?"])
    eq = Inference::Equation
    result = Inference::ResultGraph.new({hit:eq.new(["bool"],[],[]),out:eq.new(nullable ? ["nil"] : [],[:hit],[])}).solve.fetch(:out)
    result.values.to_a.sort.join(" | ") if result.settled?
  end
end
