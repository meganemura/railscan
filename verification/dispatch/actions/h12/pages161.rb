load File.join(__dir__,"predicate160.rb")
root=ARGV.fetch(0)
file="app/helpers/application_helper.rb"
src=File.read("#{root}/#{file}")
rows=[]
if JSON.parse(File.read("#{root}/predicate160.json")).fetch("application_helper#page_numbers_for_pagination").fetch("active")
  # First possible heterogeneous write through last read, including join paths.
  src.lines.each_with_index do |line,i|
    next unless (160..172).cover?(i+1)
    line.scan(/\bpages\b/) do
      rows << "#{src.lines.take(i).join.bytesize+Regexp.last_match.begin(0)}\tpages\tappend_string"
    end
  end
  raise unless rows.size==7
end
File.write("#{root}/pages.tsv",[file,*rows].join("\n")+"\n\n"+src)
File.write("#{root}/before161.tsv",File.read("tmp/pre161.tsv"))
ARGV.replace([root,"before161","pages"])
load File.join(__dir__,"merge_sites.rb")
