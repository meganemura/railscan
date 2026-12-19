require "action_controller"
require "action_controller/railtie";ActionController::Base
require_relative "main/lib/sigfactory/contracts"
require_relative "main/lib/sigfactory/definitions"
require_relative "main/lib/sigfactory/signatures"
include Sigfactory
specs=Contracts.read(File.read("main/lib/sigfactory/contracts.json"))
members=specs.flat_map(&:typed).select { !_1.calls.empty? }
raise unless members.map(&:name).sort==%w[redirect_back_or_to redirect_to]
def specs_for(m) = Contracts.read(File.read("main/lib/sigfactory/contracts.json")).find { _1.typed.include?(m) }.premises
def check(members)
  writer=Signatures::Writer.allocate
  rows=Definitions.typed([{"owner"=>"ActionController::Instrumentation","name"=>"redirect_to"},{"owner"=>"ActionController::Redirecting","name"=>"_extract_redirect_to_status"}],Dir.pwd)
  answers=rows.map { |r| Facts::TypedMethod.new(**r.merge(ahead:r[:ahead].map { Facts::Ahead.new(**_1) })) }
  p rows.map { _1[:ahead] }
  members.map { |m| !!writer.send(:displaced_call,m,answers,specs_for(m)) }
end
raise unless check(members)==[false,false]
module ActionController::Instrumentation
  private
  def _extract_redirect_to_status(*) = "302"
end
class C < ActionController::Base;end
p check(members)
members.each do |m|
 c=C.new
 c.set_request! ActionDispatch::TestRequest.create
 c.set_response! ActionDispatch::Response.new
 p [m.name,c.public_send(m.name,"/login")]
end
raise unless check(members)==[true,true]
