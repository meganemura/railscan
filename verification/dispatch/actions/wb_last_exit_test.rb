require "json"
require "tmpdir"
def attempt(xs,outcomes,clear:false)
  xs.each do |x|
    xs.clear if clear
    case outcomes.shift
    when :ok then return "ok"
    when :fatal then raise ArgumentError
    else raise RuntimeError
    end
  rescue RuntimeError
    raise if x==xs.last
  end
end
stats=Hash.new(0)
(1..4).each do |n|
  %w[a b].repeated_permutation(n) do |xs|
    [:ok,:caught,:fatal].repeated_permutation(n) do |steps|
      begin
        value=attempt(xs.freeze,steps.dup)
        raise "fallthrough" unless value=="ok"
        stats[:returned]+=1
      rescue ArgumentError
        stats[:fatal]+=1
      rescue RuntimeError=>e
        raise unless e.message=="RuntimeError"
        stats[:reraised]+=1
      end
    end
  end
end
raise unless attempt([],[])==[] && attempt(["a"],[:caught],clear:true)==[]
raise unless attempt([Float::NAN],[:caught]).size==1
Dir.mktmpdir do |dir|
  proof=dir+"/proof"
  ["",*%w[producer nonempty stable each equality return handler wrapper]].each do |dep|
    raise unless system({"HOLD"=>dep},RbConfig.ruby,File.join(__dir__,"wb_last_exit.rb"),*ARGV,proof)
    result=JSON.parse(File.read(proof))
    raise unless result["may_complete_each"]==!dep.empty? && result["normal_result"]==(dep.empty? ? "::String" : nil)
  end
end
p stats
