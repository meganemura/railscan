require "json"
require "fileutils"
source,out=ARGV
body=File.read(source)[/^    def to_app$.*?^    end$/m] or abort
Dir.mkdir(out)
%w[app sig].each{|dir|Dir.mkdir("#{out}/#{dir}")}
File.write("#{out}/Steepfile","target :app do\n check 'app'\n signature 'sig'\nend\n")
matrix=%w[untyped Proc nil].product(%w[untyped Array[untyped] Array[Proc]],%w[untyped URLMap],%w[untyped nil])
File.write("#{out}/app/probe.rb",matrix.each_index.map{|i|"class Probe#{i}\n#{body}\nend\n"}.join)
File.write("#{out}/sig/probe.rbs","class URLMap\nend\n"+matrix.each_with_index.map do |(run,use,ret,map),i|
  "class Probe#{i}\n @run: #{run}\n @use: #{use}\n @map: #{map}\n def generate_map: (untyped, untyped) -> #{ret}\n def to_app: () -> untyped\nend\n"
end.join)
File.write("#{out}/matrix.json",JSON.generate(matrix))
