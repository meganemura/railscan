# frozen_string_literal: true
require_relative "paired_consumer"
src = <<~CODE
  module M
    def clean(x)
      if x.html_safe?
        x
      else
        Rails::Html::FullSanitizer.new.sanitize(x)
      end
    end
    def use
      clean(read)
    end
  end
CODE
pairs = ["clean(read)","read"].map do |s|
  name = s.split("(").first
  i = src.index(s)
  row = {"kind"=>"typed","method_decls"=>["::M#"+name],"return_type"=>name=="read" ? "(::String | nil)" : "untyped"}
  [[i,i+s.size,name],row,row.dup]
end
check = ->(s,p) { PairedConsumer.derive(s,"clean",p) }
raise unless check.call(src,pairs).last.first[:type] == "(::String | nil)"
raise if check.call(src,pairs+pairs)
raise if check.call(src+"clean(external)",pairs)
raise if check.call(src+"send(:clean, nil)",pairs)
raise if check.call(src.sub("sanitize(x)","sanitize(y)"),pairs)
pairs.last.last["return_type"] = "::String"
raise if check.call(src,pairs)
pairs.last[1]["return_type"] = pairs.last[2]["return_type"] = "untyped"
raise if check.call(src,pairs)
