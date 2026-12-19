require "prism"
require "json"
require "digest"
slots=JSON.parse(File.read(File.join(__dir__,"lb326.json")))
raise unless slots.size==37 && slots.to_h.size==37
slots.each_with_index do |(id,type),i|
  owner,name=id.split("#")
  file=owner.split("::").last.gsub(/([a-z])([A-Z])/,'\1_\2').downcase
  paths=Dir["tmp/full1526a/app/**/#{file}.rb","tmp/ix136/extras/**/#{file}.rb"]
  paths.each do |path|
    src=File.read(path)
    n=Prism.parse(src).value.breadth_first_search{|d|Prism::DefNode===d && d.name.to_s==name}
    next unless n
    puts "#{i+1} #{id} #{path}:#{n.location.start_line} #{type}"
    puts n.slice.lines.reject{|l|l.strip.start_with?("#")}.map(&:strip).join(" ") if ENV["BODY"]
  end
end
