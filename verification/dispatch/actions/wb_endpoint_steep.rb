require "sigfactory"
require_relative "wb_endpoint_guard"
module EndpointGuard
  TARGETS=sites(ARGV.first).select{|expr,*|["all",expr].include?(ENV.fetch("ENDPOINT"))}
  SEEN=[]
  def synthesize(node,hint:nil,condition:false)
    pair=super
    if node.type==:send && (loc=node.location.expression)
      TARGETS.each do |expr,type,pos,_|
        next unless loc.begin_pos==pos && loc.source==expr && Digest::SHA256.hexdigest(loc.source_buffer.source)==SHA
        SEEN<<expr
        return pair.with(type:checker.factory.type(RBS::Parser.parse_type(type)))
      end
    end
    pair
  end
end
Steep::TypeConstruction.prepend(EndpointGuard)
return if __FILE__!=$PROGRAM_NAME
path,base,out=ARGV
files=JSON.parse(File.read(base))["files"].select{|f|f["kind"]=="ruby"}.map{|f|f["path"]}
project=Sigfactory::Project.new(path)
rows=project.call_files(files)
raise unless EndpointGuard::SEEN.uniq.sort==EndpointGuard::TARGETS.map(&:first).sort
File.write(out,JSON.generate(files:rows,failed:project.failed))
