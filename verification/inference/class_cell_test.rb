# frozen_string_literal: true
require_relative "class_cell"
require "minitest/autorun"

class ClassCellTest < Minitest::Test
  def scan(s)
    ClassCell.writes({"a.rb"=>s},"A","engine=")
  end

  def test_writes
    source = <<~SRC
      module Example
        class Local; end
        setup do
          @local = Local.new
          A.engine = @local
        end
        teardown do
          A.engine = Native::Backend
        end
      end
    SRC
    assert_equal ["::Example::Local","singleton(::Native::Backend)"],scan(source).map(&:last)
    assert_nil scan(source.sub("@local = Local.new","@local = user_input"))
    assert_nil scan(source.sub("A.engine = @local","A.engine = params[:value]"))
    assert_nil scan(source.sub("A.engine = @local","obj.engine = @local"))
    assert_nil scan(source+"@@engine = false")
  end
end
