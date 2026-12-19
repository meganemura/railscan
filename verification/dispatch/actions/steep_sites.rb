require "sigfactory"
file,*runs=ARGV
runs.each do |run|
  folder=Dir.glob("#{run}/check.*").max_by { File.mtime(_1) }
  project=Sigfactory::Project.new(folder)
  files=project.call_files([file])
  raise unless project.failed.empty?
  p [run,files.first["diagnostics"].map { |d| [d["start"]["line"],d["code"],d["message"].to_s[0,120]] }]
end
