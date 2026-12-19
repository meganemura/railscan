require "digest"
require "json"
full,locked,ledger,out=ARGV
boot=File.read(full+"/facts.json")
raise unless Digest::SHA256.hexdigest(boot)=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
facts=JSON.parse(boot)
rows=facts["models"].flat_map do |m|
  m["associations"].filter_map do |a|
    [m["name"],a["name"],a["macro"],a["model"]] if a["name"].start_with?("markdown_")
  end
end
pins={"upload.rb"=>"44ecd8abac4397db6a8dd2c3c1b3ec65d5faf8487a4aff073a26585b7d8f6bcb",
      "strong_parameters.rb"=>"4966d4dd0032e6b10a235fa9628080139801787757db6d70539ba64dd70ed0f5"}
pins.each{|p,h|raise p unless Digest::SHA256.file(locked+"/"+p).hexdigest==h}
j=JSON.parse(File.read(ledger))
raise unless j["boot"]==Digest::SHA256.hexdigest(boot) && j["hold"].empty?
raise unless rows==[["Page","markdown_body","has_one","ActionText::Markdown"]]
images={nil:"empty",bool:"true or false",integer:"signed decimal",float:"numeric, NaN or signed Infinity",
        parameters:"Hash rendering starts with {",array:"starts with [",uploaded_file:"default object rendering starts with #"}
requires=%w[closed_receivers ordinary_reflection inventory stable_conversion stable_value no_intervening_effect request_domain]
missing=ENV.fetch("HOLD","").split(",")
raise unless (missing-requires).empty?
File.write(out,JSON.pretty_generate({edges:j.fetch("edges"),pins:pins,rows:rows,excluded_images:images,
  entry:"Symbol | request_value",guarded:missing.empty? ? "String | Symbol" : nil,
  candidate:missing.empty? ? "Page#body" : nil,requires:requires,missing:missing,verified:false,rename:false}))
