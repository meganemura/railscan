require "vips"
require "digest"
require "json"

def inspect_op(name,options)
  info=Vips::Introspect.get(name)
  required=info.required_output.map{|o|GObject.g_type_name(o.fetch(:gtype))}
  requested=options & info.optional_output.keys
  unknown=options-info.optional_input.keys-info.optional_output.keys
  chain=Vips::Image.ancestors
  owners=chain.select{|m|[m.public_instance_methods(false),m.protected_instance_methods(false),m.private_instance_methods(false)].any?{|names|names.include?(name.to_sym)}}
  missing=Vips::Image.instance_method(:method_missing)
  eligible=owners.empty? && missing.owner==Vips::Image && required==["VipsImage"] && requested.empty? && unknown.empty?
  {name:,options:,required:,requested:,unknown:,owners:owners.map(&:name),missing:missing.source_location,eligible:}
end

rows={"flatten"=>["background"],"resize"=>[],"insert"=>[]}.map{|op,opts|inspect_op(op,opts)}
raise unless rows.all?{|r|r[:eligible]}
raise if inspect_op("resize",["unknown_option"])[:eligible]
image=Vips::Image.black(10,10,bands:4)
flat=image.flatten(background:[255,255,255])
small=flat.resize(0.5)
combined=flat.insert(small,0,0)
raise unless [flat,small,combined].all?{|x|Vips::Image===x}
raise unless combined.write_to_buffer(".png").is_a?(String)
mx=inspect_op("max",["x"])
raise unless !mx[:eligible] && mx[:requested]==["x"] && image.max(x:true).is_a?(Array)
# Late owner collision: native operation metadata alone is insufficient.
module Shadow213
  def resize(*) = :shadow
end
Vips::Image.prepend(Shadow213)
raise if inspect_op("resize",[])[:eligible]
raise unless flat.resize(0.5)==:shadow && inspect_op("insert",[])[:eligible]
lib=File.realpath(ARGV.fetch(0))
sources=$LOADED_FEATURES.grep(%r{/vips(?:/.*)?\.rb$})+[lib]
pins=sources.to_h{|path|[path,Digest::SHA256.file(path).hexdigest]}
File.write(ARGV.fetch(1),JSON.pretty_generate({version:Vips.version_string,rows:,mx:,pins:,scope:"isolated pre-prepend registry only"}))
p rows.map{|r|[r[:name],r[:required]]}
