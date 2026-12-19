# frozen_string_literal: true
require_relative "normal_inputs"

def fixture(src, name)
  parse = Prism.parse(src)
  raise unless parse.success?
  fn = parse.value.breadth_first_search { |n| Prism::DefNode === n && n.name == name }
  sites = {}
  fn.body.breadth_first_search do |n|
    if Prism::CallNode === n && [:to_s,:bounced!].include?(n.name)
      types, deps = if n.name == :to_s
        [["::String"],["normal string conversion"]]
      else
        [["bool","nil"],["standard mailbox delegate","enum bang","transactional update!"]]
      end
      sites[[n.location.start_offset,n.location.end_offset,n.name]] = {complete:true,types:,dependencies:deps}
    end
    false
  end
  [fn,sites]
end

def standard_api
  api = {}
  {["::String",:encoding,0]=>"::Encoding",["::Encoding",:==,1]=>"bool",
   ["::String",:valid_encoding?,0]=>"bool",["::String",:b,0]=>"::String",
   ["::String",:encode,2]=>"::String",["::String",:gsub,2]=>"::String",
   ["::String",:strip,0]=>"::String"}.each do |key,t|
    api[key] = {output:t,dependency:"standard #{key.inspect} normal result"}
  end
  %w[nil bool].each do |type|
    api[[type,:encoding,0]] = {raises_only:true,dependency:"no encoding or method_missing override"}
  end
  api
end
