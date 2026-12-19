require "prism"
require "json"
dir,mode=ARGV
# Generated fixture sources only. Never evaluate application inputs.
class Probe
  attr_reader :label
  def initialize
    @label="ok"
  end
  def self.take(h) = h.call
end
def lower(source,owner)
  tree=Prism.parse(source)
  raise unless tree.success?
  out=[]
  tree.value.statements.body.each do |stmt|
    dst=nil
    if stmt.is_a?(Prism::LocalVariableWriteNode)
      dst=stmt.name
      stmt=stmt.value
    end
    if stmt.is_a?(Prism::LocalVariableReadNode)
      out << {copy:{target:dst,source:stmt.name}}
      next
    end
    raise unless stmt.is_a?(Prism::CallNode) && !stmt.block
    args=stmt.arguments&.arguments || []
    recv=stmt.receiver
    case stmt.name
    when :method,:public_method,:instance_method,:public_instance_method
      raise unless dst && args.size==1
      ctor={":allocate"=>"raw",":new"=>"ordinary"}.fetch(args.first.slice,"dynamic")
      h=if recv.nil?
        {bound:{owner:owner,ctor:ctor}}
      elsif recv.slice=="Class"
        {unbound:{ctor:ctor}}
      else
        raise
      end
      out << {capture:{target:dst,handle:h}}
    when :bind,:bind_call
      raise unless args.map(&:slice)==["self"]
      out << {bindTo:{target:dst||"$tmp",source:recv.name,owner:owner}}
      out << {invoke:{source:"$tmp"}} if stmt.name==:bind_call
    when :call
      out << {invoke:{source:recv.name}}
    when :take
      out << {escape:{source:args.first.name}}
    when :new
      raise if recv || !args.empty?
    else
      raise stmt.slice
    end
  end
  out
end
cases=[
  ["h=public_method(:allocate); b=h; h=method(:new); b.call",true],
  ["h=Class.instance_method(:allocate); h.bind_call(self)",true],
  ["h=Class.public_instance_method(:allocate); b=h.bind(self); b.call",true],
  ["h=public_method(:new); h.call",false],
  ["h=method(:allocate); new",false],
  ["h=method(:allocate); h=method(:new); h.call",false],
  ["h=method(:allocate); take(h)",true],
  ["h=public_method(which); h.call",true,:new],
  ["h=public_method(which); h.call",true,:allocate]
]
rows=[]
%w[::Search ::FlaggedCommenters ::ShortId ::ShortId::CandidateId ::CommentVoteHydrator::StoryThreadWindow ::Message].each do |owner|
  cases.each do |source,risk,which|
    Probe.define_singleton_method(:which){which}
    val=Probe.class_eval(source).label
    raise if val.nil? && !risk
    rows << [owner,source,which,val,risk,lower(source,owner)]
  end
end
rows << [nil,nil,nil,nil,true,[{escape:{source:"unknown"}}]]
if mode.nil?
  File.write("#{dir}/handles.json",JSON.generate(rows.map(&:last)))
  File.write("#{dir}/handle_inputs.json",JSON.pretty_generate(rows))
  exit
end
load File.join(__dir__,"lb_setter_read.rb")
base=members("#{dir}/closed.rbs")
counts=rows.each_with_index.map do |(owner,_,_,_,risk,_),i|
  actual=members("#{dir}/handle#{i}.rbs")
  expected=base.dup
  base.each do |k,v|
    next unless risk && (!owner || k.first==owner) && !v.include?("nil")
    expected[k]="() -> ("+v.delete_prefix("() -> ").sub(/^\((.*)\)$/, '\1')+" | nil)"
  end
  raise [i,actual.to_a-expected.to_a].inspect unless expected==actual
  (actual.to_a-base.to_a).size
end
p counts.tally
