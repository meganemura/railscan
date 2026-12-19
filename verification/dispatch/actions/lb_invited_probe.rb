require "prism"
require "digest"
src=File.read(ARGV.fetch(0))
raise unless Digest::SHA256.hexdigest(src)=="7b4c30288c8c67f2ac9d7b128e8f6b62a623fa37e6ab99d1bc0448bad4ce9fb1"
body=Prism.parse(src).value.breadth_first_search{|m|Prism::DefNode===m && m.name==:invited}
class SignupProbe
  class Rails
    class << self
      attr_accessor :flags
      def application = self
      def open_signups? = flags.shift
    end
  end
  class Invitation
    class << self
      attr_accessor :result
      def unused = self
      def where(**) = self
      def first = result
    end
  end
  class User
    def email=(address)
      :setter_return
    end
  end
  class ModNote
    def self.tattle_on_invited(*) = nil
  end
  def redirect_to(_) = 302
  def params = {}
  def flash = {}
  def initialize(user,flags,result)
    @user=user
    Rails.flags=flags.dup
    Invitation.result=result
  end
end
SignupProbe.class_eval(body.slice)
reader=Struct.new(:email)
results=Hash.new(0)
[false,true].repeated_permutation(3) do |user,a,b|
  [nil,reader.new(nil),reader.new("example")].each do |i|
    expected=if user || (!a && !i)
      302
    elsif !b
      a ? :missing : i.email
    end
    begin
      got=SignupProbe.new(user,[a,b],i).invited
    rescue NoMethodError=>e
      raise unless e.receiver.nil? && e.name==:email
      got=:missing
    end
    raise unless expected==got
    results[got]+=1
  end
end
raise unless SignupProbe.new(false,[false,false],reader.new(:bad)).invited==:bad
p results
