require "rbs"
require "json"
require "digest"
tsv,dir=ARGV
slots=File.readlines(tsv,chomp:true).map { |l| l.split("\t") }
raise unless slots.size==943
index=Hash.new { |h,k| h[k]=[] }
Dir[dir+"/**/*.rbs"].sort.each do |file|
  RBS::Parser.parse_signature(File.read(file)).last.each do |decl|
    next unless decl.respond_to?(:members)
    owner=decl.name.to_s
    via=owner.end_with?("::_Record")
    next if RBS::AST::Declarations::Interface===decl && !via
    decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      key=[owner.delete_suffix("::_Record"),(m.kind==:singleton).to_s,m.name.to_s]
      index[key]<<[via,m,file.delete_prefix(dir+"/")]
    end
  end
end
rows=slots.filter_map do |o,k,n,s,t|
  next unless t=="untyped"
  hits=index[[o,k,n]]
  reason=case
  when n=="initialize" && s=="result" then :constructor
  when %w[param:* param:**].include?(s) then :anonymous
  when hits.empty? then :no_direct
  when hits.all?(&:first)
    typed=hits.all? do |_,m,_|
      f=m.overloads.first.method_type.type
      type=if s=="result"
        f.return_type
      else
        f.required_positionals.find { |a| a.name.to_s==s.delete_prefix("param:") }&.type
      end
      type && !type.is_a?(RBS::Types::Bases::Any)
    end
    typed ? :interface_declared : :interface_open
  else :direct
  end
  [o,k,n,s,reason,hits.map { |via,m,file| [file,via,m.location.start_line] }]
end
puts JSON.pretty_generate(tsv:Digest::SHA256.file(tsv).hexdigest,counts:rows.map { |r| r[4] }.tally,rows:rows)
