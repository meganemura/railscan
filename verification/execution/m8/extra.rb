require_relative "test/lib/sigfactory/signatures"
require "action_controller"
require_relative "test/lib/sigfactory/keyword_record"
require_relative "test/lib/sigfactory/normal_exit"
include Sigfactory
raise if NormalExit::RETURNS.key?("render")
class RedirectProbe < ActionController::Base
  private
  def _extract_redirect_to_status(*) = "302"
end
c=RedirectProbe.new
c.set_request! ActionDispatch::TestRequest.create
c.set_response! ActionDispatch::Response.new
p [c.method(:redirect_to).owner,c.redirect_to("/login"),c.status]
P=Parameters
K=KeywordRecord
m=P::Method.new("::Box","pack",[Facts::Parameter.new("req","data")],["::Box"],nil,[])
s=P::Call.new("box.rb",1,"pack","typed",nil,nil,["::Box#pack"],[],{"x"=>"::String"},nil)
def pack_site(m,s,text)
  K.apply([m],[s],{"box.rb"=>text}).first
end
a=pack_site(m,s,'pack(x: "x")')
p P.decide([m],[a],[]).first
raise unless pack_site(m,s,'pack(x: "x"); pack(x: 0)')==s
raise unless pack_site(m,s.with(name:"other"),"other(x: 0)")==s.with(name:"other")
class Box
  def run = pack(x:"x")
  def run2 = other(x:0)
  private
  def pack(data)
    before=data[:x]
    data[:x]=false
    [before,data[:x]]
  end
  alias other pack
end
p [Box.new.run,Box.new.run2]
p Signatures.singular_table(Struct.new(:polymorphic,:macro).new(true,"belongs_to")).map(&:first)
names=P.names_in("box.rb","class Box; alias other pack; end")
raise if P.decide([m],[a],names).first.type
raise if P.decide([m],[a,s],[]).first.type
puts "alias and mixed entry revoked"
require_relative "test/lib/sigfactory/definitions"
p Definitions.typed([{"owner"=>"ActionController::Instrumentation","name"=>"redirect_to"},{"owner"=>"ActionController::Redirecting","name"=>"_extract_redirect_to_status"}],Dir.pwd).map { |r| r.values_at(:name,:state,:ahead) }
require_relative "test/lib/sigfactory/contracts"
requested=Contracts.typed(Contracts.read(File.read("src/contracts.json")))
raise if requested.any? { |_,n,_| n=="_extract_redirect_to_status" }
puts "helper not requested"
other=RedirectProbe.new
other.set_request! ActionDispatch::TestRequest.create
other.set_response! ActionDispatch::Response.new
p [:redirect_back_or_to,other.redirect_back_or_to("/fallback")]
