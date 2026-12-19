require_relative "forward_exit"
root,saved,prior,dest,archive=ARGV
raise if File.exist?(dest)
facts=JSON.parse(File.read("#{saved}/full/facts.json"))
lock=File.binread("#{root}/Gemfile.lock")
digest=Digest::SHA256.file(archive).hexdigest
raise unless lock.lines.any? { _1.strip.end_with?(" sha256=#{digest}") }
deps={}
read=lambda do |path|
  src=File.binread("#{root}/#{path}")
  deps[path]=Digest::SHA256.hexdigest(src)
  raise unless facts.dig("inputs","files",path)==deps[path]
  tree=Prism.parse(src)
  raise path unless tree.success?
  tree.value
end
def definition(tree,name,singleton=false)
  found=all(tree,Prism::DefNode).select { _1.name==name && !!_1.receiver==singleton }
  raise name.to_s unless found.one?
  found.first
end
hook=:after_sign_in_path_for
routes=all(read.call("config/routes.rb"),Prism::CallNode).select { _1.name==:devise_for }
raise unless routes.one? && routes.first.arguments.arguments.first.slice==":users"
model=facts["models"].find { _1["name"]=="User" }
raise unless model && all(read.call(model["path"]),Prism::CallNode).any? { _1.name==:devise }
hosts=facts["controllers"].select { _1["defined"][hook.to_s] }
locations=hosts.map { _1["defined"][hook.to_s] }.uniq
raise unless locations.one?
site=locations.first
target=definition(read.call(site["path"]),hook)
raise unless target.location.start_line==site["line"]
entry=[]
facts["inputs"]["files"].each_key do |path|
  next unless path.start_with?("app/") && path.end_with?(".rb")
  tree=read.call(path)
  all(tree,Prism::CallNode).each do |call|
    next unless [hook,:sign_in_and_redirect].include?(call.name)
    raise "unknown application entry" unless call.name==:sign_in_and_redirect && !call.receiver &&
      call.arguments.arguments.map(&:type)==[:instance_variable_read_node,:keyword_hash_node]
    fn=all(tree,Prism::DefNode).find { all(_1,Prism::CallNode).include?(call) }
    raise unless fn && fn.name==:github
    writes=all(fn,Prism::InstanceVariableWriteNode).select { _1.name==call.arguments.arguments.first.name }
    raise unless writes.one? && writes.first.value.receiver.slice=="GitHubAuthenticator" && writes.first.value.name==:authenticate
    entry<<{path:,byte:call.message_loc.start_offset,source:writes.first.value.location.start_offset}
  end
end
raise unless entry.one?
service=read.call("app/services/git_hub_authenticator.rb")
raise unless definition(service,:authenticate,true).body.slice=="new(auth, current_user).authenticate"
chooser=definition(service,:authenticate).body.body.first
raise unless chooser.predicate.slice=="(user = find_user)" && chooser.statements.body.last.slice=="user" &&
  chooser.subsequent.statements.body.last.receiver.slice=="User" && chooser.subsequent.statements.body.last.name==:create
find=definition(service,:find_user).body.body.first
raise unless [find.left.left,find.left.right,find.right].map(&:name)==[:current_user,:find_by,:find_by] &&
  [find.left.right,find.right].all? { _1.receiver.slice=="User" }
bindings=facts["routes"].filter_map do |r|
  [r["controller"],r["action"]] if r["controller"].to_s.match?(/Devise|Omniauth/)
end.uniq
raise unless bindings.map(&:first).uniq.sort==%w[::Devise::PasswordsController ::Devise::SessionsController ::Users::OmniauthCallbacksController]
edges=[]
Dir.mktmpdir do |dir|
  Gem::Package.new(archive).extract_files(dir)
  Dir.glob("{app,lib}/**/*.rb",base:dir).each do |path|
    next if path.start_with?("lib/generators/") # templates are not runtime Ruby
    tree=Prism.parse_file("#{dir}/#{path}")
    raise path unless tree.success?
    all(tree.value,Prism::CallNode).each do |call|
      next unless [hook,:sign_in_and_redirect].include?(call.name)
      raise unless call.name==hook && !call.receiver && call.arguments.slice=="resource"
      fn=all(tree.value,Prism::DefNode).find { all(_1,Prism::CallNode).include?(call) }
      origin=case path
      when "app/controllers/devise/sessions_controller.rb"
        :session if fn.body.slice.include?("self.resource = warden.authenticate!(auth_options)")
      when "app/controllers/devise/passwords_controller.rb"
        :reset if definition(tree.value,:update).body.slice.include?("self.resource = resource_class.reset_password_by_token(resource_params)")
      when "app/controllers/devise_controller.rb"
        :current if fn.body.slice.include?("resource = warden.user(resource_name)")
      when "lib/devise/controllers/helpers.rb"
        :forward if fn.name==:sign_in_and_redirect && fn.body.slice.include?("resource = args.last || resource_or_scope")
      when "app/controllers/devise/registrations_controller.rb"
        :unmounted unless bindings.any? { _1.first.include?("RegistrationsController") }
      end
      raise path unless origin
      edges<<{origin:,path:,method:fn.name,byte:call.message_loc.start_offset}
    end
  end
end
raise unless edges.map { _1[:origin] }.sort==%i[current forward reset session unmounted]
variants=[:none,:session,:reset,:current,:forward,:unmounted].map do |removed|
  kept=edges.filter_map { |e| e[:origin] unless e[:origin]==:unmounted || e[:origin]==removed }
  {removed:,kept:,type:kept.size==4 ? "::"+model["name"] : nil}
end
type=variants.find { _1[:removed].to_s==ENV.fetch("REVOKE","none") }.fetch(:type)
FileUtils.cp_r(prior,dest)
if type && ENV["ENTRY"]=="mapped"
  path="#{dest}/application_controller.rbs"
  text=File.read(path)
  raise unless text.sub!(/^(  def #{hook}: \()untyped resource/) { "#{$1}#{type} resource" }
  RBS::Parser.parse_signature(text)
  File.write(path,text)
end
p [hosts.size,bindings.size,edges.map { _1[:origin] },type]
File.write(dest+".json",JSON.pretty_generate({site:,entry:,bindings:,edges:,variants:,deps:,verified:false,
  mode:ENV["ENTRY"],digest:,source_lock:Digest::SHA256.hexdigest(lock),boot_lock:facts.dig("inputs","files","Gemfile.lock"),
  boot:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest,
  assumptions:["identical runtime archive, only mapped routes, no direct, reflective or external hook calls",
    "standard Devise mapping, current user and successful strategy or reset return mapped model; no custom overrides",
    "sole app forward has one resource plus options; never infer callback coverage from boot routes alone"]}))
