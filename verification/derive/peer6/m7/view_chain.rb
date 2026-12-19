require_relative "forward_catalog"
base,facts,rails,out=ARGV
views=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b")).fetch("views")
parent=JSON.parse(pin("#{base}/view.json","b0f75edcc83d8b422bcacb27530d1a72b19f5faaa15d42ef6cc7bb294f6fa7b2"))
require_relative "emit_view"
require "tempfile"
def tails(x)
  case x
  when Prism::IfNode
    tails(x.statements.body.last)+tails(x.subsequent)
  when Prism::ElseNode
    tails(x.statements.body.last)
  when Prism::CallNode
    if x.receiver&.slice=="tag"
      ["tag"]
    elsif x.receiver&.slice=="Turbo::Streams::TagBuilder" && x.name==:new
      ["newBuilder"]
    else
      raise x.slice if x.receiver
      [x.name.to_s]
    end
  else raise x.slice
  end
end
sources={}
rules=[]
DATA.each_line do |line|
  sha,path=line.split
  parsed=Prism.parse(pin("#{rails}/#{path}",sha))
  raise path unless parsed.success?
  mod=parsed.value.statements.body.fetch(0)
  mod.body.body.each do |node|
    break if Prism::CallNode===node && node.name==:private
    next unless Prism::DefNode===node
    name=node.name.to_s
    raise name if sources.key?(name)
    sources[name]=[mod.constant_path.slice,sha]
    rules<<{name:,tails:tails(node.body.body.last)}
  end
end
def infer(rules)
  Tempfile.create("viewrules") do |f|
    f.write(JSON.generate(rules))
    f.flush
    log,ok=Open3.capture2e("lean","--run","#{__dir__}/ViewChain.lean",f.path)
    raise log unless ok.success? && !log.include?("sorryAx")
    JSON.parse(log.lines.last)
  end
end
api=sources.keys.zip(infer(rules)).to_h
raise if api.value?("")
bad=rules.map{|r|r[:name]=="turbo_stream_action_tag" ? r.merge(tails:r[:tails]+["unknown"]) : r}
cut=sources.keys.zip(infer(bad)).to_h
raise unless cut.select{|k,v|v.empty?}.keys.sort==%w[turbo_stream_action_tag turbo_stream_refresh_tag]
emit_view(base,out,views,parent,api,sources)
File.write("#{out}/rules.json",JSON.generate({rules:,api:,cut:}))
__END__
651432fe39dcc29a8ca97d3becd437c9ae3281a7ece7baef3e90058d2e0bb33f  importmap-rails-2.0.1/app/helpers/importmap/importmap_tags_helper.rb
0191e828653c5ca50b33b04b466a136d336482fcc05529ed8aea4e91f0e937dc  turbo-rails-2.0.11/app/helpers/turbo/drive_helper.rb
213180f80524f5beaa63c7250daeaab08dfd465c3858315da89af48aea9a0a17  turbo-rails-2.0.11/app/helpers/turbo/frames_helper.rb
fe5389eb39a9b5b43b641f670ceb03cae5cbd9b134cca8a021010dec200f9939  turbo-rails-2.0.11/app/helpers/turbo/includes_helper.rb
d2b350d7233787cc501c33e7e0cd471289e82b77973cb1cd01070cb4603e0a74  turbo-rails-2.0.11/app/helpers/turbo/streams_helper.rb
911583c7fb1ee2c412af8028d80b39a7062ba1156547671af856cff7ae451f8d  turbo-rails-2.0.11/app/helpers/turbo/streams/action_helper.rb
