require "open3"
require "json"
require "prism"

# Closed fixtures only. Types below are supplied hypotheses, not Steep output.
rows = []
%i[each loop rescue ensure lambda].each do |kind|
  [["nil","v",:untyped],["nil","v",:integer],["nil","nil",:nil],
   ["1","v",:integer],["1","nil",:nil]].each do |init,rhs,type|
    write = "x = #{rhs}"
    stmt = case kind
           when :each then "xs.each { |v| #{write} }"
           when :loop then "while xs.any?; v = xs.shift; #{write}; end"
           when :rescue then "begin; raise 'x' if v; rescue RuntimeError; #{write}; end"
           when :ensure then "begin; 0; ensure; #{write} if v; end"
           when :lambda then "f = -> { #{write} }; f.call if v"
           end
    src = "def f(xs); x = #{init}; v = xs.last; #{stmt}; x; end"
    raise unless Prism.parse(src).success?
    obj = Object.new
    obj.singleton_class.class_eval(src)
    [[],[0],[1,2]].each do |xs|
      result = obj.f(xs.dup)
      same = init == "nil" ? result.nil? : Integer === result
      compatible = (init == "nil" ? type == :nil : type == :integer)
      evidence = {initialized:true,firstTyped:true,complete:true,clean:true,
                  sites:[{typed:type != :untyped,subtype:compatible || type == :untyped}]}
      rows << [evidence,compatible,same]
    end
  end
end
good = rows.find { |_,ok,_| ok }.first
%i[initialized firstTyped complete clean].each { |k| rows << [good.merge(k=>false),false,true] }
rows << [good.merge(sites:good[:sites]+[{typed:false,subtype:true}]),false,true]
# Missing dominance and a skipped check can both falsify a clean first type.
def skipped(flag)
  x = 1 if flag
  x
end
raise unless skipped(false).nil?
data = rows.map { |e,| JSON.generate(e)+"\n" }.join
out,status = Open3.capture2("lean","--run","ReachCheck.lean",stdin_data:data)
abort out unless status.success?
got = out.lines.map { |l| JSON.parse(l) }
raise unless got == rows.map { |_,ok,_| ok }
raise if got.zip(rows).any? { |ok,(_,_,same)| ok && !same }
puts "MRI 75, retained #{got.count(true)}, observed escapes #{rows.count { |_,_,same| !same }}, revoked 5"
