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
  raise unless deps[path]==facts.dig("inputs","files",path)
  Prism.parse(src).value
end
def method_node(tree,name)
  xs=all(tree,Prism::DefNode).select { _1.name==name && !_1.receiver }
  raise name.to_s unless xs.one?
  xs.first
end
controller=read.call("app/controllers/repos_controller.rb")
user=read.call("app/models/user.rb")
resource=read.call("app/models/github_fetcher/resource.rb")
repos=read.call("app/models/github_fetcher/repos.rb")
klass=all(repos,Prism::ClassNode).first
raise unless klass.superclass.slice=="Resource" && (all(klass,Prism::DefNode).map(&:name)&%i[as_json response null_response null_response_body]).empty?
raise unless method_node(user,:repos_fetcher).body.body.last.receiver.slice=="GithubFetcher::Repos"
raise unless method_node(resource,:as_json).body.slice=="@as_json ||= response.json_body"
response=method_node(resource,:response)
raise unless response.body.slice.include?("GitHubBub.get(api_path, options)") &&
  response.body.slice.include?("rescue GitHubBub::RequestError") && response.body.slice.include?("null_response(e)") &&
  method_node(resource,:null_response).body.slice=="GitHubBub::Response.new(body: null_response_body.to_json)" &&
  method_node(resource,:null_response_body).body.slice=="{}"
gem_proof=Dir.mktmpdir do |dir|
  Gem::Package.new(archive).extract_files(dir,"lib/*")
  api=Prism.parse_file("#{dir}/lib/git_hub_bub.rb").value
  request=Prism.parse_file("#{dir}/lib/git_hub_bub/request.rb").value
  result=Prism.parse_file("#{dir}/lib/git_hub_bub/response.rb").value
  parse=method_node(result,:json_body)
  raise unless method_node(api,:get).body.slice=="Request.get(*args)" &&
    method_node(request,:get).body.slice.include?("wrap_request") &&
    method_node(request,:wrap_request).body.slice.include?("GitHubBub::Response.create(yield)") &&
    parse.body.slice=="::JSON.parse(body)"
  {digest:,parse:parse.body.slice,byte:parse.name_loc.start_offset}
end
list=method_node(controller,:list)
sites=all(controller,Prism::CallNode).select { _1.name==:cached_repos }.map do |call|
  raise unless all(list,Prism::CallNode).include?(call) && !call.receiver && call.arguments.arguments.size==2
  arg=call.arguments.arguments.last
  raise unless arg.receiver.slice=="current_user" && !arg.arguments && !arg.block
  getter=method_node(user,arg.name)
  exit_node=getter.body.body.last
  raise unless exit_node.name==:as_json && exit_node.receiver.name==:repos_fetcher && all(getter,Prism::ReturnNode).empty?
  {byte:call.message_loc.start_offset,arg:arg.slice,definition:getter.name_loc.start_offset,exit:exit_node.slice}
end
raise unless sites.size==3
FileUtils.cp_r(prior,dest)
if ENV["JSON_EXIT"]=="normal"
  path="#{dest}/repos_controller.rbs"
  text=File.read(path)
  raise unless text.sub!(/^(  private def cached_repos: .*?, )untyped repos_json/) { "#{$1}::sf_json_value repos_json" }
  text << "\ntype sf_json_value = nil | bool | ::Integer | ::Float | ::String | ::Array[::sf_json_value] | ::Hash[::String, ::sf_json_value]\n"
  RBS::Parser.parse_signature(text)
  File.write(path,text)
end
p sites.map { _1[:arg] }
File.write(dest+".json",JSON.pretty_generate({sites:,deps:,gem_proof:,verified:false,source_lock:Digest::SHA256.hexdigest(lock),
  boot_lock:facts.dig("inputs","files","Gemfile.lock"),boot:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest,
  assumptions:["only indexed private callers, current_user is User, normal constructor and method dispatch",
    "same gem loaded, fresh fetcher and JSON.parse defaults; valid response may be any JSON, request error maps to empty object",
    "exceptions before cached_repos excluded; cache hits do not require sort_by-compatible values"]}))
