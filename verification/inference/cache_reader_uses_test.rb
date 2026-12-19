require_relative "cache_reader_uses"
def scan(src)
  CacheReaderUses.inventory(src,"Box",["items"]).map { _1[2] }
end
line = "x = Box.match(arg); "
raise unless scan(line+"x.items.include?(a)")==[:consumer]
raise unless scan(line+"x.items << 1")==[:hold]
raise unless scan(line+"x = other; x.items.include?(a)")==[:hold]
raise unless scan(line+"outer { inner { x.items.clear } }")==[:hold]
raise unless scan(line+"outer { inner { x.items.include?(a) } }")==[:consumer]
raise unless scan("outer { #{line}x.items.include?(a) }; outer { #{line} x.items.clear }")==[:consumer,:hold]
raise unless scan(line+"f(x)")==[:hold]
raise unless scan("3.times { Box.all }")==[:discard]
raise unless scan("x = Box.match(arg)&.items || []; x.include?(a)")==[:consumer]
