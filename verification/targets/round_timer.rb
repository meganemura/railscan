# Preload: times sigfactory's phases without changing lib/. Inclusive seconds per name.
# bundle exec itself loads RUBYOPT before the bundle is set up, and a
# require then would activate gems ahead of the lock.
return unless $LOADED_FEATURES.any? { _1.end_with?("bundler/setup.rb") }

require "json"
require "sigfactory"
$t336 = Hash.new { |h, k| h[k] = [0, 0.0] }
def t336_wrap(mod, names, label, singleton: false)
  target = singleton ? mod.singleton_class : mod
  m = Module.new do
    names.each do |n|
      next unless target.method_defined?(n) || target.private_method_defined?(n)
      define_method(n) do |*a, **k, &b|
        s = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        begin
          super(*a, **k, &b)
        ensure
          r = $t336["#{label}#{n}"]; r[0] += 1; r[1] += Process.clock_gettime(Process::CLOCK_MONOTONIC) - s
        end
      end
    end
  end
  target.prepend(m)
end
S = Sigfactory
t336_wrap(S::ScarpProject, %i[check in_checked_root tree results assignments calls diagnostics queries call_files source], "Scarp#")
t336_wrap(S::Project, %i[results assignments calls diagnostics reread], "Project#")
t336_wrap(S::Workspace, %i[settle write_signatures fresh_facts results_key written_variables module_calls receivers helper_forwards nil_answers written_readers], "Workspace#")
t336_wrap(S::Results, %i[decide variables with_concerns], "Results.", singleton: true)
t336_wrap(S::Parameters, %i[decide types names_in words], "Parameters.", singleton: true) rescue nil
t336_wrap(S::Assigned, %i[concerns], "Assigned.", singleton: true)
at_exit do
  if (out = ENV["T336_OUT"])
    rows = $t336.sort_by { |_, v| -v[1] }.to_h { |k, (c, s)| [k, [c, s.round(2)]] }
    File.open(out, "a") { |f| f.puts JSON.generate("argv" => ARGV, "t" => rows) }
  end
end
at_exit do
  if (out = ENV["T336_OUT"])
    hwm = File.read("/proc/self/status")[/VmHWM:\s+(\d+)/, 1].to_i rescue 0
    File.open(out + ".mem", "a") { |f| f.puts "#{ARGV.first} #{hwm}" }
  end
end
