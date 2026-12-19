# frozen_string_literal: true
require_relative "call_shape"
require "digest"

module OmittedArray
  module_function

  def derive(call,fn,boot,edge)
    return unless boot && edge[:boot] == boot && edge[:hold] == [] &&
      edge[:target] == [fn.name,Digest::SHA256.hexdigest(fn.slice)] &&
      edge[:range] == [call.location.start_offset,call.location.end_offset] &&
      edge[:source] == Digest::SHA256.hexdigest(call.location.source_lines.join)
    return unless Prism::CallNode === call && call.name == fn.name && !call.safe_navigation? && !fn.receiver
    p = fn.parameters
    return unless p && !p.rest && !p.keyword_rest && !p.block && p.posts.empty? && p.optionals.empty? &&
      p.requireds.all? { Prism::RequiredParameterNode === _1 } && p.keywords.one?
    kw = p.keywords.first
    return unless Prism::OptionalKeywordParameterNode === kw && Prism::ArrayNode === kw.value && kw.value.elements.empty?
    return unless CallShape.accepts?([p.requireds.size,0,[],[]],call)
    {boot:,edge:,name:kw.name,default:kw.value.location.start_offset,length:0,container:"::Array",
      verified:false,requires:"same dispatch at call, entry only; no global element claim"}
  end
end
