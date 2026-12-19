require "digest"
module Inputs238
  module_function
  def read(root,report)
    paths=Dir.glob("app/**/*.rb",base:root).sort
    sources=paths.to_h{|path| [path,File.read(File.join(root,path))]}
    raw=File.binread("#{root}/#{report}.json")
    holds=File.binread("#{root}/holds233.json")
    data=sources.map{|path,src|path+"\0"+Digest::SHA256.hexdigest(src)}.join("\0")
    actual=[data,raw,holds].map{|s|Digest::SHA256.hexdigest(s)}
    expected=%w[
      42db67279cec8eb1d0180cfd3159f616f66a1185b56e906d673d1d9c75983f0c
      7cb7475c21491b22568751496cd879c4d0e8edf4aca1790f372744a61f14956d
      9f005141b2037f0fa51d552c0ea533593c989e3c53fa2959de3cc45bb7328675
    ]
    raise ArgumentError,"stale source/report/holds" unless actual==expected
    [sources,JSON.parse(raw).fetch("files"),JSON.parse(holds),actual]
  end
end
