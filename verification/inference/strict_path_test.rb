require_relative "strict_path"
require "digest"

src = <<~'SRC'
  module Cacheable
    def refresh
      unless Rails.cache.exist?(key)
        update! **Box.new(token).fetch, now: true
      end
    end
    def key
      "key/#{Digest::SHA256.hexdigest(token)}"
    end
  end
SRC
def prove(src)
  StrictPath.prove(src,src.index("Box.new"),"Box","token")
end
raise unless prove(src)
raise if prove(src.sub("update!", "self.token = nil; update!"))
raise if prove(src.sub("hexdigest(token)", "hexdigest(token.to_s)"))
raise if prove(src.sub("hexdigest(token)", "hexdigest(other)"))
raise if prove(src.sub("hexdigest(token)", "hexdigest(token) rescue nil"))
raise if prove(src.sub("exist?(key)", "exist?(cached || key)"))
raise if prove(src.sub("**Box", "x: reset, **Box"))
begin
  Digest::SHA256.hexdigest(nil)
  raise
rescue TypeError
end
