require "digest"
require "json"
root = ARGV.fetch(0)
held = ENV.fetch("HOLD","").split(",")
src = "tmp/pre-read73/hat_request.rbs"
text = File.read(src)
pins = {"app/controllers/hat_requests_controller.rb"=>"a056a0b09a375261213058479a3e6b5d93bc887e52d73758579f33716612b87f","app/models/hat_request.rb"=>"9e5374aa2eca822a0e0d9a7f73e0e0eb14f5ecf37d648994ff9fd4445cf51830"}
pins.each { |file,pin| raise unless Digest::SHA256.file("#{root}/#{file}").hexdigest==pin }
deps = {
 actor:%w[require_logged_in_moderator closed_hat_calls ordinary_login no_intervening_user_write],
 update:%w[ordinary_update permitted_except standard_transaction],
 exit:%w[standard_transaction destroy_returns_self ordinary_callbacks]
}
if !held.intersect?(deps[:update])
  text.sub!(/(  def update!: .*?$)/) { $1+"\n             | ((::ActionController::Parameters & ::_AllowedParameters) attributes) -> (true | nil)" } or raise
end
%w[approve reject].each do |name|
  text.sub!(/^  def #{name}_by_user_for_reason!: .*$/) do |line|
    line.sub!("untyped user","::User user") unless held.intersect?(deps[:actor])
    line.sub!(/ -> untyped$/, " -> ::HatRequest?") unless held.intersect?(deps[:exit])
    line
  end or raise
end
File.write("#{root}/sig/sigfactory/hat_request.rbs",text)
File.write("#{root}/hat102-proof.json",JSON.pretty_generate({pins:,deps:,held:,signature:Digest::SHA256.file(src).hexdigest}))
params = File.read("tmp/pre-except104.rbs")
unless held.include?("permitted_except")
  params.sub!("interface ::_AllowedParameters\n","interface ::_AllowedParameters\n  def except: (*untyped) -> (::ActionController::Parameters & ::_AllowedParameters)\n") or raise
end
File.write("#{root}/sig/sigfactory/action_controller/parameters.rbs",params)
