# Synthetic experiment. Generate trusted cases afresh, never execute a
# submitted JSON program. Edits are confined to temporary directories.
require "scarp"
require "tmpdir"
require "open3"
require_relative "safe_cases"

def rename(dir, write: false)
  tool = File.expand_path(ENV.fetch("TYDY"))
  args = ["bundle", "exec", "ruby", "-I#{tool}/lib", "#{tool}/exe/tydy", "rename",
          "Token#stamp", "mark", "--root", dir, "--strict", "--checker", Scarp.executable]
  args << "--write" if write
  out, err, status = Open3.capture3(Scarp.command_env.merge("BUNDLE_GEMFILE" => "#{tool}/Gemfile"), *args, chdir: dir)
  raise err unless [0, 1].include?(status.exitstatus)
  JSON.parse(out.lines.last).fetch("result")
end

def calls(dir, probe: false)
  file = File.join(dir, "calls.json")
  out, status = Open3.capture2e(Scarp.command_env, Scarp.executable, "check", "--calls",
                               "--format=json", "--output=#{file}", chdir: dir)
  raise out unless status.success? || (probe && status.exitstatus == 1)
  doc = JSON.parse(File.read(file)).fetch("files")
  return doc.flat_map { _1.fetch("diagnostics", []) } if probe
  raise unless doc.all? { _1.fetch("diagnostics", []).empty? }
  doc.find { _1["path"] == "chain.rb" }.fetch("calls")
end

def steep(dir)
  env = {"BUNDLE_GEMFILE" => File.expand_path("Gemfile")}
  out, status = Open3.capture2e(env, "bundle", "exec", "steep", "check", "-j1", chdir: dir)
  return true if status.success?
  raise out unless status.exitstatus == 1 && out.include?("Diagnostic ID: Ruby::ArgumentTypeMismatch") &&
    out.include?("chain.rb:9:10:") && out.include?("Detected 1 problem")
  false
end

def behavior(text)
  scope = Module.new
  scope.module_eval(text)
  [nil, false, true].product([nil, false, Object.new]).map { |a,b| scope::Chain.new.start(a,b) }
end

def signature(types = {})
  render = lambda do |name|
    values = types[name]
    next "untyped" unless values
    values.sort.map { _1 == "::NilClass" ? "nil" : _1 }.join(" | ")
  end
  <<~RBS
    class Token
      def stamp: () -> untyped
    end
    class Chain
      def start: (untyped, untyped) -> untyped
      private def visit: (#{render.call(:visit)}) -> untyped
      private def carry: (#{render.call(:carry)}, untyped) -> untyped
    end
  RBS
end

%w[known optional bypass nil_only false_payload external falsey ordinary].each do |label|
  text = specimen(SAFE_CONTROLS.fetch(label.to_sym).first, label == "ordinary" ? "." : "&.")
  proof = Flow::Observer.new(text).analyze
  Dir.mktmpdir do |dir|
    Dir.mkdir("#{dir}/sig")
    File.write("#{dir}/Steepfile", "target :app do\n disable_collection\n check 'chain.rb'\n signature 'sig'\nend\n")
    rb = "#{dir}/chain.rb"
    rbs = "#{dir}/sig/probe.rbs"
    File.write(rb, text)
    File.write(rbs, signature)
    initial = rename(dir)
    raise initial.inspect unless initial["verdict"] == "refused"
    if proof[:receiver_check] != :conditional
      raise unless File.read(rb) == text && File.read(rbs) == signature
      puts "#{label}: held"
      next
    end
    # Search all nonempty subsets of the same precomputed solution.
    # No type is inferred from checker success or from runtime results.
    types = proof.fetch(:conditional_types)
    eligible = []
    types.size.downto(1) do |size|
      types.keys.combination(size) do |keys|
        candidate = signature(types.slice(*keys))
        File.write(rbs, candidate)
        issues = calls(dir, probe: true)
        ok = steep(dir)
        raise issues.inspect unless ok == issues.empty?
        unless ok
          raise issues.inspect unless issues.one? && issues.first["code"] == "Ruby::ArgumentTypeMismatch" &&
            issues.first["start"] == {"line" => 9, "column" => 10}
          puts "#{label} #{keys}: both rejected"
          next
        end
        found = calls(dir).select { _1["method_name"] == "stamp" }
        next unless found.one? && found.first["node"] == "csend" &&
          found.first["method_decls"] == ["::Token#stamp"] && found.first["receiver_type"] == "::Token"
        eligible << [keys, candidate]
      end
    end
    keys, typed = eligible.max_by { |ks, _| ks.length }
    puts "#{label}: eligible #{eligible.map(&:first)}"
    raise unless keys&.sort == (label == "bypass" ? [:carry] : [:carry, :visit])
    File.write(rbs, typed)
    result = rename(dir, write: true)
    raise result.inspect unless result["proof"] == "proven" && result.values_at("verdict", "edits", "blockers", "assumptions") == ["written", 3, 0, 0]
    raise unless File.read(rb) == text.gsub("stamp", "mark") && File.read(rbs) == typed.sub("stamp", "mark")
    raise unless behavior(text) == behavior(File.read(rb))
    raise unless calls(dir).any? { _1["method_decls"] == ["::Token#mark"] }
    raise unless steep(dir)
    puts "#{label}: #{result.inspect}"
  end
end
