require_relative "forward_catalog"
base,facts,rails,out=ARGV
views=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b")).fetch("views")
parent=JSON.parse(pin("#{base}/view.json","a657c5cb7fc696d697ec68092b57feb3fbbc8a33d5f2281a266109df631e624c"))
require_relative "emit_view"
require "tempfile"
pin("#{rails}/content_model.rb","90915d2e3157b76911f369e21690b2a2e7105eb789199f31300111eda6ce5d4b")
sources={}
rules=[]
DATA.each_line do |line|
  sha,path,provider,*names=line.split
  parsed=Prism.parse(pin("#{rails}/#{path}",sha))
  raise unless parsed.success?
  xs=[parsed.value]
  xs.each{|x|xs.concat x.compact_child_nodes}
  names.each do |name|
    sources[name]=[provider,sha]
    if name=="turbo_native_app?"
      raise unless xs.any?{|x|x.slice=="alias_method :turbo_native_app?, :hotwire_native_app?"}
      rules<<{name:,tails:["hotwire_native_app?"]}
      next
    end
    defs=xs.grep(Prism::DefNode).select{|n|n.name.to_s==name}
    raise name unless defs.one?
    tail=defs.first.body.body.last
    raise name unless Prism::CallNode===tail
    key=case tail.name
    when :render_attachment_galleries
      raise unless tail.receiver.name==:render_attachments
      "gallery"
    when :[]
      raise unless tail.slice=='request.headers["Turbo-Frame"]'
      "frameHeader"
    else tail.name.to_s
    end
    rules<<{name:,tails:[key]}
  end
end
api=Tempfile.create("more") do |f|
  f.write(JSON.generate(rules))
  f.flush
  log,ok=Open3.capture2e("lean","--run","#{__dir__}/ViewChain.lean",f.path)
  raise log unless ok.success? && !log.include?("sorryAx")
  sources.keys.zip(JSON.parse(log.lines.last)).to_h
end
raise api.inspect if api.value?("")
emit_view(base,out,views,parent,api,sources)
File.write("#{out}/more.json",JSON.generate({rules:,api:}))
__END__
b7e7fd0c5b1582e31d5ae832457283966f4ba7a7e94debe850f3231a521da531 content.rb ActionText::ContentHelper render_action_text_attachment render_action_text_attachments render_action_text_content sanitize_action_text_content sanitize_content_attachment
580d74b810ce9d33d7e040618d5c23641a2cc7909c75743a8d4fec0a9c5b77d2 turbo-rails-2.0.11/app/controllers/turbo/frames/frame_request.rb controller:Turbo::Frames::FrameRequest turbo_frame_request? turbo_frame_request_id
69525438ccb820f34893750908994a401de566d7b138b68aa8aab6bc9a18ce8c turbo-rails-2.0.11/app/controllers/turbo/native/navigation.rb controller:Turbo::Native::Navigation hotwire_native_app? turbo_native_app?
