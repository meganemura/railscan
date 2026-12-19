require "prism"
require "json"
require "digest"

def sites(src)
  ast=Prism.parse(src)
  raise unless ast.success?
  rows=[]
  ast.value.breadth_first_search do |n|
    next false unless Prism::CallNode===n
    emit=->(key,kind){rows<<[n.location.start_line,key,kind]}
    case n.name
    when :allocate, :fail
      emit.call(n.name.to_s,"send")
    when :attr_reader,:attr_accessor,:define_method
      args=n.arguments&.arguments || []
      args=args.take(1) if n.name==:define_method
      args.each do |arg|
        name=case arg
        when Prism::StringNode, Prism::SymbolNode then arg.unescaped
        else "?"
        end
        emit.call(name,n.name.to_s)
      end
    end
    false
  end
  rows.sort
end
out,*roots=ARGV
Dir.mkdir(out)
roots.each do |root|
  files=Dir.chdir(root){Dir["app/**/*.rb"].sort}
  report=files.map do |f|
    src=File.read("#{root}/#{f}")
    [f,Digest::SHA256.hexdigest(src),sites(src)]
  end
  all=report.flat_map(&:last)
  p [File.basename(root),files.size,all.map(&:last).tally,all.select{|_,n,_|%w[? fail allocate render head].include?(n)}]
  File.write("#{out}/#{File.basename(root)}.json",JSON.generate(report))
end
