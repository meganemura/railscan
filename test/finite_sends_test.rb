# frozen_string_literal: true

require "test_helper"
require "sigfactory/finite_sends"
require "sigfactory/parameters"
require "hegel"

# FiniteSends closes a send only where the texts settle every name it may
# call. Parameters then types the reached method from that send. The
# switch is off unless a test turns it on; these cases call the modules
# directly.
class FiniteSendsTest < Minitest::Test
  include Hegel::Syntax::Methods
  F = Sigfactory::FiniteSends
  P = Sigfactory::Parameters
  PATH = "app/models/crate.rb"

  def parameter(kind, name) = Sigfactory::Facts::Parameter.new(kind: kind, name: name)

  def method(name = "pack", parameters = [parameter("req", "item")])
    P::Method.new(owner: "::Crate", name: name, parameters: parameters, callers: ["::Crate"], open: nil)
  end

  def call(name = "pack", arguments = [["int", "::Integer"]], line: 3, kind: "typed", reached: ["::Crate##{name}"], receiver: nil,
           receiver_type: nil, keywords: {}, spread: nil)
    P::Call.new(path: PATH, line: line, name: name, kind: kind, receiver: receiver, receiver_type: receiver_type, reached: reached,
                arguments: arguments, keywords: keywords, spread: spread)
  end

  def seen(name, line, kind: "typed", receiver: nil)
    F::Seen.new(path: PATH, line: line, name: name, kind: kind, receiver: receiver)
  end

  def decide(method, calls, names, texts)
    finite = F.sites(texts)
    closed = F.closed(texts)
    if names == :from_text
      names = texts.flat_map { |path, text| P.names_in(path, text, closed: closed) }
      names = P.hush_finite(names, F.hushed(texts))
    end
    P.decide([method], calls, names, finite: finite).to_h { [_1.parameter, _1.type || _1.reason] }
  end

  def test_a_literal_array_closes_the_send
    texts = { PATH => <<~RUBY }
      class Crate
        def go
          %i[pack wrap].each { |name| send(name, 1) }
        end
        def pack(item) = item
        def wrap(item) = item
      end
    RUBY
    assert_equal [["pack", "wrap"]], F.sites(texts).map(&:names)
  end

  def test_a_frozen_constant_closes_the_send
    texts = { PATH => <<~RUBY }
      class Crate
        NAMES = %i[pack wrap].freeze
        def go
          NAMES.each { |name| send(name, 1) }
        end
      end
    RUBY
    assert_equal [["pack", "wrap"]], F.sites(texts).map(&:names)
  end

  def test_interpolation_over_a_closed_set
    texts = { PATH => <<~RUBY }
      class Crate
        def go
          %w[open shut].each { |state| send("\#{state}?") }
        end
      end
    RUBY
    assert_equal [["open?", "shut?"]], F.sites(texts).map(&:names)
  end

  def test_a_parameter_whose_every_call_passes_a_literal_closes_the_send
    texts = { PATH => <<~RUBY }
      class Crate
        def relay(name)
          send(name, 1)
        end
        def pack(item) = item
        def go = relay(:pack)
        private :pack, :relay
      end
    RUBY
    assert_equal [["pack"]], F.sites(texts).map(&:names)
  end

  def test_a_send_inside_define_method_stays_open_when_the_name_is_the_enclosing_parameter
    texts = { PATH => <<~RUBY }
      class Crate
        def self.build(name)
          define_method(:go) { send(name) }
        end
        def self.boot = build(:pack)
        def pack = 1
      end
    RUBY
    assert_empty F.sites(texts, seen: [seen("build", 5)])
    assert_equal "define_method around the send", F.opened(texts, seen: [seen("build", 5)]).fetch([PATH, 3])
  end

  def test_a_send_of_define_method_leaves_the_inner_send_open
    seen_build = [seen("build", 5)]
    {
      "send" => "send(:define_method, :go) { send(name) }",
      "public_send" => "public_send(:define_method, :go) { send(name) }",
      "__send__" => "__send__(:define_method, :go) { send(name) }",
      "define_singleton_method" => "send(:define_singleton_method, :go) { send(name) }"
    }.each do |_how, body|
      texts = { PATH => <<~RUBY }
        class Crate
          def self.build(name)
            #{body}
          end
          def self.boot = build(:pack)
          def pack = 1
        end
      RUBY
      assert_empty F.sites(texts, seen: seen_build)
      assert_equal "define_method around the send", F.opened(texts, seen: seen_build).fetch([PATH, 3])
    end
  end

  def test_a_private_enclosing_method_still_leaves_the_define_method_send_open
    texts = { PATH => <<~RUBY }
      class Crate
        class << self
          def build(name)
            define_method(:go) { send(name) }
          end
          def boot = build(:pack)
          private :build
        end
        def pack = 1
      end
    RUBY
    assert_empty F.sites(texts)
    assert_equal "define_method around the send", F.opened(texts).fetch([PATH, 4])
  end

  def test_a_public_parameter_closes_when_each_call_is_on_self_and_the_checker_reached_it
    texts = { PATH => <<~RUBY }
      class Crate
        def relay(name)
          send(name, 1)
        end
        def go = relay(:pack)
      end
    RUBY
    assert_equal [["pack"]], F.sites(texts, seen: [seen("relay", 5)]).map(&:names)
  end

  def test_a_public_parameter_stays_open_when_a_call_is_not_on_self
    texts = { PATH => <<~RUBY }
      class Crate
        def relay(name)
          send(name, 1)
        end
        def go = Crate.new.relay(:pack)
      end
    RUBY
    assert_empty F.sites(texts, seen: [seen("relay", 5, receiver: "call")])
  end

  def test_a_public_parameter_stays_open_when_the_checker_did_not_reach_the_call
    texts = { PATH => <<~RUBY }
      class Crate
        def relay(name)
          send(name, 1)
        end
        def go = relay(:pack)
      end
    RUBY
    assert_empty F.sites(texts)
    assert_empty F.sites(texts, seen: [seen("relay", 5, kind: "untyped")])
  end

  def test_a_symbol_of_the_defining_method_keeps_the_parameter_open
    texts = { PATH => <<~RUBY }
      class Crate
        def relay(name)
          send(name, 1)
        end
        def go = relay(:pack)
        def named = :relay
        private :relay
      end
    RUBY
    assert_empty F.sites(texts)
  end

  def test_method_of_the_defining_method_keeps_the_parameter_open
    texts = { PATH => <<~RUBY }
      class Crate
        def relay(name)
          send(name, 1)
        end
        def go = relay(:pack)
        def taken = method(:relay)
        private :relay
      end
    RUBY
    assert_empty F.sites(texts)
  end

  def test_a_keyword_parameter_whose_every_call_passes_a_symbol_closes_the_send
    texts = { PATH => <<~RUBY }
      class Crate
        def relay(item:)
          send(item, 1)
        end
        def pack(item) = item
        def go = relay(item: :pack)
        private :pack, :relay
      end
    RUBY
    assert_equal [["pack"]], F.sites(texts).map(&:names)
  end

  def test_a_keyword_passed_as_a_string_stays_open
    texts = { PATH => <<~RUBY }
      class Crate
        def relay(item:)
          send(item, 1)
        end
        def go = relay(item: "pack")
        private :relay
      end
    RUBY
    assert_empty F.sites(texts)
  end

  def test_a_missing_keyword_closes_when_the_default_is_a_symbol
    texts = { PATH => <<~RUBY }
      class Crate
        def relay(item: :pack)
          send(item, 1)
        end
        def go = relay
        private :relay
      end
    RUBY
    assert_equal [["pack"]], F.sites(texts).map(&:names)
  end

  def test_a_missing_keyword_stays_open_when_the_default_is_not_a_symbol
    texts = { PATH => <<~RUBY }
      class Crate
        def relay(item: default_item)
          send(item, 1)
        end
        def default_item = :pack
        def go = relay
        private :relay
      end
    RUBY
    assert_empty F.sites(texts)
  end

  def test_a_keyword_parameter_written_in_the_def_stays_open
    texts = { PATH => <<~RUBY }
      class Crate
        def relay(item:)
          item = :pack
          send(item, 1)
        end
        def go = relay(item: :wrap)
        private :relay
      end
    RUBY
    assert_empty F.sites(texts)
  end

  def test_binding_in_the_def_keeps_the_keyword_open
    texts = { PATH => <<~RUBY }
      class Crate
        def relay(item:)
          send(item, 1)
          binding
        end
        def go = relay(item: :pack)
        private :relay
      end
    RUBY
    assert_empty F.sites(texts)
  end

  def test_eval_in_the_def_keeps_the_keyword_open
    texts = { PATH => <<~RUBY }
      class Crate
        def relay(item:)
          send(item, 1)
          eval("item = :wrap")
        end
        def go = relay(item: :pack)
        private :relay
      end
    RUBY
    assert_empty F.sites(texts)
  end

  def test_a_block_that_writes_the_keyword_keeps_it_open
    texts = { PATH => <<~RUBY }
      class Crate
        def relay(item:)
          send(item, 1)
          tap { item = :wrap }
        end
        def go = relay(item: :pack)
        private :relay
      end
    RUBY
    assert_empty F.sites(texts)
  end

  def test_a_call_before_the_keyword_read_keeps_it_open
    texts = { PATH => <<~RUBY }
      class Crate
        def relay(item:)
          prepare("x")
          send(item, 1)
        end
        def prepare(text) = text
        def go = relay(item: :pack)
        private :relay
      end
    RUBY
    assert_empty F.sites(texts)
  end

  def test_keyword_forwarding_keeps_the_send_open
    splat = { PATH => <<~RUBY }
      class Crate
        def relay(item:)
          send(item, 1)
        end
        def go(opts) = relay(**opts)
        private :relay
      end
    RUBY
    assert_empty F.sites(splat)
    forwarded = { PATH => <<~RUBY }
      class Crate
        def relay(item:)
          send(item, 1)
        end
        def go(...) = relay(...)
        private :relay
      end
    RUBY
    assert_empty F.sites(forwarded)
  end

  def test_a_keyword_parameter_and_a_receiver_send_close_together
    texts = {
      PATH => <<~RUBY,
        class Crate
          def place(association:, filter:)
            send(association).send(filter)
          end
          def go = place(association: :items, filter: :live)
          private :place
        end
      RUBY
    }
    found = F.sites(texts).map { [_1.line, _1.names] }.sort
    # The inner send runs before the outer name is read, so Redefined's
    # rule leaves the outer send open. The inner name still closes.
    assert_equal [[3, ["items"]]], found
  end

  def test_the_outer_send_stays_open_when_only_the_inner_name_closes
    texts = {
      PATH => <<~RUBY,
        class Crate
          def place(association:, filter:)
            send(association).send(filter)
          end
          def go = place(association: :items, filter: :live)
          private :place
        end
      RUBY
    }
    opened = F.opened(texts)
    assert_equal ["items"], F.sites(texts).find { _1.names == ["items"] }&.names
    assert_match(/runs before filter is read|receiver send's name/, opened.fetch([PATH, 3]))
  end

  def test_an_open_send_stays_open
    input = { PATH => "class Crate\n  def go(name) = send(name)\nend\n" }
    assert_empty F.sites(input)
    mutable = { PATH => "class Crate\n  NAMES = [:pack]\n  def go = NAMES.each { |name| send(name) }\nend\n" }
    assert_empty F.sites(mutable)
    params = { PATH => "class Crate\n  def go = send(params[:name])\nend\n" }
    assert_empty F.sites(params)
    block = { PATH => "class Crate\n  define_method(:go) { |name| send(name) }\nend\n" }
    assert_empty F.sites(block)
    other = { PATH => "class Crate\n  def relay(name) = send(name, 1)\n  def go = relay(params[:name])\n  private :relay\nend\n" }
    assert_empty F.sites(other)
  end

  def test_a_closed_finite_send_types_the_reached_methods_parameters
    texts = { PATH => <<~RUBY }
      class Crate
        def relay(name)
          send(name, 1)
        end
        def pack(item) = item
        def go = relay(:pack)
        private :pack, :relay
      end
    RUBY
    sent = call("send", [["lvar", "::Symbol"], ["int", "::Integer"]], line: 3, reached: ["::BasicObject#__send__"], receiver: nil)
    packed = decide(method, [sent], :from_text, texts)
    assert_equal({ "item" => "::Integer" }, packed)
  end

  def test_an_open_send_leaves_the_parameters_untyped
    texts = { PATH => "class Crate\n  def go(name) = send(name, 1)\n  def pack(item) = item\n  private :pack\nend\n" }
    sent = call("send", [["lvar", "::Symbol"], ["int", "::Integer"]], line: 2, reached: ["::BasicObject#__send__"])
    names = P.names_in(PATH, texts.fetch(PATH))
    reason = decide(method, [call, sent], names, texts).fetch("item")
    assert_match(/names the method it calls at run time|names its method at run time/, reason)
  end

  def test_the_switch_off_keeps_todays_untyped_result
    texts = { PATH => <<~RUBY }
      class Crate
        def relay(name)
          send(name, 1)
        end
        def pack(item) = item
        def go = relay(:pack)
        private :pack, :relay
      end
    RUBY
    sent = call("send", [["lvar", "::Symbol"], ["int", "::Integer"]], line: 3, reached: ["::BasicObject#__send__"])
    names = P.names_in(PATH, texts.fetch(PATH))
    off = P.decide([method], [call, sent], names).to_h { [_1.parameter, _1.type || _1.reason] }
    assert_nil off.fetch("item")[/\A::/]
    assert_match(/:pack at app\/models\/crate.rb:6 names it|names the method it calls at run time/, off.fetch("item"))
  end

  def test_a_closed_set_never_holds_a_name_the_texts_do_not_write
    Hegel.test(test_cases: 20, seed: 7) do |tc|
      name = "m#{tc.draw(integers(min_value: 0, max_value: 20))}"
      texts = { PATH => "class Crate\n  def relay(n) = send(n, 1)\n  def go = relay(:#{name})\n  private :relay\nend\n" }
      F.sites(texts).each do |site|
        site.names.each { |found| assert_includes texts.fetch(PATH), found }
      end
    end
  end
end
