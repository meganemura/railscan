# Disposable shop copy, real Writer scaffold. This bypasses production
# settlement and has no authority to issue user-facing types.
require "test_helper"
require_relative "observer"
require_relative "../../metrics/untyped_roots"

class SafeShop < Minitest::Test
  TICKET = "app/services/parcel_ticket.rb"
  RELAY = "app/services/parcel_relay.rb"
  def check(dir)
    json = File.join(dir, "report.json")
    out, status = Open3.capture2e(Shop::UNBUNDLED, "scarp", "check", "--format=json", "--calls",
      "--output=#{json}", chdir: dir, unsetenv_others: true)
    assert_includes [0, 1], status.exitstatus, out
    files = JSON.parse(File.read(json)).fetch("files").reject { _1["kind"] == "signature" }
    assert files.all? { _1["status"] == "typed" }
    notes = files.flat_map { |file| file.fetch("diagnostics").map { [file["path"], _1] } }.tally
    relay = files.find { _1["path"] == RELAY }.fetch("calls")
    [notes, relay]
  end

  def rename(dir, write)
    tool = ENV.fetch("TYDY")
    env = Shop::UNBUNDLED.merge("BUNDLE_GEMFILE" => "#{tool}/Gemfile")
    cmd = ["ruby", "-rscarp", "-e", 'exec(Scarp.command_env, "bundle", "exec", "ruby",
      "-I" + ARGV[0] + "/lib", ARGV[0] + "/exe/tydy", "rename", "ParcelTicket#stamp", "mark",
      "--root", Dir.pwd, "--strict", "--checker", Scarp.executable, *ARGV.drop(1))', tool]
    cmd << "--write" if write
    out, err, status = Open3.capture3(env, *cmd, chdir: dir, unsetenv_others: true)
    assert_includes [0, 1], status.exitstatus, err
    raise err unless out.lines.last
    JSON.parse(out.lines.last).fetch("result")
  end

  def snapshot(dir)
    Dir.glob("{app,test,sig}/**/*.{rb,rbs}", base: dir).to_h { |path| [path, File.binread(File.join(dir, path))] }
  end

  def run_values(files)
    scope = Module.new
    scope.module_eval(files.fetch(TICKET))
    scope.module_eval(files.fetch(RELAY))
    [true, false].map { scope::ParcelRelay.new.start(_1, nil) }
  end

  # Caller inventory for these two generated files. Half-open byte
  # ranges are converted to the checker units only for ASCII text.
  def aligned?(ticket, relay, proof, calls)
    return false unless relay.ascii_only? && Digest::SHA256.hexdigest(ticket + relay) == proof[:sha256]
    expected = proof[:sites].filter_map do |pos, (name, finish)|
      next unless [:carry, :visit].include?(name)
      points = [pos, finish].flat_map do |offset|
        return false unless offset.between?(ticket.bytesize, ticket.bytesize + relay.bytesize)
        prefix = relay.byteslice(0, offset - ticket.bytesize)
        [prefix.count("\n") + 1, prefix.bytesize - (prefix.rindex("\n") || -1) - 1]
      end
      [points, name.to_s, ["::#{proof[:owner]}##{name}"]]
    end
    actual = calls.filter_map do |row|
      next unless %w[carry visit].include?(row["method_name"])
      return false unless row["kind"] == "typed" && row["node"] == "send"
      [UntypedRoots.range(row), row["method_name"], row["method_decls"]]
    end
    expected.sort == actual.sort && actual.uniq.length == actual.length
  end

  def test_nullable_bypass
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, TICKET), "class ParcelTicket\n  def stamp = 1\nend\n")
      File.write(File.join(dir, RELAY), <<~SRC)
        class ParcelRelay
          def start(flag, other) = (if flag; carry(nil, false); else; carry(ParcelTicket.new, true); end)
          private
          def visit(item) = carry(item, false)
          def carry(payload, again)
            visit(payload) if again
            payload&.stamp
          end
        end
      SRC
      File.open(File.join(dir, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.types_from_bodies = false" }
      %w[facts rbs].each do |command|
        status, out, err = Shop.sigfactory(dir, command)
        assert_equal 0, status, out + err
      end
      facts = JSON.parse(File.read(File.join(dir, Sigfactory::Workspace::FACTS)))
      steep = File.join(dir, "Steepfile")
      File.write(steep, Sigfactory::Steepfile.with_libraries(File.read(steep), facts.fetch("libraries").fetch("loaded"), {}))
      sig = File.join(dir, "sig/sigfactory/parcel_relay.rbs")
      original = File.read(sig)
      assert_includes original, "carry: (untyped payload, untyped again)"
      source = [TICKET, RELAY].map do |path|
        text = File.read(File.join(dir, path))
        assert_equal facts.dig("inputs", "files", path), Digest::SHA256.hexdigest(text)
        text
      end.join
      proof = Flow::Observer.new(source).analyze
      assert_equal :conditional, proof[:receiver_check]
      before, calls = check(dir)
      ticket = File.read(File.join(dir, TICKET))
      relay = File.read(File.join(dir, RELAY))
      assert aligned?(ticket, relay, proof, calls)
      targets = calls.each_index.select { |i| %w[carry visit].include?(calls[i]["method_name"]) }
      assert_equal 4, targets.length
      targets.each do |i|
        cut = calls.dup
        row = cut.delete_at(i)
        refute aligned?(ticket, relay, proof, cut)
        refute aligned?(ticket, relay, proof, calls + [row])
        refute aligned?(ticket, relay, proof, cut + [row.merge("method_decls" => ["::Other#carry"])])
      end
      changed = relay.sub("nil, false", "nil, true ")
      assert_equal relay.bytesize, changed.bytesize
      refute aligned?(ticket, changed, proof, calls)
      refute before.keys.any? { |path, _| [TICKET, RELAY].include?(path) }
      assert_equal "refused", rename(dir, false).fetch("verdict")
      render = ->(name) { proof[:conditional_types].fetch(name).map { _1 == "::NilClass" ? "nil" : _1 }.join(" | ") }
      partial = original.sub("untyped payload", "(#{render.call(:carry)}) payload")
      full = partial.sub("untyped item", "#{render.call(:visit)} item")
      File.write(sig, full)
      all, = check(dir)
      added = all.keys - before.keys
      assert_equal [[RELAY, "Ruby::ArgumentTypeMismatch"]], added.map { |path, note| [path, note["code"]] }
      File.write(sig, partial)
      notes, sends = check(dir)
      assert_equal before, notes
      assert aligned?(ticket, relay, proof, sends)
      assert_equal ["::ParcelTicket#stamp"], sends.find { _1["method_name"] == "stamp" }.fetch("method_decls")
      expected = snapshot(dir)
      values = run_values(expected)
      assert_equal [nil, 1], values
      result = rename(dir, true)
      assert_equal ["written","proven",3,0,0], result.values_at("verdict","proof","edits","blockers","assumptions"), result.inspect
      [TICKET, RELAY, "sig/sigfactory/parcel_ticket.rbs"].each { |path| expected[path] = expected.fetch(path).sub("stamp", "mark") }
      final = snapshot(dir)
      assert_equal expected.keys.sort, final.keys.sort
      assert_empty expected.keys.reject { |path| expected[path] == final[path] }
      assert_equal values, run_values(final)
      assert_equal before, check(dir).first
      puts "diagnostics=#{before.values.sum} unchanged, full +1, partial +0, strict +1"
    end
  end
end
