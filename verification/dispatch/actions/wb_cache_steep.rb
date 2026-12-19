require "sigfactory"
require_relative "wb_cache_guard"
module CacheGuard
  POS=site(ARGV.first).first
  SEEN=[]
  def synthesize(node,hint:nil,condition:false)
    pair=super
    if node.type==:send && (loc=node.location.expression) && loc.begin_pos==POS &&
        loc.source==NAME && Digest::SHA256.hexdigest(loc.source_buffer.source)==SHA
      SEEN << loc.begin_pos
      pair.with(type:checker.factory.type(RBS::Parser.parse_type("::Oauth::AccessToken")))
    else
      pair
    end
  end
end
Steep::TypeConstruction.prepend(CacheGuard)
if ENV["WITH_ENDPOINT"]=="1"
  require_relative "wb_endpoint_steep"
end
require_relative "wb_terminal_steep" if ENV["TERMINAL_EXIT"]=="1"
path,base,out=ARGV
files=JSON.parse(File.read(base))["files"].select{|f|f["kind"]=="ruby"}.map{|f|f["path"]}
project=Sigfactory::Project.new(path)
rows=project.call_files(files)
raise if CacheGuard::SEEN.empty?
raise if defined?(TerminalGuard) && TerminalGuard::SEEN.empty?
raise if defined?(EndpointGuard) && EndpointGuard::SEEN.uniq.sort!=EndpointGuard::TARGETS.map(&:first).sort
File.write(out,JSON.generate(files:rows,failed:project.failed))
