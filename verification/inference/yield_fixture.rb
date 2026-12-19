# frozen_string_literal: true
module YieldFixture
  def self.program
    program = +<<~APP
      class SessionProbe
        def visit
          yield self
        end
        def name
          "example"
        end
        def title
          visit { |s| s.name }
        end
        def count
          visit { 1 }
        end
        def other
          visit { break false }
        end
        def empty
          visit
        end
        def forward
          title
        end
        def remember
          @saved = title
        end
        def saved
          @saved
        end
      end
    APP
    if ENV["PREFIX_CASES"]
      program = program.delete_suffix("end\n") + <<~APP
        def with_key(key)
          raise ArgumentError unless key
          @key = key
          yield self
        end
        def keyed
          with_key("key") { |session| session.name }
        end
        def keyed_count
          with_key("key") { 42 }
        end
        def fallthrough(key)
          return nil unless key
          @key = key
          yield self
        end
        def held
          fallthrough("key") { |session| session.name }
        end
        def key
          @key
        end
        end
      APP
    end
    if ENV["PRIVATE_CASES"]
      helpers = %w[with_key fallthrough].map { |method| program.slice!(/^def #{method}\(key\).*?^end\n/m) or raise method }
      program.insert(program.rindex("end\n"), "private\n" + helpers.join)
      program.sub!('with_key("key") { 42 }', 'with_key(ENV["KEY"]) { 42 }') if ENV["OPEN_CASE"]
    end
    program.sub!('fallthrough("key")', 'fallthrough(ENV["KEY"])') if ENV["GUARD_ENV"]
    case ENV["CHANGED"]
    when "receiver"
      program << "class ChildProbe < SessionProbe\n  def name; nil; end\nend\n"
    when "exit"
      program.sub!("yield self","return nil if block_given?\n    yield self")
    end
    program
  end
end
