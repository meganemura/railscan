# frozen_string_literal: true
require_relative "delivery_state"
out,mode = ARGV
raise unless %w[intersection strict].include?(mode)
ENV["WRITE_BOUND"] = mode
root = "#{out}/overlay"
checker = ENV.fetch("SIGFACTORY_CHECKER")
file = Dir["#{out}/#{checker}-before/*/report.json"].max_by { File.basename(File.dirname(_1)).to_i }
baseline = JSON.parse(File.read(file))
raise unless baseline["state"] == baseline["updated"]
prior = File.join(File.dirname(file),"sig")
flow = DeliveryState.new(root,controllers:true,prior:prior)
libs = Sigfactory::Facts.load("#{root}/.sigfactory/facts.json").libraries.loaded
claims,origins = WriteBound.solve(flow.rows,{})
raise claims.inspect unless claims.size == 2
# Always retain both proposed contracts and their assumptions in evidence.
chosen = claims.reject { |_,(_,nullable,_)| mode == "strict" && nullable }
dest = "#{out}/#{checker}-#{mode}-variant"
Dir.mkdir(dest)
start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
Dir.mktmpdir do |copy|
  %w[app test extras lib Steepfile].each { FileUtils.cp_r("#{root}/#{_1}",copy) if File.exist?("#{root}/#{_1}") }
  Dir.mkdir("#{copy}/sig")
  Dir.children("#{root}/sig").each { |f| FileUtils.cp_r("#{root}/sig/#{f}","#{copy}/sig") unless f == "sigfactory" }
  sig = "#{copy}/sig/sigfactory"
  flow.render(sig,chosen)
  project = Sigfactory::Project.open(copy)
  raise unless project.class.name == baseline.fetch("checker")
  project.reading(libs)
  notes = project.diagnostics.map { |d,_| d.to_s.gsub(copy,".") }.sort
  paths = project.checked_files
  raise unless (flow.rows.map { _1[:path] }.uniq - paths).empty?
  positions = project.call_files(paths).flat_map do |f|
    raise unless f["status"] == "typed"
    f["calls"].map { [[f["path"],*_1.values_at("start","end","method_name")],*_1.values_at("kind","method_decls","return_type")] }
  end
  raise unless positions.map(&:first).tally == baseline["positions"].map(&:first).tally
  delta = DeliveryPositions.compare(root,prior,sig)
  result = {mode_name:ENV["WRITE_BOUND"],verified:false,mode:,claims:chosen.to_a,origins:,notes:,positions:,delta:,
    baseline:Digest::SHA256.file(file).hexdigest,summary:Inventory.summary(Inventory.measure(root,sig)),
    elapsed:Process.clock_gettime(Process::CLOCK_MONOTONIC)-start,hwm:File.read("/proc/self/status")[/^VmHWM:.*$/]}
  File.write("#{dest}/result.json",JSON.pretty_generate(result))
  %w[annotation write_bounds].each { |n| FileUtils.cp("#{sig}/#{n}.rbs",dest) }
  p [checker,mode,result[:summary],notes-baseline["notes"],baseline["notes"]-notes,result[:elapsed],result[:hwm]]
end
