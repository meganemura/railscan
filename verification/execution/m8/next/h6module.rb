require "action_controller"
require "action_controller/railtie";ActionController::Base
require_relative "redirect/lib/sigfactory/contracts"
require_relative "redirect/lib/sigfactory/definitions"
require_relative "redirect/lib/sigfactory/signatures"
include Sigfactory
specs=Contracts.read(File.read("redirect/lib/sigfactory/contracts.json"))
members=specs.flat_map(&:typed).select { !_1.calls.empty? }
raise unless members.map(&:name).sort==%w[redirect_back_or_to redirect_to]
def check(members)
  writer=Signatures::Writer.allocate
  rows=Definitions.typed([{"owner"=>"ActionController::Instrumentation","name"=>"redirect_to"},{"owner"=>"ActionController::Redirecting","name"=>"_extract_redirect_to_status"}],Dir.pwd)
  answers=rows.map { |r| Facts::TypedMethod.new(**r.merge(ahead:r[:ahead].map { Facts::Ahead.new(**_1) })) }
  p rows.map { _1[:ahead] }
  members.map { |m| !!writer.send(:displaced_call,m,answers) }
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
raise unless check(members)==[false,false]
