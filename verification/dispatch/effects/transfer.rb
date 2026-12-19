require_relative "replay"

# Sealed fixture methods, the only callback is the modeled escape primitive.
def program(code)
  <<~SRC
    class Token; end
    class Relay
      def start(other, flag)
        a = [Token.new]
        b = a
        @held = a
        #{code}
      end
      private
      def add(x, y); x << y; end
      def field(y); add(@held, y); end
      def reset(x,y); x = []; add(x,y); end
      def leak(x); escape(x); end
      def early(x,y,f); return if f; add(x,y); end
      def left(x,y,f); right(x,y) if f; add(x,y) if x.length == 1; end
      def right(x,y); left(x,y,false); end
      def cycle(x); cycle(x); end
      def aborting(x,y); raise; ensure; add(x,y); end
    end
  SRC
end

scan = 'a.each { |x| consume(x) }'
cases = {
  argument: ["add(b,other); #{scan}", :foreign],
  rebound: ["reset(b,other); #{scan}", :keep],
  field: ["b=[]; field(other); #{scan}", :foreign],
  new_field: ["@held=[]; field(other); #{scan}", :keep],
  saved_receiver: ["a.push((a=[]; other)); b.each { |x| consume(x) }", :foreign],
  other_receiver: ["a.push((a=[Token.new]; other)); #{scan}", :keep],
  early: ["early(b,other,true); #{scan}", :keep],
  correlate: ["early(a,other,flag); #{scan} if flag", :keep],
  branch: ["early(a,other,flag); #{scan}", :foreign],
  recurse: ["left(b,other,true); #{scan}", :foreign],
  divergent: ["cycle(a); #{scan}", :unknown],
  after: ["#{scan}; field(other)", :keep],
  second: ["#{scan}; field(other); #{scan}", :foreign],
  iterator: ["a.each { |x| consume(x); a=[]; field(other) if b.length == 1 }", :foreign],
  detach: ["a.each { |x| consume(x); a=[]; add(a,other) }", :keep],
  ensure: ["begin; aborting(a,other); #{scan}; ensure; #{scan}; end", :foreign],
  return: ["begin; #{scan}; return; ensure; field(other); end", :keep],
  hidden: ["leak(@held); #{scan}", :unknown],
  outside: ["leak([]); #{scan}", :keep],
  later: ["#{scan}; leak(a)", :keep],
  callback: ["a.each { |x| consume(x); leak(b) if a.length == 1 }", :unknown],
  unmodeled: ["send(:field,other); #{scan}", :unknown]
}
counts = Hash.new(0)
cases.each do |name, (code, expected)|
  src = program(code)
  paths = [true,false].map do |flag|
    p = EffectPath.new(table(src), escape: :argument).run(:start, :external, flag.to_s.to_sym)
    unless name == :divergent
      real = runtime(src, :start, :external, flag)
      if p[:gap]
        raise unless real.last.include?(:external)
      else
        seen = p[:events].select { _1.first == :observe }.map(&:last)
        raise [name, real, seen].inspect unless [p[:status], seen] == real
      end
    end
    p
  end
  keep = report(src, name, paths, :Token)
  result = keep ? :keep : paths.any? { _1[:gap] } ? :unknown : :foreign
  raise [name, result, paths.first[:gap]].inspect unless expected == result
  counts[result] += 1
end
warn counts.inspect
