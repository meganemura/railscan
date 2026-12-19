require "json"
require "prism"
require "rbs"
require "digest"
require "fileutils"
root,full,base,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","*.rb","*.erb")
paths=IO.popen(["git","-C",root,"ls-files","-z","--","*.rb","*.erb"], &:read).split("\0")
raise unless $?.success? && !paths.empty?
hold=ENV.fetch("HOLD","").split(",")
facts=JSON.parse(File.read(full+"/facts.json"))
owner="::BooksController"
cb=facts["controllers"].find{|c|c["name"]==owner}["callbacks"].find{|c|c["method"]=="set_book"}
routes=facts["routes"].select{|r|r["controller"]==owner && cb.fetch("only").include?(r["action"])}
raise unless routes.map{|r|r["action"]}.uniq.sort==cb["only"].sort && routes.all?{|r|[40,58].include?(r["line"])}
writes=paths.grep(/^app\/.*\.rb$/).flat_map{|p|
  lines=File.readlines(root+"/"+p); lines.each_index.select{|i|lines[i].match?(/@mcp_server_authenticated\s*=/)}.map{|i|[p,i+1]}}
raise unless writes.one? && writes.first.first=="app/controllers/oauth/base_controller.rb"
mcp=File.read(base+"/oauth/mcp_server.rbs")
raise unless mcp.include?("extend ::Oauth::McpServer") && mcp.match?(/^  def authenticates\?: .* -> bool$/)
raise unless File.read(base+"/oauth/client_metadata_document.rbs").match?(/^  def self.url\?: .* -> bool$/)
rules=[
 ["oauth/base","mcp_server_authenticated?","bool",%w[extend memo equality]],
 ["oauth/base","prevent_response_caching","::String",%w[assignment]],
 ["oauth/tokens","token_exchange?","bool",%w[equality]],
 ["oauth/authorizations","fetches_metadata_document?","bool",%w[url negation]],
 ["users/profiles","changes_sign_in?","bool",%w[key equality]],
 ["books","set_book","::Book",%w[route scalar]]]
raise if File.exist?(out+".json")
FileUtils.cp_r(base,out)
rules.each do |file,name,type,deps|
  next unless (hold & deps).empty?
  path=out+"/"+file+"_controller.rbs"
  sig=File.read(path)
  needle="  private def #{name}: () ?{ (?) -> untyped } -> untyped\n"
  raise unless sig.scan(needle).one?
  sig.sub!(needle,needle.sub(/untyped$/,type))
  RBS::Parser.parse_signature(sig)
  File.write(path,sig)
end
File.write(out+".json",JSON.pretty_generate({boot:,cb:,routes:,writes:,rules:,hold:,verified:false,rename:false,
 assumptions:["standard equality, negation and key predicates, no overrides",
 "fresh controller, no indirect memo writes, extend self lookup unchanged",
 "assignment returns RHS, route-only single path id, ordinary REST and slug routes"]}))
