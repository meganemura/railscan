# Research model only. Capture before app initialization under a trusted
# interpreter. Runtime references deliberately cannot be read back from JSON.
require "json"
module DirectGuard
  LOOKUP=Module.instance_method(:instance_method)
  OWNER=UnboundMethod.instance_method(:owner)
  IDENTITY=BasicObject.instance_method(:equal?)
  SAME=UnboundMethod.instance_method(:==)
  CORE=LOOKUP.bind_call(Kernel,:send)
  raise unless CORE.source_location.nil? && CORE.original_name==:send
  def self.direct?(head)
    actual=LOOKUP.bind_call(head,:send)
    IDENTITY.bind_call(OWNER.bind_call(actual),Kernel) && SAME.bind_call(CORE,LOOKUP.bind_call(Kernel,:send))
  rescue NameError,TypeError
    false
  end
  # A caller must independently establish lookup head coverage, all
  # value-producing edges, the target binding and the execution interval.
  def self.assess(site)
    missing=%i[exact_heads mandatory raw_selector lexical_lookup stable_interval].reject{|key|site[key]==true}
    missing<<:empty if site[:heads].empty?
    invalid=site[:heads].reject{|h|direct?(h)}
    missing<<:adapter unless invalid.empty?
    {site:site.fetch(:id),heads:site[:heads].map(&:object_id),blocked:invalid.map(&:object_id),
      missing:,exclude_entry:missing.empty?,rename:false}
  end
end
if $PROGRAM_NAME==__FILE__
  host=Class.new
  second=Class.new
  x=host.new
  self_head=x.singleton_class
  proto={exact_heads:true,mandatory:true,raw_selector:true,lexical_lookup:true,stable_interval:true}
  sites=[[host],[self_head],[second],[host,second],[]].each_with_index.map{|hs,i|proto.merge(id:i,heads:hs)}
  run=-> {sites.map{|s|DirectGuard.assess(s)}}
  check=->(expected){raise unless run[].select{|r|r[:exclude_entry]}.map{|r|r[:site]}==expected}
  check[[0,1,2,3]]
  warn "bound comparison: #{DirectGuard::CORE.bind(x)==x.method(:send)}"
  proto.keys.each{|k|raise if DirectGuard.assess(sites.first.merge(k=>false))[:exclude_entry]}
  x.define_singleton_method(:send){|id|__send__(id,1)}
  check[[0,2,3]]
  self_head.remove_method(:send)
  check[[0,1,2,3]]
  mix=Module.new
  host.prepend(mix)
  check[[0,1,2,3]]
  mix.define_method(:send){|id|__send__(id,1)}
  check[[2]]
  mix.remove_method(:send)
  check[[0,1,2,3]]
  second.undef_method(:send)
  check[[0,1]]
  second.alias_method(:send,:__send__)
  check[[0,1]]
  replacement=Class.new
  changed=sites[2].merge(heads:[replacement])
  raise unless DirectGuard.assess(changed)[:exclude_entry] && DirectGuard.assess(changed)[:heads]!=run[][2][:heads]
  puts JSON.generate(run[])
end
