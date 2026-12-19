# frozen_string_literal: true
module ArithmeticCase
  SOURCE = <<~APP
  class Window
    attr_reader :page
    def initialize(value)
      @page = value.to_i
      @page = 1 if @page == 0
    end
    def size = 20
    def start
      consume((page - 1) * size)
    end
    def consume(value)
      @offset = value
    end
    private :consume
    attr_reader :offset
  end
APP
end
