require_relative "wb_callback_matrix"
root,full=ARGV
facts=JSON.parse(File.read(full+"/facts.json"))
base=CallbackMatrix.build(facts,root)
raise unless base.size==2613
sample=base.find{|r|r[:reason]=="candidate" && r[:name]=="set_leafable"}
raise unless sample
["#{sample[:owner]}.chain","#{sample[:owner]}.action_name",sample[:lookup]].each do |key|
  trial=CallbackMatrix.build(facts,root,[key])
  raise unless trial.size==base.size
  base.zip(trial).each do |a,b|
    if key==sample[:lookup] && a[:lookup]==key && a[:reason]=="candidate"
      raise unless b[:reason]=="lookup_changed" && !b[:target]
    elsif key!=sample[:lookup] && a[:owner]==sample[:owner]
      raise unless b[:reason]=="unknown_chain" && !b[:target]
    else
      raise unless a==b
    end
  end
end
raise unless base.any?{|r|r[:reason]=="candidate" && r[:route_count]==0}
puts "entry preservation and three local withdrawals checked"
