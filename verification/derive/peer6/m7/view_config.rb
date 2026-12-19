require_relative "forward_catalog"
base,facts,rails,out=ARGV
views=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b")).fetch("views")
parent=JSON.parse(pin("#{base}/view.json","ab7f5ea21c7bf63a10c475d33d25d0844328c56847198f6fc68d988739a06da0"))
require_relative "emit_view"
pins=DATA.readlines.to_h{|l|sha,path=l.split;[path,sha]}
sources=pins.to_h{|path,sha|[path,pin("#{rails}/#{path}",sha)]}
pin("verification/targets/writebook/config/application.rb","cb75610b42ef8e1a0b1b49b7d455f6f5ed0d89e63dcb397596c9d2148f094ca5")
sanitizer=sources.fetch("sanit/lib/rails/html/sanitizer.rb")
raise unless sanitizer.scan("class SafeListSanitizer < Rails::HTML::Sanitizer").size==2
raise unless sources["engine.rb"].include?("ActionText::ContentHelper.sanitizer = klass.safe_list_sanitizer.new")
raise unless sources["config.rb"].include?("action_text.sanitizer_vendor = Rails::HTML::Sanitizer.best_supported_vendor")
raise unless sources["attachment.rb"].include?("ATTRIBUTES = %w(")
names=%w[sanitizer allowed_tags allowed_attributes scrubber sanitizer_allowed_tags sanitizer_allowed_attributes]
names.take(4).each{|name|raise unless sources["content.rb"].include?("mattr_accessor(:#{name}")}
parsed=Prism.parse(sanitizer)
raise unless parsed.success?
xs=[parsed.value]
xs.each{|x|xs.concat(x.compact_child_nodes)}
%w[DEFAULT_ALLOWED_TAGS DEFAULT_ALLOWED_ATTRIBUTES].each do |name|
  nodes=xs.grep(Prism::ConstantWriteNode).select{|n|n.name.to_s==name}
  raise unless nodes.one?
  ctor=nodes.first.value
  raise unless ctor.name==:freeze
  ctor=ctor.receiver
  raise unless ctor.receiver.slice=="Set" && ctor.name==:new && ctor.arguments.arguments.first.elements.all?{|x|Prism::StringNode===x}
end
log,ok=Open3.capture2e("lean","--run","#{__dir__}/ViewConfig.lean")
raise log unless ok.success? && !log.include?("sorryAx")
plain,html5,changed,vendor,reset=JSON.parse(log.lines.last)
raise unless plain==html5 && reset==plain && changed.count("")==2 && vendor.count("")==3
api=names.zip(plain).to_h
providers=names.to_h{|name|[name,["ActionText::ContentHelper",pins.fetch("content.rb")]]}
emit_view(base,out,views,parent,api,providers)
File.write("#{out}/config.json",JSON.generate({pins:,names:,plain:,html5:,changed:,vendor:,reset:,
  assumes:"No additional config or alias writes, standard Rails defaults, String tag extensions. Writers remain untyped."}))
__END__
90e4b210f3548167848f97b73ccd47ac4a4151d15179bc01e2a43fc1192bc796  config.rb
14bd54451ae14b56f90474523fdaa62b8ea735b103fa692aec08a9d577786009  engine.rb
b7e7fd0c5b1582e31d5ae832457283966f4ba7a7e94debe850f3231a521da531  content.rb
c09ef7cdeeb6f67b3eeb2e6d959fe020cf6c2136c8f60872733556ff41afabd6  attachment.rb
b0558df8d623cf4a2af0e8b20b1d190de0ab6f9589b466973d950ad8be97dc65  sanit/lib/rails/html/sanitizer.rb
