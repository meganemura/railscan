require_relative "forward_catalog"
base,facts,rails,out=ARGV
views=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b")).fetch("views")
parent=JSON.parse(pin("#{base}/view.json","a70ae04bece6b3c028d24044914d2e93232cc7a8724b57df40b0f03a305cd683"))
require_relative "emit_view"
app=ARGV.fetch(4)
flash="2f4eebaf1bd67cf6e52c65b829b785990e3b0bf6fa75198b0d9dba50eba0447f"
cookies="46482f3c6fd3960623acf830e05a26e4375377dbbcd677af81faa7ae81877710"
raise unless pin("#{rails}/flash.rb",flash).include?('request.flash[:#{type}]')
raise unless pin("#{rails}/cookies.rb",cookies).include?("request.cookie_jar")
inputs={}
writes=[]
Dir.glob("#{app}/{app,config,lib}/**/*.rb").sort.each do |path|
  bytes=File.binread(path)
  rel=path.delete_prefix(app+"/")
  inputs[rel]=Digest::SHA256.hexdigest(bytes)
  next unless bytes.match?(/\b(flash|alert|notice)\b/)
  t=Prism.parse(bytes)
  raise path unless t.success?
  nodes=[t.value]
  nodes.each{|x|nodes.concat x.compact_child_nodes}
  nodes.grep(Prism::CallNode).each do |x|
    if x.receiver&.slice=="flash"
      k,v=x.arguments.arguments
      raise path unless x.name==:[]= && k.slice==":alert" && Prism::StringNode===v
      writes<<[rel,x.location.start_line]
    elsif x.name==:redirect_to
      raise path if x.slice.match?(/\b(flash|alert|notice):/)
    end
  end
end
raise unless writes==[["app/controllers/sessions_controller.rb",30]]
log,ok=Open3.capture2e("lean","#{__dir__}/RequestHistory.lean")
raise log unless ok.success? && !log.include?("sorryAx")
api={"alert"=>"::String?","notice"=>"nil","cookies"=>"::ActionDispatch::Cookies::CookieJar"}
sources=api.keys.to_h{|k|[k,k=="cookies" ? ["controller:ActionController::Cookies",cookies] : ["controller:ActionController::Flash",flash]]}
emit_view(base,out,views,parent,api,sources)
File.write("#{out}/history_inputs.json",JSON.generate({inputs:,writes:,
  requires:"fresh session, every flash write covered, no external or indirect writers, standard CookieJar and helper dispatch"}))
