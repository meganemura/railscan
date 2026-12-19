# frozen_string_literal: true

require "test_helper"
require "sigfactory/mattr_writers"

# The writers a class-attribute macro defines, and the calls that leave
# them out. Names are invented.
class MattrWritersTest < Minitest::Test
  def test_a_literal_macro_lists_the_class_and_instance_writers
    found = decide(<<~RUBY)
      class Box
        mattr_accessor :label
      end
    RUBY
    assert_equal [["::Box", "label=", false], ["::Box", "label=", true]], found
  end

  def test_a_block_default_still_lists_the_writer
    found = decide(<<~RUBY)
      class Box
        cattr_accessor :label do
          "west"
        end
      end
    RUBY
    assert_includes found, ["::Box", "label=", true]
  end

  def test_instance_writer_false_lists_only_the_class_writer
    found = decide(<<~RUBY)
      class Box
        mattr_writer :label, instance_writer: false
      end
    RUBY
    assert_equal [["::Box", "label=", true]], found
  end

  def test_a_computed_name_lists_no_writer
    found = decide(<<~RUBY)
      class Box
        mattr_accessor name
      end
    RUBY
    assert_empty found
  end

  def test_a_def_of_the_writer_lists_no_writer
    found = decide(<<~RUBY)
      class Box
        mattr_accessor :label

        def label=(value)
          value
        end
      end
    RUBY
    assert_empty found
  end

  def test_a_thread_macro_lists_no_writer
    found = decide(<<~RUBY)
      class Box
        thread_mattr_accessor :label
      end
    RUBY
    assert_empty found
  end

  def test_a_send_on_another_object_still_lists_the_writer
    found = decide(<<~RUBY)
      class Box
        mattr_accessor :label
      end

      class Other
        def call(name)
          parcel.send(name)
        end
      end
    RUBY
    assert_includes found, ["::Box", "label=", true]
  end

  def decide(text)
    Sigfactory::MattrWriters.decide("box.rb" => text).to_a.sort_by { |owner, name, singleton| [owner, name, singleton ? 1 : 0] }
  end
end
