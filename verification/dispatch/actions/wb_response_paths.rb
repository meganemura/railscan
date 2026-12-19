require "digest"
require "json"
require "rbs"
require "prism"
require "fileutils"
root,full,peer,base,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
digest=Digest::SHA256.file(peer).hexdigest
raise unless digest=="64d41f43b372d673faa41da5800e3b1b43c68c63afa12097a6d833971160d2d1"
files=JSON.parse(File.read(full+"/facts.json")).dig("inputs","files")
paths={"tokens_controller"=>"controllers/oauth/tokens_controller","base_controller"=>"controllers/oauth/base_controller",
 "token_generator"=>"models/oauth/token_generator"}
sites=Hash.new { |h,k| h[k]=[] }
files.each do |path,id|
  next unless path.start_with?("app/") && path.end_with?(".rb")
  raise path unless Digest::SHA256.file(root+"/"+path).hexdigest==id
  tree=Prism.parse_file(root+"/"+path)
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode===n
      hit=case n.name
      when :token_response,:render_oauth_error then n.name
      when :generate
        :generate if path=="app/models/oauth/token_generator.rb" && !n.receiver && n.arguments.arguments.one? && Prism::SymbolNode===n.arguments.arguments.first
      when :rescue_from
        :handler if n.slice.match?(/\Arescue_from Oauth::Error, with: :render_oauth_error\z/)
      end
      sites[hit] << [path,n.location.start_line,id] if hit
    end
    false
  end
end
raise unless sites[:token_response].map { _1[1] }==[54,71,78] && sites[:token_response].all? { _1[0]=="app/controllers/oauth/tokens_controller.rb" }
raise unless sites[:handler].one? && sites[:render_oauth_error].empty? && sites[:generate].size==5
def result(base,file,method)
  src=File.read(base+"/oauth/"+file+".rbs")
  matches=src.lines.select { _1.strip.start_with?("def "+method+": ") }
  raise method unless matches.one?
  matches.first.strip.split(" -> ").last
end
a="::Oauth::AccessToken"
r="::Oauth::RefreshToken"
pair="[#{a}, #{r}]"
raise unless result(base,"authorization_code/redemption","redeem!")==pair
raise unless result(base,"device_grant/redemption","redeem!")==pair+"?"
raise unless result(base,"refresh_token/rotation","rotate!")==r && result(base,"refresh_token","issue_access_token!")==a
edges={54=>[[a,r]],71=>[[a,r],[nil,nil]],78=>[[a,r]]}
# Nil parallel assignment still reaches the callee; raw_token then fails.
peer_defs=RBS::Parser.parse_signature(File.read(peer)).last
plans={
 "tokens_controller"=>["TokensController","token_response",["auth code redemption","device rollback","rotation","raw token writes are generated String or nil","ordinary expiry and scope readers"]],
 "base_controller"=>["BaseController","render_oauth_error",["rescue_from handler entries only"]],
 "token_generator"=>["TokenGenerator","generate",["private Symbol sites only"]]
}
changes={}
FileUtils.cp_r(base,out)
plans.each do |stem,(owner,name,deps)|
  next if deps.include?(ENV["REVOKE"])
  candidates=peer_defs.select { _1.name.to_s=="::Oauth::"+owner }.flat_map(&:members).select { _1.name.to_s==name }
  raise unless candidates.one?
  fn=candidates.first.overloads.first.method_type.type
  file=out+"/oauth/"+stem+".rbs"
  src=File.read(file)
  row=src.lines.select { _1.start_with?("  private def #{name}:") }
  raise unless row.one?
  updated=row.first.dup
  if name=="token_response"
    record=fn.return_type.location.source
    raise unless row.first.end_with?(" -> untyped\n") && record.start_with?("{")
    updated.sub!(/ -> untyped$/, " -> "+record)
    if ENV["NULLABLE"]=="1"
      updated.sub!("untyped access_token",a+"? access_token")
      updated.sub!("untyped refresh_token",r+"? refresh_token")
    end
  else
    raise unless fn.required_positionals.one? && row.first.end_with?(" -> "+fn.return_type.to_s+"\n")
    updated.sub!("(untyped ","("+fn.required_positionals.first.type.to_s+" ")
  end
  src.sub!(row.first,updated)
  RBS::Parser.parse_signature(src)
  File.write(file,src)
  changes[name]=[updated.strip,deps,files.fetch("app/"+paths.fetch(stem)+".rb")]
end
File.write(out+".json",JSON.pretty_generate({boot:,digest:,sites:,edges:,changes:,verified:false,rename:false,
 assumes:["ordinary stable concern dispatch, no reflective private calls","no competing reader or writer changes","nil.raw_token raises before normal record construction"],
 holds:["nonnullable arguments require excluding swallowed rollback"]}))
p changes.keys
