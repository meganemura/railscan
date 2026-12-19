require "json"
out,full,revoked=ARGV
def read_sites(file)
  File.read(file).split("\0").flat_map do |entry|
    header=entry.split("\n\n",2).first
    path,*records=header.lines(chomp:true)
    records.map{|r|[path,r]}
  end
end
def results(file)
  JSON.parse(File.read(file)).fetch("files").select{|r|r["kind"]=="ruby"}.to_h{|f|[f.fetch("path"),f.fetch("results")]}
end
one=read_sites("#{out}/#{full}-1.tsv")
two=read_sites("#{out}/#{full}-2.tsv")
less=read_sites("#{out}/#{revoked}-1.tsv")
raise unless (one-two).empty? && (less-one).empty?
raise unless [less.size,one.size,two.size]==[48,50,51]
raise unless (two-less).all?{|path,line|path=="app/controllers/stories_controller.rb" && %w[@story @comment].include?(line.split("\t")[1])}
before=results("#{out}/#{full}-control.json")
after=results("#{out}/#{full}-2.json")
raise unless before==after
p [less.size,one.size,two.size,before.values.sum(&:size)]
