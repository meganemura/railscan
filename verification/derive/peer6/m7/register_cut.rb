require_relative "forward_catalog"
base,out=ARGV
data=JSON.parse(pin("#{base}/path.json","96580a7671e5f808a514f7f781065777fb678481d1b1d343a313c5cc9c6dbd7d"))
deps=data.fetch("requires")+["response body and dispatch","current JSON domain"]
raise unless deps.uniq.size==8
log,ok=Open3.capture2e({"LEAN_PATH"=>File.absolute_path(base)},"lean","#{__dir__}/RegisterCut.lean")
raise log unless ok.success? && !log.include?("sorryAx")
choices=JSON.parse(log.lines.last)
raise unless choices.size==256
Dir.mkdir(out)
ledger=choices.each_with_index.map do |claim,mask|
  active=deps.each_index.select{|i|mask[i]==1}
  expected=if ((0..6).to_a-active).empty?
    "array"
  elsif ([5,6,7]-active).empty?
    "document"
  else
    "hold"
  end
  raise mask.to_s unless claim==expected
  file="#{out}/#{mask}.rbs"
  unless claim=="hold"
    ty=data.fetch(claim=="array" ? "narrow" : "fallback")
    File.write(file,"type registration_payload = #{ty}\n")
    decls=RBS::Parser.parse_signature(File.read(file)).last
    raise unless decls.one? && decls.first.type.to_s==ty
    t=decls.first.type
    if claim=="array"
      raise unless t.fields.fetch(:redirect_uris).to_s=="::Array[::String]"
    else
      raise unless t.optional_fields.fetch(:redirect_uris).to_s=="::oauth_json_value"
    end
  end
  raise unless File.exist?(file)==(claim!="hold")
  {mask:,claim:,needs:deps.values_at(*active)}
end
File.write("#{out}/cuts.json",JSON.generate(ledger))
p choices.tally
