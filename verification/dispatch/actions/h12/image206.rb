require "digest"
require "json"
root=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
sig="#{root}/sig/sigfactory"
gem="tmp/stock182/ruby-vips-2.3.0.gem"
raise unless Digest::SHA256.file(gem).hexdigest=="e685ec02c13969912debbd98019e50492e12989282da5f37d05f5471442f5374"
pins=%w[models/story_image controllers/story_image_controller jobs/create_story_card_job controllers/stories_controller].to_h{|f|[f,Digest::SHA256.file("#{root}/app/#{f}.rb").hexdigest]}
raise unless pins["models/story_image"]=="e0b132c066d2f074a912feed30a249d1c49c41fabe757e179c76fe567ec58112"
files={"story_image"=>"","create_story_card_job"=>"create_story_card_job","rails"=>"rails","vips/image"=>"image"}.transform_values{|v|File.read("tmp/pre206#{v}.rbs")}
proof=[]
edit=lambda do |file,name,type,deps|
  deps=deps+%w[closed_image_api stable_dispatch]
  active=!deps.intersect?(held)
  proof<<{file:,name:,type:,deps:,active:}
  next unless active
  raise name unless files[file].sub!(/^(  (?:private )?def #{Regexp.escape(name)}: ).*$/){$1+type}
end
image="story_image"
path=%w[rails_path core_pathname closed_image_api stable_dispatch]
entries=%w[closed_new persisted_story global_id short_id_string closed_image_api stable_dispatch]
edit.call("rails","self.public_path","() -> ::Pathname",path)
files[image].sub!("CACHE_DIR: untyped","CACHE_DIR: ::Pathname") unless held.intersect?(path)
files[image].sub!("  def exists?", "  @short_id: ::String\n  def exists?") unless held.intersect?(entries)
edit.call(image,"initialize","(::Story) -> void",entries)
edit.call(image,"path","() -> ::Pathname",path)
edit.call(image,"exists?","() -> bool",path)
edit.call("create_story_card_job","perform","(::Story) -> (0 | nil)",entries+%w[core_rename])
edit.call(image,"generate","(::String?) -> (0 | nil)",entries+%w[story_url core_rename])
v="vips/image"
native=%w[native_registry vips_image]
%w[bands height].each{|m|edit.call(v,m,"() -> ::Integer",native)}
edit.call(v,"self.new_from_file","(::String) -> ::Vips::Image",native+%w[single_loader])
edit.call(v,"self.new_from_buffer","(::String, ::String) -> ::Vips::Image",native+%w[single_loader])
edit.call(v,"write_to_buffer","(::String) -> ::String",native+%w[png_blob])
dynamic=native+%w[method_missing no_override no_optional_outputs]
{"flatten"=>"background: ::Array[::Integer]","resize"=>"::Float","insert"=>"::Vips::Image, ::Integer, ::Integer"}.each do |op,args|
  deps=dynamic+["single_#{op}"]
  active=!held.intersect?(deps)
  proof<<{op:,deps:,active:,synthetic_declaration:true,dispatch:["Vips::Image#method_missing","Vips::Operation.call",op]}
  files[v].sub!(/^class .*$/){|l|l+"\n  def #{op}: (#{args}) -> ::Vips::Image"} if active
end
logo=entries+dynamic+%w[single_loader single_flatten single_resize single_insert png_blob http_string]
edit.call(image,"add_logo","(::String) -> ::String?",logo)
edit.call(image,"generated_card_image","(::String) -> ::String?",logo+%w[dom_text story_url])
edit.call(image,"find_card_image_url","(::String) -> ::String?",%w[dom_text http_string closed_new story_url])
edit.call(image,"fetch_url","(::String) -> ::Net::HTTPSuccess?",%w[dom_text http_string closed_new story_url sponge nonempty_content_type_parts])
files.each{|name,body|File.write("#{sig}/#{name}.rbs",body)}
File.write("#{root}/image206-proof.json",JSON.pretty_generate({pins:,proof:,held:}))
