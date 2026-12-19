# frozen_string_literal: true
require "fileutils"
require "rbs"
src,out = ARGV
raise if File.exist?(out)
FileUtils.cp_r(src,out)
# Body-only ancestor view, conditional on the next method in the prepend chain.
file = "#{out}/distinct_messages.rbs"
text = File.read(file)
raise unless text.sub!("module ::DistinctMessages\n",<<~RBS)
  module ::ErrorsBeforePrepend
    def full_messages: () -> ::Array[::String]
  end
  module ::DistinctMessages
    include ::ErrorsBeforePrepend
RBS
RBS::Parser.parse_signature(text)
File.write(file,text)
# Separate checker lens for the known String? input profile only.
# Never substitute this restricted API for the open library surface.
local = ARGV.fetch(2)
raise if File.exist?(local)
FileUtils.cp_r(out,local)
[[out,"\n          | ..."],[local,""]].each do |dir,tail|
  block = dir == local ? " ?{ (?) -> untyped }" : ""
  text = "class ::ActiveModel::Type::String\n  def cast: (::String?)#{block} -> ::String?#{tail}\nend\n"
  RBS::Parser.parse_signature(text)
  File.open("#{dir}/cast_body.rbs","wx") { _1.write(text) }
end
