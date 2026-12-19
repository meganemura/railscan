require "tmpdir"
require "json"
require "digest"
require "fileutils"
require "rbs"

def sha(file)
  Digest::SHA256.file(file).hexdigest
end

mode,facts,base,out,*args=ARGV
raise if File.exist?(out)
boot=sha(facts)
if mode=="pack"
  stages=[base,*args].each_cons(2).map do |before,after|
    evidence=JSON.parse(File.read(after+".json"))
    raise unless evidence.fetch("boot")==boot && evidence["verified"]==false && evidence["rename"]==false
    paths=[before,after].map { Dir.glob("**/*.rbs",base:_1).sort }
    raise unless paths.first==paths.last
    files=paths.first.filter_map do |path|
      a,b=[before,after].map { File.join(_1,path) }
      next if sha(a)==sha(b)
      x,y=[a,b].map { File.readlines(_1) }
      raise unless x.size==y.size
      edits=x.each_index.filter_map { |i| [i,x[i],y[i]] if x[i]!=y[i] }
      [path,sha(a),sha(b),edits]
    end
    {files:,evidence:}
  end
  File.write(out,JSON.generate({boot:,stages:}))
else
  raise unless %w[apply undo].include?(mode)
  data=JSON.parse(File.read(args.fetch(0)))
  raise unless data.fetch("boot")==boot
  reverse=mode=="undo"
  stages=data.fetch("stages")
  stages.reverse! if reverse
  target=out
  Dir.mktmpdir(".replay-",File.dirname(target)) do |dir|
    out=File.join(dir,"rbs")
    FileUtils.cp_r(base,out)
    stages.each do |stage|
      stage.fetch("files").each do |path,a,b,edits|
        raise unless path.match?(%r{\A[\w/]+\.rbs\z}) && !path.start_with?("/")
        dest=File.join(out,path)
        raise path unless sha(dest)==(reverse ? b : a)
        lines=File.readlines(dest)
        edits.each do |i,x,y|
          raise unless lines.fetch(i)==(reverse ? y : x)
          lines[i]=reverse ? x : y
        end
        RBS::Parser.parse_signature(lines.join)
        File.write(dest,lines.join)
        raise unless sha(dest)==(reverse ? a : b)
      end
    end
    File.rename(out,target)
  end
end
