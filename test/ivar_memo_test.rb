# frozen_string_literal: true

# A memo `@x ||= y` is untyped while the checker does not know the old
# value of @x. With SIGFACTORY_IVAR_MEMO=1 the rounds type it as y, and
# only when every write of @x has y's type and no file the app can load,
# a Rake file or a gem among them, can write or read @x by a path the
# checker does not follow.
require "test_helper"
require "tmpdir"
require "hegel"

class IvarMemoTest < Minitest::Test
  include Hegel::Syntax::Methods

  def test_the_switch_types_a_memo_whose_variable_the_rounds_already_typed
    original = ENV["SIGFACTORY_IVAR_MEMO"]
    Dir.mktmpdir do |dir|
      %w[lib sig].each { Dir.mkdir("#{dir}/#{_1}") }
      File.write("#{dir}/Steepfile", "target :app do\n signature 'sig'\n check 'lib'\nend\n")
      File.write("#{dir}/lib/parcel.rb", <<~RUBY)
        class Parcel
          def token
            @token ||= "t"
          end

          def other(value)
            @other ||= value
          end
        end
      RUBY
      File.write("#{dir}/sig/parcel.rbs", <<~RBS)
        class Parcel
          def token: () -> untyped
          def other: (untyped) -> untyped
        end
      RBS
      [nil, "1", nil].each do |flag|
        flag.nil? ? ENV.delete("SIGFACTORY_IVAR_MEMO") : ENV["SIGFACTORY_IVAR_MEMO"] = flag
        project = Sigfactory::Project.open(dir)
        results = project.results(["lib/parcel.rb"]).to_h { [_1.name, _1] }
        assert_equal "untyped", results.fetch("token").body
        methods = [
          Sigfactory::Results::Method.new(owner: "::Parcel", name: "token", singleton: false, overloaded: false, declared: false, family: [], library: nil),
          Sigfactory::Results::Method.new(owner: "::Parcel", name: "other", singleton: false, overloaded: false, declared: false, family: [], library: nil)
        ]
        assignments = project.assignments(["lib/parcel.rb"])
        variables = Sigfactory::Results.variables(assignments)
        decided = Sigfactory::Results.decide(methods, results.values, variables: variables, assignments: assignments, ivar_memo: flag == "1")
        token = decided.find { _1.name == "token" }
        other = decided.find { _1.name == "other" }
        if flag
          assert_equal "::String", token.type
        else
          assert_nil token.type
        end
        assert_nil other.type
      end
    end
  ensure
    original.nil? ? ENV.delete("SIGFACTORY_IVAR_MEMO") : ENV["SIGFACTORY_IVAR_MEMO"] = original
  end

  def test_the_rounds_leave_the_memo_untyped_when_a_loaded_gem_names_the_write
    Shop.require!(self)
    original = ENV["SIGFACTORY_IVAR_MEMO"]
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/models/parcel_memo.rb", <<~RUBY)
        class ParcelMemo
          def token
            @token ||= "t"
          end

          def other(value)
            @other ||= value
          end
        end
      RUBY
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.types_from_bodies = true\n", mode: "a")
      [nil, "1"].each do |flag|
        flag.nil? ? ENV.delete("SIGFACTORY_IVAR_MEMO") : ENV["SIGFACTORY_IVAR_MEMO"] = flag
        status, _, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, status, err
        rbs = File.read(File.join(dir, "sig/sigfactory/parcel_memo.rbs"))
        token = rbs.lines.find { _1.include?("def token:") }.to_s
        other = rbs.lines.find { _1.include?("def other:") }.to_s
        # A gem the shop loads names instance_variable_set, so the scan
        # leaves every memo untyped even when the switch is on.
        assert_match(/-> untyped\z/, token.strip)
        assert_match(/-> untyped\z/, other.strip)
      end
    end
  ensure
    original.nil? ? ENV.delete("SIGFACTORY_IVAR_MEMO") : ENV["SIGFACTORY_IVAR_MEMO"] = original
  end

  def test_the_rounds_keep_the_memo_untyped_when_a_write_or_a_name_breaks_the_premise
    Shop.require!(self)
    original = ENV["SIGFACTORY_IVAR_MEMO"]
    ENV["SIGFACTORY_IVAR_MEMO"] = "1"
    {
      "same class write" => [<<~RUBY, /-> untyped\z/],
        class ParcelMemo
          def token
            @token ||= "t"
          end

          def mark
            @token = 1
          end
        end
      RUBY
      "instance_variable_set" => [<<~RUBY, /-> untyped\z/],
        class ParcelMemo
          def token
            @token ||= "t"
          end

          def mark
            instance_variable_set(:@token, 1)
          end
        end
      RUBY
      "instance_variable_get" => [<<~RUBY, /-> untyped\z/],
        class ParcelMemo
          def token
            @token ||= "t"
          end

          def held
            instance_variable_get(:@token)
          end
        end
      RUBY
      "attr_writer" => [<<~RUBY, /-> untyped\z/],
        class ParcelMemo
          attr_writer :token

          def token
            @token ||= "t"
          end
        end
      RUBY
      "instance_eval" => [<<~RUBY, /-> untyped\z/],
        class ParcelMemo
          def token
            @token ||= "t"
          end

          def mark
            instance_eval("@token = 1")
          end
        end
      RUBY
      "send with three arguments" => [<<~RUBY, /-> untyped\z/],
        class ParcelMemo
          def token
            @token ||= "t"
          end

          def mark(name, first, second)
            send(name, first, second)
          end
        end
      RUBY
      "send with one argument" => [<<~RUBY, /-> untyped\z/],
        class ParcelMemo
          def token
            @token ||= "t"
          end

          def mark(name)
            send(name)
          end
        end
      RUBY
      "memo of false" => [<<~RUBY, /-> untyped\z/]
        class ParcelMemo
          def token
            @token ||= false
          end
        end
      RUBY
    }.each do |label, (ruby, wanted)|
      Dir.mktmpdir do |dir|
        Shop.copy(dir, database: true)
        Probe.write(dir, "app/models/parcel_memo.rb", ruby)
        File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.types_from_bodies = true\n", mode: "a")
        status, _, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, status, "#{label}: #{err}"
        rbs = File.read(File.join(dir, "sig/sigfactory/parcel_memo.rbs"))
        token = rbs.lines.find { _1.include?("def token:") }.to_s
        assert_match wanted, token.strip, "#{label}: #{token}"
      end
    end
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/models/parcel_memo.rb", <<~RUBY)
        class ParcelMemo
          def token
            @token ||= "t"
          end
        end
      RUBY
      Probe.write(dir, "app/models/parcel_memo_child.rb", <<~RUBY)
        class ParcelMemoChild < ParcelMemo
          def mark
            @token = 1
          end
        end
      RUBY
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.types_from_bodies = true\n", mode: "a")
      status, _, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, "subclass: #{err}"
      rbs = File.read(File.join(dir, "sig/sigfactory/parcel_memo.rbs"))
      token = rbs.lines.find { _1.include?("def token:") }.to_s
      assert_match(/-> untyped\z/, token.strip, "subclass: #{token}")
    end
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/models/memo_alone.rb", <<~RUBY)
        class MemoAlone
          def token
            @token ||= "t"
          end
        end
      RUBY
      Probe.write(dir, "lib/memo_token.rb", <<~RUBY)
        Object.new.instance_variable_set(:@token, 1)
      RUBY
      File.write(File.join(dir, "config/application.rb"), File.read(File.join(dir, "config/application.rb")).sub("require_relative \"../vendor/tracking/tracking\"\n", "require_relative \"../vendor/tracking/tracking\"\nrequire_relative \"../lib/memo_token\"\n"))
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.types_from_bodies = true\n", mode: "a")
      status, _, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, "unread lib write: #{err}"
      rbs = File.read(File.join(dir, "sig/sigfactory/memo_alone.rbs"))
      token = rbs.lines.find { _1.include?("def token:") }.to_s
      assert_match(/-> untyped\z/, token.strip, "unread lib write: #{token}")
    end
  ensure
    original.nil? ? ENV.delete("SIGFACTORY_IVAR_MEMO") : ENV["SIGFACTORY_IVAR_MEMO"] = original
  end

  def test_the_rounds_keep_the_memo_untyped_when_a_rake_file_names_the_write
    Shop.require!(self)
    original = ENV["SIGFACTORY_IVAR_MEMO"]
    ENV["SIGFACTORY_IVAR_MEMO"] = "1"
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/models/memo_alone.rb", <<~RUBY)
        class MemoAlone
          def token
            @token ||= "t"
          end
        end
      RUBY
      Probe.write(dir, "lib/tasks/memo_touch.rake", <<~RUBY)
        task :memo_touch do
          Object.new.instance_variable_set(:@token, 1)
        end
      RUBY
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.types_from_bodies = true\n", mode: "a")
      status, _, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, err
      rbs = File.read(File.join(dir, "sig/sigfactory/memo_alone.rbs"))
      token = rbs.lines.find { _1.include?("def token:") }.to_s
      assert_match(/-> untyped\z/, token.strip, token)
    end
  ensure
    original.nil? ? ENV.delete("SIGFACTORY_IVAR_MEMO") : ENV["SIGFACTORY_IVAR_MEMO"] = original
  end

  def test_the_scan_reads_a_template_that_writes_the_variable
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/views/memo_alone/show.html.erb", "<% instance_variable_set(:@token, 1) %>\n")
      Probe.write(dir, "app/views/memo_alone/quiet.html.erb", "<%= yield %>\n")
      texts = Sigfactory::Workspace.new(dir).memo_texts
      view = texts.keys.find { _1.end_with?("app/views/memo_alone/show.html.erb") }
      quiet = texts.keys.find { _1.end_with?("app/views/memo_alone/quiet.html.erb") }
      assert view, texts.keys.grep(/memo_alone/).inspect
      assert quiet, texts.keys.grep(/memo_alone/).inspect
      assert Sigfactory::Workspace.memo_open_file?(view, texts.fetch(view))
      refute Sigfactory::Workspace.memo_open_file?(quiet, texts.fetch(quiet))
    end
  end

  def test_memo_returns_the_old_value_or_the_write
    Hegel.test(test_cases: 40, seed: 11) do |tc|
      held = tc.draw(sampled_from([nil, false, "kept", :kept, 1]))
      written = tc.draw(sampled_from(["fresh", :fresh, 2]))
      box = Object.new
      box.instance_variable_set(:@token, held)
      value = (box.instance_variable_get(:@token) || box.instance_variable_set(:@token, written))
      if held
        assert_equal held, value
      else
        assert_equal written, value
      end
    end
  end
end
