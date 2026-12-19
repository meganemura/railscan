require "digest"
require "json"
require "prism"
root = ARGV.fetch(0)
held = ENV.fetch("HOLD","").split(",")
names = %w[ban_by_user_for_reason! unban_by_user_for_reason! disable_invite_by_user_for_reason! enable_invite_by_user! unban_by_user!]
rules = {
 "user"=>["users","require_logged_in_admin",names-[names[1]]],
 "domain"=>["mod/domains_ban","require_logged_in_moderator",names.take(2)],
 "origin"=>["mod/origins_ban","require_logged_in_moderator",names.take(2)]
}
sites = []
pins = {}
Dir["#{root}/app/**/*.rb"].sort.each do |path|
  file = path.delete_prefix(root+"/")
  pins[file] = Digest::SHA256.file(path).hexdigest
  tree = Prism.parse_file(path)
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode === n && names.include?(n.name.to_s)
      sites << [file,n.name.to_s,n.receiver&.slice,n.arguments&.arguments&.first&.slice,n.location.start_offset,n.location.start_line,n.location.start_column]
    end
    false
  end
end
raise unless sites.size==10 && sites.all? { |file,name,recv,arg,_|
  rules.any? { |_,(controller,_,methods)| file=="app/controllers/#{controller}_controller.rb" && methods.include?(name) } && arg=="@user"
}
reviewed = {
 "users_controller"=>"612f45a8c4c3ac719914f94f3a73189347e0418331ef16fe624cdc234ae92f65",
 "concerns/authenticatable"=>"31646e24fc3a68696741d4a344399d7658041f74fe6ae6bb5cd7add331e40917",
 "mod/mod_controller"=>"f477716ea615dc9776ffe5ac40fb5cb5bd0fe7e3c120b0ffbbbe902b33f8c723",
 "mod/domains_ban_controller"=>"281347279bfc67e58c6e7d46954dc9273d894a2777a27482aa253417f81e506c",
 "mod/origins_ban_controller"=>"db64170173461b12b1ea06aaf487870c4ef2d751038cbb9d887147e01d41df4b"
}
reviewed.each { |file,pin| raise unless pins["app/controllers/#{file}.rb"]==pin }
report = JSON.parse(File.read("#{root}/where94.json")).fetch("files").to_h { |f| [f.fetch("path"),f["calls"]] }
facts = []
rules.each do |model,(controller,callback,methods)|
  text = File.read("tmp/pre-actor97/#{model}.rbs")
  methods.each do |name|
    entries = sites.select { |f,k,*| f=="app/controllers/#{controller}_controller.rb" && k==name }
    raise if entries.empty?
    entries.each do |path,_,_,_,_,line,col|
      calls = report.fetch(path).select { |c| c["method_name"]==name && c["start"]=={"line"=>line,"column"=>col} }
      raise unless calls.one? && calls.first.fetch("method_decls")==["::#{model.capitalize}##{name}"]
    end
    deps = [callback,"ordinary_login","performed_halts","closed_#{model}_#{name}","stable_#{controller}","no_intervening_user_write","standard_dispatch"]
    ok = !held.intersect?(deps)
    facts << {model:,name:,entries:,deps:,ok:}
    text.sub!(/(  def #{Regexp.escape(name)}: \()untyped /) { $1 + "::User " } or raise name if ok
  end
  File.write("#{root}/sig/sigfactory/#{model}.rbs",text)
end
File.write("#{root}/actor97-proof.json",JSON.pretty_generate({pins:,facts:,held:}))
