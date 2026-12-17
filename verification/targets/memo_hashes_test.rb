# frozen_string_literal: true

# A marker cannot prove a hash. Exercise the literal, the effective
# reader and the resolved merge separately before accepting a result.
require "minitest/autorun"
require "hegel"
require_relative "own_results"
require_relative "memo_hashes"

class MemoHashesTest < Minitest::Test
  include Hegel::Syntax::Methods
  Memo = OwnResults::MemoHashes
  PATH = "app/cart.rb"
  def test_another_file_can_change_a_cached_value_without_naming_the_class
    pair = find
    Dir.mktmpdir do |dir|
      file = { "path" => "helper.rb", "status" => "typed" }
      doc = { "files" => [file] }
      check = lambda do |text|
        File.write("#{dir}/helper.rb", text)
        Memo.outside_write?(dir, doc, pair)
      end
      assert check.call("item.instance_variable_set(:@details, :gift)")
      assert check.call("item.send(:instance_variable_set, :@details, :gift)")
      assert check.call("item.send(method_name)")
      refute check.call("item.send(:price)")
      file["unchecked"] = ["missing"]
      assert check.call("item.price")
    end
  end

  SHOP = <<~CODE
    class Cart
      private
      def details
        @details ||= { price: token }
      end
      def options
        details.merge(color: input)
      end
    end
  CODE

  def facts
    methods = %w[details options].map do |name|
      { "name" => name, "singleton" => false, "visibility" => "private", "parameters" => [] }
    end
    [{ "name" => "Cart", "kind" => "class", "superclass" => nil, "includes" => [], "prepends" => [],
       "generated_methods" => [], "gem_methods" => [], "defined_methods" => methods }]
  end

  def find(text = SHOP, spaces = facts)
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/app")
      File.write("#{dir}/#{PATH}", text)
      Memo.pair(dir, PATH, "Cart", "details", OwnResults::Source.new(dir), spaces)
    end
  end

  def test_only_a_single_literal_write_in_a_plain_class
    assert_equal "@details", find.variable
    assert_nil find(SHOP.sub("{ price: token }", "input"))
    assert_nil find(SHOP.sub("details.merge", "other.merge"))
    assert_nil find(SHOP.sub("details.merge", "return nil if input; details.merge"))
    assert_nil find(SHOP, facts + [{ "superclass" => "Cart" }])
    assert_nil find(SHOP, [facts.first.merge("prepends" => ["Extra"])])
    Hegel.test(seed: 15, test_cases: 25) do |tc|
      change = tc.draw(sampled_from(["@details = input", "instance_variable_set(:@details, input)",
                                     "copy = @details", "send(:replace)", "alias_method(:copy, :details)"]))
      assert_nil find(SHOP.sub("  private", "  def change(input); #{change}; end\n  private"))
    end
  end

  def test_a_different_declaration_or_ambiguous_site_cannot_confirm_the_merge
    pair = find
    loc = pair.merge
    reader = { "method_name" => "details", "method_decls" => ["::Cart#details"], "kind" => "typed", "return_type" => Memo::HASH }
    call = { "method_name" => "merge", "method_decls" => ["::Hash#merge"], "kind" => "typed",
             "receiver_type" => Memo::HASH, "return_type" => Memo::HASH,
             "start" => { "line" => loc.start_line, "column" => loc.start_character_column },
             "end" => { "line" => loc.end_line, "column" => loc.end_character_column } }
    check = lambda do |*calls|
      file = { "path" => PATH, "status" => "typed", "calls" => calls }
      Memo.confirmed?({ "files" => [file] }, pair)
    end
    assert check.call(reader, call)
    refute check.call(reader, call, call)
    refute check.call(reader, call.merge("method_decls" => ["::Cart#merge"]))
    refute check.call(reader.merge("method_decls" => ["::Extra#details"]), call)
    refute check.call(reader, call.merge("return_type" => "untyped"))
  end
end
