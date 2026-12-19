require_relative "forward_catalog"
require "yaml"
app,base,core,out=ARGV
sites=JSON.parse(pin("#{base}/sites.json","497ea36426ad45c35bd4425229a0da7b228c76570804dfa83a135021fdd29a2d")).take(23)
flags=JSON.parse(pin("#{base}/accepted.json","c8b1ba6444aa523fa55ef959bedaa8292c6c3dbabbff5efd9717995902876bf6")).first
raise unless flags.count(true)==19
sources=DATA.to_h{|line|sha,path=line.split;[path,pin("#{app}/#{path}",sha)]}
%w[users first_runs].each do |k|
  text=sources.fetch("app/controllers/#{k}_controller.rb")
  raise unless text.include?("params.require(:user).permit(:name, :email_address, :password)")
end
raise unless sources["app/controllers/first_runs_controller.rb"].include?("FirstRun.create!(user_params)")
raise unless sources["app/models/first_run.rb"].include?("User.new(user_params.merge(role: :administrator))")
raise unless sources["app/controllers/users_controller.rb"].include?("User.create!(user_params)")
test=sources.fetch("test/integration/oauth/authorization_code_flow_test.rb")
raise unless test.include?("url = oauth_clients(:claude_code).uid") && test.include?("Oauth::Client.new(uid: url)")
raise unless YAML.safe_load(sources.fetch("test/fixtures/oauth/clients.yml")).dig("claude_code","uid").is_a?(String)
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
FileUtils.cp("#{base}/certificate.json",out)
file="#{out}/sig/user.rbs"
text=pin(file,"31de038c4acef49b294bdfd51588386656b315ad82886cf34de8c187c75da5f9")
params="::ActionController::Parameters"
user="::User & ::User::_Unsaved"
branch="(#{params} attributes) ?{ (#{user}) -> void } -> (#{user})"
raise if text.include?(branch)
raise unless text.sub!(/^  def self\.create: /,"              | #{branch}\n  def self.create: ")
File.write(file,text)
b,map=builder(out)
%w[UsersController FirstRunsController].each do |name|
  m=b.build_instance(map.fetch("::"+name)).methods.fetch(:user_params)
  raise unless m.accessibility==:private && m.method_types.map{|t|t.type.return_type.to_s}==[params]
end
make=->(k,v){{key:k,atom:v}}
rows=sites.zip(flags).filter_map do |site,ok|
  next if ok
  p=site.fetch("packet")
  path,line,method,owner=p["site"]
  next if owner=="Book"
  raise unless sources.fetch(path).lines.fetch(line-1).include?("#{owner}.#{method}(")
  types=b.build_singleton(map.fetch("::"+owner)).methods.fetch(method.to_sym).method_types
  if owner=="User"
    route=method=="new" ? "firstRun" : "direct"
    args=%w[name email_address password].map{|name|make.call(name,"::String")}
    args.unshift(make.call("role",":administrator")) if method=="new"
    matches=types.select{|m|m.type.required_positionals.one? && m.type.required_positionals.first.type.to_s==params}
    raise unless matches.one?
    mt=matches.first.type
    lhs=mt.required_positionals.first.type.to_s
  else
    route="fixture"
    matches=types.select{|m|m.type.optional_keywords.key?(:uid)}
    raise unless matches.one?
    mt=matches.first.type
    lhs=mt.optional_keywords.fetch(:uid).type.to_s
    uid=b.build_instance(map.fetch("::Oauth::Client")).methods.fetch(:uid)
    raise unless uid.method_types.map{|m|m.type.return_type.to_s}==[lhs]
    args=[make.call("uid",lhs)]
  end
  {route:route,site:site.merge("packet"=>p.merge("args"=>args)),lhs:lhs,returns:mt.return_type.to_s}
end
bad=rows.flat_map{|r|[r.merge(lhs:"untyped"),r.merge(returns:"Other")]}
bad+=rows.reject{|r|r[:route]=="fixture"}.map{|r|r.merge(site:r[:site].merge("enabled"=>false))}
path="#{out}/rows.json"
File.write(path,JSON.generate(rows+bad))
log,ok=Open3.capture2e({"LEAN_PATH"=>File.expand_path(core)},"lean","--run","#{__dir__}/PermitInput.lean",path)
raise log unless ok.success? && !log.include?("sorryAx")
raise log unless JSON.parse(log.lines.last)==[true]*3+[false]*8
p rows.map{|r|r[:route]}
abort unless system(RbConfig.ruby,"#{__dir__}/effective.rb",out,"#{out}/effective")
__END__
2e7b5ea90a604ea74fb213e6e0519f9a7679379f231b9db8c19e53c311d094be app/controllers/users_controller.rb
5a044269c7840294e382478d4101b4f5fa48695c6ad924fc3fb5b3d29d8d7055 app/controllers/first_runs_controller.rb
187ccb11baba60cad7308244149a2a44696f9b75da4a6dc199bd7c39831e9944 app/models/first_run.rb
7381ad887e5d90a1f1a82f102a08ad0bea473db0a29525bff781bcc36032aabb test/integration/oauth/authorization_code_flow_test.rb
69b50d80065c43a51c0bca6b5c08a66151aba9a87dc6cc381863809426012296 test/fixtures/oauth/clients.yml
