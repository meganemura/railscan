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
edges = Hash.new { |h,k| h[k] = [] }
files.each do |path,id|
  next unless path.start_with?("app/") && path.end_with?(".rb")
  raise path unless Digest::SHA256.file(root+"/"+path).hexdigest == id
  tree = Prism.parse_file(root+"/"+path)
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode === n && %i[redeem! verify_presentation! find_presented! verified?].include?(n.name)
      raise if n.name == :verified? && (n.arguments&.arguments || []).size != (n.receiver&.slice == "Oauth::Pkce" ? 2 : 0)
      edges[n.name] << [path,n.location.start_line,id,n.receiver&.slice]
    end
    false
  end
end
controller = "app/controllers/oauth/tokens_controller.rb"
concern = "app/models/oauth/authorization_code/redemption.rb"
expected = {redeem!: [[controller,51,"code"],[controller,69,"grant"]],
            verify_presentation!: [[concern,7,nil]], find_presented!: [[controller,75,"Oauth::RefreshToken"]],
            verified?: [["app/controllers/oauth/authorizations_controller.rb",100,"@client"],
                        ["app/models/account.rb",31,"client"],[concern,37,"Oauth::Pkce"]]}
raise edges.inspect unless edges.transform_values { |rows| rows.map { _1.values_at(0,1,3) } } == expected

sources = {}
def read_sig(base,stem,sources)
  src = File.read("#{base}/oauth/#{stem}.rbs")
  sources[stem] = Digest::SHA256.hexdigest(src)
  src
end
def result(src, name, type)
  lines = src.lines.select { _1.match?(/^  (private )?def #{Regexp.escape(name)}: /) }
  lines.one? && lines.first.chomp.end_with?(" -> "+type)
end
client = result(read_sig(base,"client",sources),"self.find_by_client_id","(::Oauth::Client | nil)")
audience = result(read_sig(base,"tokens_controller",sources),"requested_audience","(::String | nil)")
code = read_sig(base,"authorization_code",sources)
lookup = result(code,"self.find_by_raw_code","(::Oauth::AuthorizationCode | nil)")
lookup &&= code.include?("include ::Oauth::AuthorizationCode::Redemption")
reader = code.split("interface ::Oauth::AuthorizationCode::_Record\n").fetch(1, "").split("\nend").first.to_s.lines.grep(/^  def code_challenge: /).map(&:strip) == ["def code_challenge: () -> ::String"]

FileUtils.cp_r(base,out)
revoke = ENV.fetch("REVOKE","").split
revoke << "persisted" unless reader
revoke << "client" unless client
revoke << "audience" unless audience
revoke << "lookup" unless lookup
changes = {}
{"authorization_code/redemption"=>%w[redeem! verify_presentation!],
 "refresh_token"=>["self.find_presented!"],"pkce"=>["verified?"]}.each do |stem,names|
  src = read_sig(base,stem,sources)
  names.each do |name|
    rows = src.lines.select { _1.match?(/^  (private )?def #{Regexp.escape(name)}: /) }
    raise name unless rows.one?
    row = rows.first
    updated = row.dup
    deps = ["closed"]
    deps << "persisted" if stem == "pkce"
    deps << "lookup" unless stem == "refresh_token"
    next unless (deps & revoke).empty?
    if stem == "pkce"
      updated.sub!("untyped code_challenge","::String code_challenge") or raise
      changes[name] = {challenge: deps}
    else
      changes[name] = {}
      {"client"=>"::Oauth::Client?", "audience"=>"::String?"}.each do |field,type|
        next if revoke.include?(field)
        updated.sub!(field+": untyped",field+": "+type) or raise
        changes[name][field] = deps + [field]
      end
    end
    src.sub!(row,updated)
  end
  RBS::Parser.parse_signature(src)
  File.write("#{out}/oauth/#{stem}.rbs",src)
end
File.write(out+".json",JSON.pretty_generate({boot:,edges:,sources:,changes:,revoke:,
  excluded:"zero-argument verified? cannot enter two-required-argument body",
  assumptions:{closed:"ordinary stable dispatch and callbacks, all entries in frozen app",
    persisted:"code from find_by after nil guard, intact persisted reader, no competing writes",
    client:"fresh controller, only BaseController L20 assigns client, CLI remains nil",
    audience:"requested_audience contract and unchanged forwarded keyword"},
  holds:%w[redirect_uri code_verifier raw_token],verified:false,rename:false}))
