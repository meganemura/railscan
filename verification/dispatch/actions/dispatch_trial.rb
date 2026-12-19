require "action_dispatch/testing/test_request"
require "digest"
require "json"
require "prism"

class DeliveryBaseController < ActionController::Base
  before_action :check_access
  def stamp(value)
    @stamp = value
  end
  def alternate(value)
    @alternate = value
  end
  private
  def check_access
    head :forbidden if params[:blocked]
  end
end

class DeliveryProbeController < DeliveryBaseController
  attr_reader :answer
  def show
    key = params[:other] ? :alternate : :stamp
    @answer = public_send(key,"ok")
    head :ok
  end
end

module StampWrapper
  def stamp(value)
    super
  end
end
module ChangedStamp
  def stamp(value)
    super
    42
  end
end

# Narrow template: both keys literal, no mutation between choice and call.
def predict(klass,keys)
  return if keys.empty?
  ledger = keys.map do |name|
    m = klass.public_instance_method(name)
    chain = []
    loop do
      file,line = m.source_location
      return unless file == __FILE__
      node = Prism.parse_file(file).value.breadth_first_search do |n|
        Prism::DefNode === n && n.name == name && n.location.start_line == line
      end
      return unless node && node.parameters&.requireds&.one?
      chain << [m.owner.name,name,line,Digest::SHA256.file(file).hexdigest]
      stmt = node.body.body
      if stmt.one? && Prism::ForwardingSuperNode === stmt.first
        m = m.super_method
        return unless m
      elsif stmt.one? && Prism::InstanceVariableWriteNode === stmt.first &&
          Prism::LocalVariableReadNode === stmt.first.value &&
          stmt.first.value.name == node.parameters.requireds.first.name
        break
      else
        return
      end
    end
    chain
  end
  {type:"::String",ledger:}
rescue NameError
  nil
end

klass = DeliveryProbeController
source = Prism.parse_file(__FILE__).value
call = source.breadth_first_search { Prism::DefNode === _1 && _1.name == :show }
choice = call.body.body.first.value
keys = [choice.statements,choice.subsequent.statements].map do |arm|
  raise unless arm.body.one? && Prism::SymbolNode === arm.body.first
  arm.body.first.unescaped.to_sym
end
runs = [nil,StampWrapper,ChangedStamp].map do |layer|
  klass.prepend(layer) if layer
  filters = klass._process_action_callbacks.select { _1.kind == :before }.map(&:filter)
  raise unless filters.include?(:check_access)
  proof = predict(klass,keys)
  raise unless !!proof == (layer != ChangedStamp)
  raise if predict(klass,[]) || predict(klass,keys+[:unknown])
  observations = ["","other=1","blocked=1","blocked=1&other=1"].map do |query|
    c = klass.new
    req = ActionDispatch::TestRequest.create("QUERY_STRING"=>query)
    res = ActionDispatch::Response.new
    c.dispatch(:show,req,res)
    if query.include?("blocked")
      raise unless res.status == 403 && !c.instance_variable_defined?(:@answer)
    else
      want = layer == ChangedStamp && query.empty? ? 42 : "ok"
      raise unless res.status == 200 && c.answer == want
    end
    [query,res.status,c.answer]
  end
  {layer:layer&.name,filters:,proof:,observations:}
end
puts JSON.generate(runs)
