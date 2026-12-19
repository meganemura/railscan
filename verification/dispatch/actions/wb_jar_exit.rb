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
gem_path="tmp/shopbundle/ruby/3.4.0/gems/actionpack-8.1.4.1/lib/action_dispatch/middleware/cookies.rb"
pin=Digest::SHA256.file(gem_path).hexdigest
raise unless pin=="bc2b700841a3b2e2349aeba2aa26f00be639333981c77b737d6cefba3faf9abf"
def method_body(path,name)
  ast=Prism.parse_file(path)
  raise unless ast.success?
  ast.value.breadth_first_search { |n| Prism::DefNode===n && n.name==name }.body.body
end
call=method_body(root+"/test/test_helpers/session_test_helper.rb",:parsed_cookies)
raise unless call.one? && call.first.name==:build && call.first.receiver.slice=="ActionDispatch::Cookies::CookieJar"
assign,send,last=method_body(gem_path,:build)
raise unless assign.value.name==:new && assign.value.receiver.nil? && send.name==:update &&
  send.receiver.name==assign.name && Prism::LocalVariableReadNode===last && last.name==assign.name
file="/session_test_helper.rbs"
src=File.read(base+file)
raise if Dir[base+"/**/*.rbs"].any? { |f| File.read(f).match?(/(?:class|module) ::ActionDispatch::Cookies\b/) }
FileUtils.cp_r(base,out)
unless hold.any?
  raise unless src.sub!(/(def parsed_cookies: .* -> )untyped$/) { $1+"::ActionDispatch::Cookies::CookieJar" }
  names="class ::ActionDispatch::Cookies\nend\nclass ::ActionDispatch::Cookies::CookieJar\nend\n"
  RBS::Parser.parse_signature(src)
  if ENV["BUILD"]
    names.sub!(/end\n\z/, "  def self.build: [K, V] (::ActionDispatch::Request, ::Hash[K, V]) -> ::ActionDispatch::Cookies::CookieJar\nend\n") or raise
  end
  RBS::Parser.parse_signature(names)
  File.write(out+file,src)
  File.write(out+"/jar_names.rbs",names)
end
File.write(out+".json",JSON.pretty_generate(boot:boot,pin:pin,build:ENV["BUILD"],held:hold,
  lines:[call.first,assign,send,last].map{|n|n.location.start_line},
  requires:["test phase, standard constant lookup, unmodified build and Class#new",
    "update may raise but cannot replace returned local; no block rebinding or reflective writes"],
  verified:false,rename:false))
