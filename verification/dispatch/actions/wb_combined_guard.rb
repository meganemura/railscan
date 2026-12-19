# Compose only patches derived from the identical pinned upstream compiler.
require "tmpdir"
require "rbconfig"
root,path=ARGV
src=File.read(path)
anchor="Ok(pair) => pair,"
raise unless src.scan(anchor).one?
left,right=src.split(anchor,2)
edits=Dir.mktmpdir do |dir|
  (ENV["TERMINAL_EXIT"]=="1" ? %w[cache endpoint terminal] : %w[cache endpoint]).map do |name|
    file=File.join(dir,name+".rs")
    File.write(file,src)
    system(RbConfig.ruby,__dir__+"/wb_#{name}_guard.rb",root,*(name=="terminal" ? [ENV.fetch("EXIT_LEDGER")] : []),file,exception:true)
    patch=File.read(file).delete_prefix(left).delete_suffix(right)
    raise unless patch.include?(anchor)
    patch.sub(anchor,"")
  end
end
File.write(path,left+edits.join+anchor+right)
