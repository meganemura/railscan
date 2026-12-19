# Conditional transition system for one fresh receiver. No independent
# writes between the mode guard and cache read unless explicitly injected.
def closure(fault=nil)
  paths={[:other,:unset]=>[]}
  loop do
    size=paths.size
    paths.to_a.each do |(mode,memo),path|
      edges={session:[:other,memo],unrelated:[mode,memo]}
      if memo==:unset
        edges[:miss]=[mode,:nil]
        edges[:hit]=[mode,:token]
      end
      edges[:mark]=[:oauth,memo] if memo==:token || fault==:unguarded
      edges[:invalidate]=[mode,:nil] if fault==:write
      edges[:remove]=[mode,:unset] if fault==:remove
      edges.each{|key,state|paths[state]||=path+[key]}
    end
    break if paths.size==size
  end
  paths
end
[nil,:write,:remove,:unguarded].each do |fault|
  states=closure(fault)
  bad=states.select{|(mode,memo),_| mode==:oauth && memo!=:token}
  raise unless bad.empty? == fault.nil?
  p [fault,states.size,bad.values.min_by(&:size)]
end
