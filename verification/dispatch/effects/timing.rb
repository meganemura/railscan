require_relative "retained"

# A single delivery before or after the first binding, even when the
# original array grows and the loop body runs many times.
class Once < Harness
  def deliver(b)
    return if @delivered
    @delivered = true
    fire(b)
  end
end

class Delivery < EffectPath
  def initialize(defs,mode)
    super(defs)
    @mode = mode
  end

  def send_node(n,env)
    case n.name
    when :register_roots
      @a,@b = env.fetch(:a),env.fetch(:b)
    when :deliver
      return :unused if @delivered
      @delivered = true
      target = case @mode
      when :method_a then @a
      when :method_b,:nested_b then @b
      when :proc_b,:refreshed_b then env.fetch(:b)
      when :quiet then return :unused
      else raise Stop,"callback"
      end
      push(n,target,[:injected])
    else return super
    end
    :unused
  end
end

counts = Hash.new(0)
CASES.each_with_index do |code,i|
  rows = [:before,:after].map do |time|
    bind = code[/b = [ab]/]
    body = code.sub("b=[ParcelTicket.new]; ", "b=[ParcelTicket.new]; register_roots; ")
      .sub(bind,time == :before ? "deliver; #{bind}" : "#{bind}; deliver")
    src = "def run#{i}(other); #{body}; end"
    d = Prism.parse(src).value.statements.body.first
    Once.class_eval(src.sub("register_roots","register(a,b,-> { b })")
      .sub("deliver","deliver(b)").gsub("{ |x|", "{ |x| step;"))
    MODES.map do |mode|
      p = Delivery.new({d.name=>d},mode).run(d.name,:external)
      events = p[:events]
      actual = Once.new.exercise(i,mode)
      if events.count { _1.first == :yield } > 20
        raise unless actual == :limit
        result = :limit
      else
        raise if p[:gap]
        seen = events.select { _1.first == :observe }.map { Array === _1.last ? :token : _1.last }
        raise unless actual == seen
        result = seen.all?(:token) ? :safe : :foreign
      end
      counts[[time,result]] += 1
      counts[:new_limit] += 1 if result == :limit && BASE[i].first != :limit
      counts[:old_limit_now_normal] += 1 if result != :limit && BASE[i].first == :limit
      # Do not upgrade earlier timeouts on the strength of a callback.
      puts JSON.generate(i:,time:,mode:,result:,keep:result == :safe && BASE[i].first != :limit)
      result
    end
  end
  rows.first.zip(rows.last).each { |x,y| counts[[x,y]] += 1 if x != y }
end
warn counts.inspect
