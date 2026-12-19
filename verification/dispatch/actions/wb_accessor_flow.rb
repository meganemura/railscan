require_relative "tap_path"
require "digest"
require "json"
require "prism"
require "rbs"
require "fileutils"

root,full,base,out = ARGV
raise if File.exist?(out)
boot = Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot == "b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
files = JSON.parse(File.read(full+"/facts.json")).dig("inputs","files")
plans = {
  "api_token"=>{"raw_token"=>"api_token"},
  "oauth/access_token"=>{"raw_token"=>"access_token"},
  "oauth/authorization_code"=>{"raw_code"=>"authorization_code"},
  "oauth/device_grant"=>{"raw_device_code"=>"device_code","raw_approval_code"=>"self.generate_code"},
  "oauth/refresh_token"=>{"raw_token"=>"refresh_token"}
}
fields = plans.values.flat_map(&:keys).uniq
writes = Hash.new { |h,k| h[k] = [] }
attrs = []
paths = {}
calls = []
files.each do |path,id|
  next unless path.start_with?("app/") && path.end_with?(".rb")
  raise path unless Digest::SHA256.file(root+"/"+path).hexdigest == id
  tree = Prism.parse_file(root+"/"+path)
  raise unless tree.success?
  stem = path.delete_prefix("app/models/").delete_suffix(".rb")
  locals = {}
  tree.value.breadth_first_search do |n|
    if Prism::DefNode === n && n.name == :generate! && plans.key?(stem)
      plans.fetch(stem).each do |field,producer|
        next if producer.start_with?("self.")
        raise if paths.key?(stem)
        paths[stem] = TapPath.prove(n,field,"Oauth::TokenGenerator."+producer)
      end
    end
    if Prism::CallNode === n && n.name == :rotate_to?
      calls << [stem,n.location.start_line,n.receiver.nil?,n.arguments.arguments.map(&:slice)]
    end
    if Prism::LocalVariableWriteNode === n && fields.include?(n.name.to_s)
      raise if locals.key?(n.name)
      locals[n.name] = [n.location.start_line,n.value.slice]
    elsif Prism::CallNode === n && n.name == :attr_accessor
      n.arguments.arguments.grep(Prism::SymbolNode).each { attrs << [stem,_1.unescaped] }
    elsif Prism::CallNode === n && n.name.to_s.end_with?("=") && fields.include?(field=n.name.to_s.delete_suffix("="))
      owner = stem == "oauth/refresh_token/rotation" ? "oauth/refresh_token" : stem
      raise path unless plans.fetch(owner).key?(field)
      rhs = n.arguments.arguments.fetch(0)
      writes[[owner,field]] << [path,id,n.location.start_line,n.receiver.slice,rhs.slice,locals]
    end
    false
  end
end
revoke = ENV.fetch("REVOKE","").split
inputs = {}
ledger = []
FileUtils.cp_r(base,out)
plans.each do |stem,rules|
  file = "#{out}/#{stem}.rbs"
  src = File.read(file)
  inputs[stem] = Digest::SHA256.hexdigest(src)
  rules.each do |field,producer|
    raise unless attrs.count([stem,field]) == 1
    sites = writes.fetch([stem,field])
    primary = sites.select { _1.first == "app/models/#{stem}.rb" }
    raise unless primary.one?
    _,_,line,receiver,rhs,locals = primary.first
    own = producer.start_with?("self.")
    raise unless rhs == field && receiver == (own ? "self" : "it")
    start,call = locals.fetch(field.to_sym)
    raise unless start < line && call == (own ? "self.class.generate_code" : "Oauth::TokenGenerator."+producer)
    origin = own ? stem : "oauth/token_generator"
    contract = File.read("#{base}/#{origin}.rbs")
    inputs[origin] = Digest::SHA256.hexdigest(contract)
    rows = contract.lines.select { _1.strip.start_with?("def #{producer}:") }
    reasons = revoke & [producer,stem,"closed","accessor"]
    reasons << "tap binding" unless own || paths[stem]&.last == line
    reasons << "producer" unless rows.one? && rows.first.chomp.end_with?(" -> ::String")
    retry_field = stem == "oauth/refresh_token" && sites.size == 2 && sites.any? { _1[2,3] == [82,"successor","decrypted_successor_raw_token"] }
    reasons << "other writer" unless sites.one? || (retry_field && ENV["ROUNDTRIP"] && !revoke.include?("storage"))
    ledger << [stem,field,producer,sites,reasons]
    next unless reasons.empty?
    [field,field+"="].each do |name|
      rows = src.lines.select { _1.start_with?("  def #{name}:") }
      raise unless rows.one? && rows.first.end_with?(" -> untyped\n")
      row = rows.first.sub(/ -> untyped$/,name == field || retry_field ? " -> ::String?" : " -> ::String")
      row.sub!("(untyped)",retry_field ? "(::String?)" : "(::String)") if name != field
      src.sub!(rows.first,row)
    end
  end
  RBS::Parser.parse_signature(src)
  File.write(file,src)
end
if ENV["ROTATION"]
  raise unless calls == [["oauth/refresh_token/rotation",34,true,["successor"]]]
  model = File.read(base+"/oauth/refresh_token.rbs")
  rotation = "/oauth/refresh_token/rotation.rbs"
  src = File.read(base+rotation)
  inputs[rotation] = Digest::SHA256.hexdigest(src)
  blocked = revoke & %w[closed rotation]
  blocked << "lookup" unless model.include?("include ::Oauth::RefreshToken::Rotation") &&
    model.lines.grep(/^  def self.generate!:/).map { _1.chomp.split(" -> ").last } == ["::Oauth::RefreshToken"]
  ledger << ["rotation","successor","self.class.generate!",calls,blocked]
  if blocked.empty?
    src.sub!("rotate_to?: (untyped successor)", "rotate_to?: (::Oauth::RefreshToken successor)") or raise
  end
  if ENV["ROUNDTRIP"] && (revoke & %w[closed storage]).empty?
    src.sub!(/(def decrypted_successor_raw_token: .* -> )untyped$/) { $1+"::String?" } or raise
  end
  RBS::Parser.parse_signature(src)
  File.write(out+rotation,src)
end
File.write(out+".json",JSON.pretty_generate({boot:,inputs:,paths:,ledger:,verified:false,rename:false,
  assumptions:["frozen direct entries, no reflective, external, mass assignment or other ivar writes",
   "tap yields created instance, stable local and self, approval write conditional",
   "stable attr_accessor writer returns its input, fresh reader starts nil",
   "rotation concern self.class is RefreshToken, successor from normal generate! at L32"],
  storage: ENV["ROUNDTRIP"] && "all historical rows nil or String payloads; normal retrieval preserves payload type; absence or rescued error yields nil"}))
p ledger.map { |s,f,_,_,r| [s,f,r] }
