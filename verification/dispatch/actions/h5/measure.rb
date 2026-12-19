require "sigfactory"
require "sigfactory/project"
require "json"
%w[allbool check1764].each do |folder|
  root=File.join(ENV.fetch("FROZEN"),folder)
  pr=Sigfactory::Project.new(root)
  files=pr.checked_files
  rows={locals:pr.local_writes.map(&:to_h),results: pr.results.map(&:to_h),assignments:pr.assignments.map(&:to_h)}
  p [folder,files.size,rows.transform_values(&:size),pr.failed.size]
  p pr.failed
  File.write("tmp/#{folder}.#{ARGV.first}.json",JSON.generate(rows))
end
