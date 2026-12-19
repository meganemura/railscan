require "json"
require "rbs"
require "digest"
dir,base,out=ARGV
pins={"one"=>"479d699e718e5d86161f2f074f14633239b6bd24e65d9da1f45d127fa933c421",
 "attachment"=>"b7b936d55f2837b2bb396d336bb436663befffa523b409a4b29d9bb5f1cd701c",
 "representable"=>"f34a0042473456af8e2b33ead9486f66e7bdb0ae62d27bb85021d95958137fe0"}
pins.each{|k,v|raise unless Digest::SHA256.file(dir+"/"+k+".rb").hexdigest==v}
src=File.read(base+"/storage_support.rbs")
raise unless Digest::SHA256.hexdigest(src)=="db14af834f7cf366e106cba5602daf428d636046cb8e52727cf3160e2e7ef8f5"
hold=ENV.fetch("HOLD","").split(",")
rules={
 "attached?"=>["() -> bool",%w[present]],
 "attach"=>["({ filename: ::String?, io: ::File }) -> ::ActiveStorage::Attached::One?",%w[ordinary_record_reader save]],
 "blob"=>["() -> ::ActiveStorage::Blob?",%w[allow_nil blob_reader]],
 "variable?"=>["() -> (bool | nil)",%w[allow_nil blob_delegate membership]],
 "variant"=>["(::Symbol) -> (::ActiveStorage::Variant | ::ActiveStorage::VariantWithRecord | nil)",%w[allow_nil named_variant variant_class]]}
lines=rules.filter_map{|name,(sig,deps)|"  def #{name}: #{sig}" unless hold.intersect?(deps)}
src.sub!("\nend", "\n"+lines.join("\n")+"\nend") or raise
RBS::Parser.parse_signature(src)
Dir.mkdir(out)
File.write(out+"/storage_support.rbs",src)
File.write(out+".json",JSON.pretty_generate({rules:,hold:,pins:,verified:false,rename:false,
  assumptions:"normal exits only, standard proxy and delegation; variant limited to symbol calls; no claim of acceptance for arbitrary attach inputs"}))
