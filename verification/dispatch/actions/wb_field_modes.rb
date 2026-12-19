require "json"
require "rbconfig"
events=JSON.parse(IO.popen([RbConfig.ruby,__dir__+"/wb_mode_sites.rb",ARGV.fetch(0)], &:read))
raise unless $?.success? && events.map(&:last).sort==%w[api_token instance_variable_or_write_node instance_variable_write_node instance_variable_write_node oauth_token session]
# Least reachable pairs for a fresh controller. Exception before assignment stutters.
def closure(fault)
  reached={[:absent,:other]=>[]}
  reached.keys.tap do |todo|
    until todo.empty?
      pair=todo.shift
      cache,mode=pair
      edges={other:[cache,:other]}
      if cache==:absent
        edges[:store_nil]=[:nil,mode]
        edges[:store_model]=[:model,mode]
      end
      edges[:select]=[cache,:oauth] if cache==:model
      edges[:clear]=[:nil,mode] if fault==:clear
      edges[:mutate]=[cache,:oauth] if fault==:mutate
      edges.each do |event,next_pair|
        next if reached.key?(next_pair)
        reached[next_pair]=reached.fetch(pair)+[event]
        todo << next_pair
      end
    end
  end
  reached
end
normal=closure(nil)
raise unless normal.size==4 && normal.keys.select { |_,mode| mode==:oauth }==[[:model,:oauth]]
puts JSON.generate(events:events,reachable:normal.keys,clear:closure(:clear).fetch([:nil,:oauth]),
  mutate:closure(:mutate).fetch([:absent,:oauth]),requires:["no in-place inquiry mutation","no external cache write","same controller","no reentrant computation"],verified:false)
