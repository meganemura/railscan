# Isolate the four normal exit routes without touching any service.
class Fetch
  def initialize(mode)
    @mode=mode
  end

  def fetch(key,&block)
    case @mode
    when :hit then [:old]
    when :error then raise Errno::ENOENT
    else block.call(key,Object.new)
    end
  end
end

def load_page(store, direct, &)
  return yield if direct
  begin
    store.fetch("topics hidden=true", &)
  rescue Errno::ENOENT
    yield
  end
end

[[:hit,true],[:hit,false],[:miss,false],[:error,false]].each do |mode,direct|
  run=0
  result=load_page(Fetch.new(mode),direct){ run+=1; [[],false] }
  stale=mode==:hit && !direct
  raise unless run==(stale ? 0 : 1) && result==(stale ? [:old] : [[],false])
  p [mode,direct,run,result]
end
