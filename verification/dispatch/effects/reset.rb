require_relative "protocol"

# Only full replacement with a fresh literal after the prior iterator.
# An additional poll is an independent zero-or-more delivery point.
module Reset
  module_function
  def analyze(src,adapter,inventory:nil,cache:{})
    sha = Digest::SHA256.hexdigest(src)
    m = src.match(/; ([ab])\.replace\(\[ParcelTicket\.new\]\); (poll; )?(?=[ab]\.each \{ \|x\| consume\(x\) \}; end\z)/)
    return {keep:false,gaps:[:syntax]} unless m
    prefix = src[0...m.begin(0)] + "; " + src[m.end(0)..]
    key = [prefix,adapter.dup.freeze,inventory].freeze
    base = cache[key] ||= Protocol.analyze(prefix,adapter,inventory:)
    return {keep:false,gaps:base[:gaps]} unless base[:ends]
    cb = base[:spec].last
    paths = base[:ends].map do |id,read,dirty|
      b = base[:states].fetch(id)[2]
      dest = m[1] == "a" ? :a : b
      target = cb.first == :bound || cb[1] == :a ? cb[1] : b
      after = !m[2].nil? && target == read
      [id,read,dest,target,(dirty && read != dest) || after]
    end
    gaps = base[:gaps] - [:external]
    gaps << :external if paths.any?(&:last)
    eq = Inference::Equation.new(paths.empty? ? [] : ["::ParcelTicket"],[],gaps)
    answer = Inference::ResultGraph.new(sink:eq).solve.fetch(:sink)
    {sha:,prefix:base[:sha],adapter:base[:adapter],inventory:,replace:m.begin(0),paths:,gaps:,
      prior:base[:keep],keep:answer.settled?,equation:eq.to_h}
  end
end

if $PROGRAM_NAME == __FILE__
  require_relative "prior"
  adapter = "def register(cb); @saved = cb; nil; end\ndef poll; @count.times { @saved.call(:outside) }; nil; end"
  totals = Hash.new(0)
  CASES.each_with_index do |code,i|
    ["a.method(:<<)", "b.method(:<<)", "->(v) { b << v }"].each_with_index do |cb,k|
      source = code.sub('b=[ParcelTicket.new]; ', "b=[ParcelTicket.new]; register(#{cb}); ").sub(/b = [ab]/,'poll; \0; poll')
      cache = {}
      %w[a b].product([false,true]).each do |dst,post|
        edit = "#{dst}.replace([ParcelTicket.new]); #{post ? 'poll; ' : ''}"
        src = "def run(other); #{source.sub('}; ', "}; #{edit}")}; end"
        result = Reset.analyze(src,adapter,inventory: :sealed_fresh,cache:)
        raise unless result[:paths]
        raise if result[:keep] && BASE[i].first == :limit
        totals[[post,:keep]] += 1 if result[:keep]
        totals[[post,:gain]] += 1 if result[:keep] && !result[:prior]
        totals[[post,:loss]] += 1 if !result[:keep] && result[:prior]
        totals[[post,:cut]] += 1 if result[:gaps].include?(:budget)
        # Isolated programs only. A step limit is never positive evidence.
        harness = Class.new
        harness.const_set(:ParcelTicket,Class.new)
        harness.class_eval(adapter)
        harness.class_eval("def consume(x); @bad = true unless x.is_a?(ParcelTicket); end")
        harness.class_eval(src.gsub("{ |x|", "{ |x| throw :limit if (@steps += 1) > 20;"))
        [0,1,3].each do |count|
          object = harness.new
          object.instance_variable_set(:@count,count)
          object.instance_variable_set(:@steps,0)
          actual = catch(:limit) { object.run(:external); object.instance_variable_get(:@bad) ? :foreign : :safe }
          raise [i,k,dst,post,count].inspect if result[:keep] && actual != :safe
        end
        puts JSON.generate(i:,k:,dst:,post:,keep:result[:keep],gaps:result[:gaps])
      end
    end
  end
  warn totals.inspect
end
