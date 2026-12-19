require "json"
base,out,held=ARGV
raise unless system("diff","-qr",base,held)
%w[resolve_body account_body tests current concern].zip([
  %w[account verify resolve],%w[account resolve url find],%w[account],
  %w[resolve url find],%w[account verify]
]).each do |mode,expected|
  root=out+"-"+mode
  data=JSON.parse(File.read(root+".json"))
  raise unless data["applied"]==expected && data["held"]==[mode]
  data["rules"].each do |id,(path,name,_)|
    type=expected.include?(id) ? "::request_value" : "untyped"
    raise unless File.read("#{root}/#{path}.rbs").include?("def #{name}: (#{type} client_id)")
  end
  raise unless File.identical?(base,root)==false &&
    File.binread(base+"/embed_provider.rbs")==File.binread(root+"/embed_provider.rbs")
end
