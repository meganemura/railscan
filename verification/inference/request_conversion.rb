# frozen_string_literal: true
require "prism"
require "digest"

module RequestConversion
  module_function

  def call?(node,name)
    Prism::CallNode === node && node.name == name && !node.block && !node.safe_navigation?
  end

  # Supply a request-domain premise independently of the observed samples.
  # Never transfer the String result of conversion back to the raw value.
  def derive(controller,fn,domain)
    return if fn.receiver || fn.parameters || !(Prism::StatementsNode === fn.body && fn.body.body.one?)
    expr = fn.body.body.first
    expr = expr.arguments.arguments.first if Prism::CallNode === expr && expr.attribute_write? &&
      Prism::SelfNode === expr.receiver && !expr.safe_navigation? && expr.arguments&.arguments&.one?
    conversion(controller,fn,expr,domain)
  end

  def conversion(controller,fn,expr,domain)
    conversions = []
    while Prism::CallNode === expr && !expr.arguments && !expr.block &&
        [:to_s,:strip,:rstrip,:downcase,:upcase].include?(expr.name)
      conversions.unshift([expr.name,expr.location.end_offset,expr.safe_navigation?])
      expr = expr.receiver
    end
    return unless conversions.first&.first == :to_s
    return unless call?(expr,:[]) && expr.arguments&.arguments&.one?
    key = expr.arguments.arguments.first
    return unless Prism::SymbolNode === key || Prism::StringNode === key
    return unless call?(expr.receiver,:params) && !expr.receiver.receiver && !expr.receiver.arguments
    return unless controller.instance_method(:params).owner.equal?(ActionController::StrongParameters)
    return unless ActionController::Parameters.instance_method(:[]).owner.equal?(ActionController::Parameters)
    return unless domain && domain.include?(NilClass)
    witnesses = domain.map do |klass|
      expected = case klass.name
      when "ActionDispatch::Http::UploadedFile" then Kernel
      when "NilClass","String","Integer","Float","TrueClass","FalseClass","Array","ActionController::Parameters" then klass
      else return
      end
      meth = klass.instance_method(:to_s)
      return unless meth.owner.equal?(expected)
      [klass.name,meth.owner.name,meth.source_location]
    end
    return unless conversions.drop(1).all? { |name,_| String.instance_method(name).owner.equal?(String) }
    nullable = conversions.first.last
    conversions.drop(1).each do |name,_,safe|
      next unless nullable && !safe
      return unless name == :to_s
      nullable = false
    end
    {type:(nullable ? "::String?" : "::String"),raw_type:nil,key:key.unescaped,conversions:,witnesses:,source:Digest::SHA256.hexdigest(fn.slice),
      requires:"exact request domain including missing keys, standard parser and conversions, normal completion, no receiver overrides",
      verified:false}
  end
end
