require_relative "inquiry_flow"
require "active_support/all"

def closed?(other)
  tree = Prism.parse(<<~SRC)
    module Mode
      def mode
        @mode ||= "idle".inquiry
      end
      def switch(value)
        @mode = value.to_s.inquiry
      end
      #{other}
    end
  SRC
  raise unless tree.success?
  counts = Hash.new(0)
  groups = Hash.new { |h,k| h[k] = [] }
  InquiryFlow.collect(tree.value,"test","sample",groups,counts)
  groups[:@mode].size == 2 && counts[:@mode] == 2
end
raise unless closed?("")
raise if closed?("def reset; @mode = nil; end") || closed?("def reset; @mode, x = values; end")
raise unless "idle".inquiry.idle? && !"idle".inquiry.busy?
raise unless "empty".inquiry.empty? == false
puts "inquiry writes OK"
