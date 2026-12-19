require "sigfactory"
require "json"
roots=ARGV
rows=roots.to_h do |root|
  files=Dir.glob("{app,lib}/**/*.rb",base:root).sort
  raise if files.empty?
  fields=files.flat_map do |path|
    Sigfactory::Parameters.names_in(path,File.read(File.join(root,path))).filter_map do |entry|
      [path,entry.line,entry.owner,entry.how,entry.passes] if %w[dynamic public].include?(entry.how)
    end
  end
  [File.basename(root),fields]
end
puts JSON.generate(rows)
