# frozen_string_literal: true

# Run only the closed synthetic bypass fixture. Never infer a contract
# from diagnostic counts, and never edit a user's checkout.
require "digest"
require "json"
require "open3"
require "scarp"
require "tmpdir"

SOURCE = <<~RUBY
  class Token
    def stamp = 1
  end
  class Chain
    def start(flag, other) = (if flag; carry(nil, false); else; carry(Token.new, true); end)
    private
    def visit(item) = carry(item, false)
    def carry(payload, again)
      visit(payload) if again
      payload&.stamp
    end
  end
RUBY

def signature(visit)
  <<~RBS
    class Token
      def stamp: () -> untyped
    end
    class Chain
      def start: (untyped, untyped) -> untyped
      private def visit: (#{visit}) -> untyped
      private def carry: (nil | ::Token, untyped) -> untyped
    end
  RBS
end

def behavior(source)
  space = Module.new
  space.module_eval(source)
  c = space::Chain.new
  [c.start(true, nil), c.start(false, nil), c.send(:visit, nil), c.send(:visit, space::Token.new)]
end

def inspect_calls(dir, selector, exact: false)
  target = File.join(dir, "calls.json")
  out, status = Open3.capture2e(Scarp.command_env, Scarp.executable, "check", "--calls",
                               "--format=json", "--output=#{target}", chdir: dir)
  raise out unless status.exitstatus == (exact ? 1 : 0)
  files = JSON.parse(File.read(target)).fetch("files")
  errors = files.flat_map { _1.fetch("diagnostics", []) }
  if exact
    raise errors.inspect unless errors.one? && errors.first.fetch("code") == "Ruby::ArgumentTypeMismatch" &&
                                errors.first.fetch("start") == { "line" => 9, "column" => 10 }
  else
    raise errors.inspect unless errors.empty?
    sites = files.find { _1["path"] == "chain.rb" }.fetch("calls").select { _1["method_name"] == selector }
    raise sites.inspect unless sites.one? && sites.first["node"] == "csend" &&
      sites.first["method_decls"] == ["::Token##{selector}"] && sites.first["receiver_type"] == "::Token"
  end
  env = { "BUNDLE_GEMFILE" => File.expand_path("Gemfile") }
  result, exit_state = Open3.capture2e(env, "bundle", "exec", "steep", "check", "-j1", chdir: dir)
  if exact
    raise result unless exit_state.exitstatus == 1 && result.include?("chain.rb:9:10:") &&
                        result.include?("Ruby::ArgumentTypeMismatch") && result.include?("Detected 1 problem")
  else
    raise result unless exit_state.success?
  end
end

def seal(dir, before, decl, after, edited, negative: false)
  # Only the sealed ASCII template and synthetic mutations enter Lean.
  values = [before, decl, after, edited]
  raise "outside fragment" unless values.all? { /\A[ A-Za-z0-9_?():;,|&.>=\n-]+\z/.match?(_1) }
  args = values.map(&:dump).join(" ")
  code = ["import Seal", "open Expanded.Seal",
          "example : check #{args} = #{!negative} := by decide +kernel"]
  file = File.join(dir, "Actual.lean")
  File.write(file, code.join("\n") + "\n")
  system("lean", file, exception: true)
  File.unlink(file)
end

def mutation
  altered = SOURCE.sub("carry(item, false)", "item ? carry(item, false) : item.stamp")
  scope = Module.new
  scope.module_eval(altered)
  c = scope::Chain.new
  raise "entry changed" unless [c.start(true, nil), c.start(false, nil)] == [nil, 1]
  begin
    c.send(:visit, nil)
    raise "expected invalid direct invocation"
  rescue NoMethodError => e
    raise unless e.name == :stamp && e.receiver.nil?
  end
  altered
end

Dir.mktmpdir do |dir|
  Dir.mkdir("#{dir}/sig")
  File.write("#{dir}/Steepfile", "target :app do\n disable_collection\n check 'chain.rb'\n signature 'sig'\nend\n")
  rb = "#{dir}/chain.rb"
  rbs = "#{dir}/sig/probe.rbs"
  File.write(rb, SOURCE)
  File.write(rbs, signature("::Token"))
  inspect_calls(dir, "stamp", exact: true)
  puts "exact: Scarp and Steep mismatch on 9:10"
  pair = signature("nil | ::Token")
  File.write(rbs, pair)
  inspect_calls(dir, "stamp")
  if ARGV.include?("--seal")
    expected = SOURCE.gsub("stamp", "mark")
    edited = pair.sub("stamp", "mark")
    seal(dir, File.binread(rb), File.binread(rbs), expected, edited)
    seal(dir, mutation, pair, expected, edited, negative: true)
    seal(dir, SOURCE, signature("::Token"), expected, edited, negative: true)
    seal(dir, SOURCE, pair, expected.sub("&.", "."), edited, negative: true)
    seal(dir, SOURCE, pair, expected, pair, negative: true)
    puts "sealed pre-edit plan and rejected four mismatches"
  end
  raise unless behavior(SOURCE) == [nil, 1, nil, 1]
  puts "expanded: #{Digest::SHA256.hexdigest(SOURCE)} both clean, one Token#stamp"
  tool = File.expand_path(ENV.fetch("TYDY"))
  args = ["bundle", "exec", "ruby", "-I#{tool}/lib", "#{tool}/exe/tydy", "rename",
          "Token#stamp", "mark", "--root", dir, "--strict", "--checker", Scarp.executable, "--write"]
  out, err, status = Open3.capture3(Scarp.command_env.merge("BUNDLE_GEMFILE" => "#{tool}/Gemfile", "BUNDLE_LOCKFILE" => "#{tool}/Gemfile.lock"), *args, chdir: dir)
  raise err unless status.success?
  result = JSON.parse(out.lines.last).fetch("result")
  raise result.inspect unless result.values_at("verdict", "proof", "edits", "blockers", "assumptions") ==
                              ["written", "proven", 3, 0, 0]
  raise unless File.read(rb) == SOURCE.gsub("stamp", "mark") && File.read(rbs) == pair.sub("stamp", "mark")
  raise unless behavior(File.read(rb)) == behavior(SOURCE)
  seal(dir, SOURCE, pair, File.binread(rb), File.binread(rbs)) if ARGV.include?("--seal")
  inspect_calls(dir, "mark")
  puts "strict written/proven, three edits, both clean, results [nil,1,nil,1]"
end
