require_relative "forward_catalog"
require "prism"
app,gemdir,root,inventory,facts,out=ARGV
pin("#{gemdir}/lib/jbuilder/jbuilder.rb","f965e886b4cddc1f41ea2982dde7719f1229885245bb4e109514d541a2dc6f37")
pin("#{gemdir}/lib/jbuilder.rb","54e91ad7fe80f5992ec342589c95a81d79417322bc738280355c2d46a3c170e9")
pin("#{gemdir}/lib/jbuilder/jbuilder_template.rb","8943223963c4edf410604a41f314dfb02fd2ce87424f20a315fdc9a327661f9e")
other=JSON.parse(pin(inventory,"b6e23bbb52138fa34f16664b8afdf99bc61dab42eed05261e12aa147f036e2a1")).last
templates=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b")).fetch("templates")
rows=templates.select{|t|t["handler"]=="jbuilder"}.map do |t|
  path,code=t.fetch_values("path","code")
  raw=File.read("#{app}/#{path}")
  raise path unless code==%{__already_defined = defined?(json); json||=JbuilderTemplate.new(self); #{raw}
      json.target! unless (__already_defined && __already_defined != "method")}
  tree=Prism.parse("def render_template\n"+code+"\nend")
  raise unless tree.success?
  op=tree.value.statements.body.first.body.body.fetch(1)
  raise unless Prism::LocalVariableOrWriteNode===op && op.name==:json
  n=op.value
  raise unless n.receiver.slice=="JbuilderTemplate" && n.name==:new &&
    n.arguments.arguments.map(&:type)==[:self_node] && !n.block
  [path,n.location.start_offset,"new"]
end
raise unless rows.size==13 && rows.sort==other.select{|x|x.first.end_with?(".jbuilder")}.sort
Dir.mkdir(out)
FileUtils.cp_r("#{root}/sig",out)
FileUtils.cp("#{root}/certificate.json",out)
pin("#{out}/sig/jbuilder_template.rbs","7900cd6c2c691333255eecd8055103a7064bd549ed0a565896debafe550e82da")
File.write("#{out}/sig/jbuilder_template.rbs",<<~RBS)
  class ::Jbuilder < ::BasicObject
  end
  class ::JbuilderTemplate < ::Jbuilder
    def initialize: (::ActionView::Base context) -> void
  end
RBS
b,map=builder(out)
map.fetch("::ActionView::Base")
id=map.fetch("::JbuilderTemplate")
ctor=b.build_singleton(id).methods.fetch(:new)
init=b.build_instance(id).methods.fetch(:initialize)
raise unless init.accessibility==:private && ctor.accessibility==:public
c={init:init.method_types.map(&:to_s),ctor:ctor.method_types.map(&:to_s)}
bad=[c.merge(init:[]),c.merge(ctor:[]),c.merge(ctor:c[:ctor]*2),c.merge(init:c[:ctor])]
File.write("#{out}/sites.json",JSON.generate(rows))
data="#{out}/contracts.json"
File.write(data,JSON.generate([c]+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/TemplateNew.lean",data)
raise [c,log].inspect unless ok.success? && JSON.parse(log.lines.last)==[true]+[false]*4
p c
