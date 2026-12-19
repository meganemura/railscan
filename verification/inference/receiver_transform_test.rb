# frozen_string_literal: true
require_relative "receiver_transform"

require_relative "normal_fixture"
api = standard_api
src = <<~CODE
  class Transforms
    def convert(x)
      if x.encoding == Encoding::UTF_8 && x.valid_encoding?
        return x
      end
      x.b.encode(Encoding::UTF_8, invalid: :replace)
    end
    def wrap(x) = x.gsub(/foo/, "").strip
  end
CODE
def definition(src,name)
  tree = Prism.parse(src)
  raise unless tree.success?
  tree.value.breadth_first_search { |n| Prism::DefNode === n && n.name == name }
end
types = %w[::String nil bool]
[[src,:convert,:wrap], *ARGV.map { |path| [File.read(path),:forcibly_convert_to_utf8,:tidy] }].each do |text,left,right|
  convert = definition(text,left)
  wrap = definition(text,right)
  result = ReceiverTransform.specialize(convert,types,api)
  raise unless result.fetch("::String")[:outputs] == ["::String"]
  raise unless result.fetch("nil")[:raises_only] && result.fetch("bool")[:raises_only]
  clean = ReceiverTransform.specialize(wrap,["::String"],api)
  raise unless clean.fetch("::String")[:outputs] == ["::String"]
  api.each_key do |key|
    fn,inputs = [:gsub,:strip].include?(key[1]) ? [wrap,["::String"]] : [convert,types]
    raise unless ReceiverTransform.specialize(fn,inputs,api.except(key)).empty?
  end
  p [left,right,result.transform_values { _1[:outputs] },clean.fetch("::String")[:outputs]]
end
["return 1","return x if rand","return x.to_s"].each do |stmt|
  raise if ReceiverTransform.describe(definition(src.sub("return x",stmt),:convert))
end
