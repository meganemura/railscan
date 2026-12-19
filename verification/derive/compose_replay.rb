# frozen_string_literal: true
require "tmpdir"
require "json"
require "digest"
require "rbconfig"

# The caller supplies the trusted input snapshot and the intended withdrawals.
# Rebuild from them, never from the submitted certificate's premise list.
root,base,claim,*lost = ARGV
def contents(dir)
  Dir.glob("**/*",File::FNM_DOTMATCH,base:dir).sort.filter_map do |p|
    file = File.join(dir,p)
    abort "symlink: #{p}" if File.symlink?(file)
    [p,Digest::SHA256.file(file).hexdigest] if File.file?(file)
  end.to_h
end
Dir.mktmpdir do |temp|
  fresh = "#{temp}/proof"
  system(RbConfig.ruby,"#{__dir__}/compose.rb",root,base,fresh,*lost,exception:true)
  a,b = [fresh,claim].map { contents(_1) }
  diff = (a.keys | b.keys).reject { a[_1] == b[_1] }
  abort "stale: #{diff.join(", ")}" unless diff.empty?
  puts "Exact replay: #{a.size} files"
end
