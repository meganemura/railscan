require_relative "tagged_memo"
src = <<~'SRC'
  module Cached
    def item
      unless defined?(@item)
        @item = lookup
      end
      @item
    end
    def set_source(x)
      @source = x.to_s.inquiry
    end
    def source
      @source ||= "".inquiry
    end
    def select_item
      if x = item
        set_source(:chosen)
      end
    end
    def active?
      source.chosen? && item.active?
    end
  end
SRC
def check(src,extra="")
  TaggedMemo.extract({"host"=>src,"other"=>extra},"host","item","@item","source","chosen")
end
raise unless check(src)
raise if check(src,"@item = nil")
raise if check(src,"remove_instance_variable(:@item)")
raise if check(src,"set_source(:chosen)")
raise if check(src.sub("if x = item","if x = other"))
raise if check(src.sub("&&","||"))
raise if check(src.sub("defined?(@item)","@item"))
