# frozen_string_literal: true
require_relative "keyword_default"
check = ->(src) { KeywordDefault.gather({"c.rb"=>"obj.write(attrs: attrs)","t.rb"=>src},"c.rb","write","attrs") }
raise unless check.call('x.write(other: 1); x.write(attrs: {}); x.write(attrs: {a: "b"}); write').map { _1[:kind] } == ["producer","omitted","empty","literal","possible omitted"]
["x.write(**options)","x.write(attrs: nil)","x.write(attrs: {a: foo})","x.write(attrs: attrs)","x.write(*args)"].each do |src|
  raise src if check.call(src)
end
