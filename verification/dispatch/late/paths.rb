require_relative "proof"

# A bounded abstract machine over two resolved app methods. A block
# reads the caller's current cell. A returned reference freezes an object
# identity. Unknown statements invalidate the complete caller proof.
class LatePaths
  class Gap < StandardError; end
  def initialize(caller_src,host_src)
    @caller,@host = caller_src,host_src
    @events = []
    @heap = {0=>[],1=>[]}
    @cells = {a:0,b:0}
    @fields = {}
    @next = 2
  end

  def check(facts:[])
    gaps = []
    required = Late::REQUIRED.dup
    begin
      @info = Late.source_info(@caller) or raise Gap,"caller"
      required << Late::FORWARD if @info[:forward]
      gaps.concat(required - facts)
      tree = Prism.parse(@host)
      nodes = tree.value.statements.body
      klass = nodes.first
      raise Gap,"receiver" unless tree.success? && nodes.size == 1 && Prism::ClassNode === klass &&
        klass.constant_path.slice == "Feed" && !klass.superclass && Prism::StatementsNode === klass.body
      defs = klass.body.body
      raise Gap,"inventory" unless defs.size == 2 && defs.all? { |d| Prism::DefNode === d && !d.receiver } &&
        defs.map(&:name).sort == [:each,:fire]
      each,fire = defs.sort_by(&:name)
      raise Gap,"formal" unless !fire.parameters && (!each.parameters || each.parameters.slice == "&block")
      visit(each,:registration)
      if @info[:rebind]
        @cells[:a] = 1
        @events << [:rebind,1]
      end
      if @info[:pop]
        id = @cells[:a]
        @events << [:pop,id,@heap[id].pop]
        @heap[id] << :ticket
      end
      visit(fire,:delivery)
      @events << [:read,@cells[:a]]
      gaps << :foreign if @heap.fetch(@cells[:a]).include?(:foreign)
    rescue Gap => e
      gaps << e.message.to_sym
    end
    eq = Inference::Equation.new(gaps.empty? ? ["::Ticket"] : [],[],gaps)
    answer = Inference::ResultGraph.new(sink:eq).solve.fetch(:sink)
    {sha:[@caller,@host].map { Digest::SHA256.hexdigest(_1) },info:@info,required:,
      events:@events,gaps:,equation:eq.to_h,keep:answer.settled?}
  end

  private

  # Store only suffixes above the literal seed. A sole pop of the seed
  # is immediately followed by a new Ticket in the accepted caller grammar.
  def invoke(offset)
    cell,depth = @info[:origin]
    id = case cell
    when :a,:b then @cells.fetch(cell)
    when :copy
      @next += 1
      @heap[@next] = @heap.fetch(@cells[:a]).dup
      @next
    when :none then nil
    end
    @heap.fetch(@cells.fetch(@info[:append])) << :ticket if @info[:append]
    @events << [:invoke,offset,cell,id,depth]
    [id,depth]
  end

  def value(n,env)
    case n
    when Prism::YieldNode
      raise Gap,"delivery" unless @stage == :registration && n.slice == "yield :ok"
      invoke(n.location.start_offset)
    when Prism::LocalVariableReadNode then env.fetch(n.name) { raise Gap,"local" }
    when Prism::InstanceVariableReadNode then @fields.fetch(n.name) { raise Gap,"field" }
    when Prism::CallNode
      raise Gap,"call" unless n.name == :call && n.receiver && !n.safe_navigation? && !n.block &&
        n.slice == "#{n.receiver.slice}.call(:ok)" && value(n.receiver,env) == :block
      invoke(n.location.start_offset)
    when Prism::NilNode then [nil,0]
    else raise Gap,"value"
    end
  end

  def visit(d,stage)
    @stage = stage
    raise Gap,"body" unless Prism::StatementsNode === d.body
    env = d.parameters ? {block: :block} : {}
    rows = d.body.body
    rows.each do |n|
      case n
      when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode
        v = value(n.value,env)
        dest = Prism::LocalVariableWriteNode === n ? env : @fields
        dest[n.name] = v
        @events << [:store,stage,n.location.start_offset,n.name,v]
      when Prism::UnlessNode
        raise Gap,"guard" unless n.slice == "return unless result.is_a?(Array)"
        v = env[:result]
        raise Gap,"guard_value" unless Array === v
        return unless v.first
      when Prism::IfNode
        raise Gap,"unwrap" unless n.slice == "result = result.first if result.first.is_a?(Array)"
        v = env[:result]
        raise Gap,"unwrap_value" unless Array === v && v.first
        env[:result] = [v.first,0]
      when Prism::CallNode
        raise Gap,"frame_access" if n.slice.include?(".binding")
        if n.name == :<<
          match = /\Aresult((?: << self)+)\z/.match(n.slice)
          v = env[:result]
          raise Gap,"write" unless match && Array === v && v.first
          count = match[1].scan(" << self").length
          @events << [:write,stage,n.location.start_offset,v.first,v.last,count]
          @heap.fetch(v.first).concat([:foreign]*count) if v.last.zero?
        else
          value(n,env)
        end
      when Prism::YieldNode,Prism::NilNode then value(n,env)
      else raise Gap,"statement"
      end
    end
  end
end
