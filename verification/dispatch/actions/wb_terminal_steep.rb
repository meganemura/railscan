require "sigfactory"
require_relative "wb_terminal_guard"
module TerminalGuard
  TARGET=site(ARGV.first,ENV.fetch("EXIT_LEDGER"))
  SEEN=[]
  def synthesize(node,hint:nil,condition:false)
    pair=super
    if node.type==:block && (loc=node.location.expression) && loc.begin_pos==TARGET[4] &&
        loc.source==TARGET[5] && Digest::SHA256.hexdigest(loc.source_buffer.source)==TARGET[1]
      SEEN << loc.begin_pos
      pair.with(type:checker.factory.type(RBS::Parser.parse_type("bot")))
    else
      pair
    end
  end
end
Steep::TypeConstruction.prepend(TerminalGuard)
return if __FILE__!=$PROGRAM_NAME
path,base,out=ARGV
files=JSON.parse(File.read(base))["files"].select{|f|f["kind"]=="ruby"}.map{|f|f["path"]}
project=Sigfactory::Project.new(path)
rows=project.call_files(files)
raise if TerminalGuard::SEEN.empty?
File.write(out,JSON.generate(files:rows,failed:project.failed))
