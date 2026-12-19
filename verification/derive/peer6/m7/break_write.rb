require "open3"
require "json"
out=ARGV.fetch(0)
class WriterProbe
  def seed
    @saved=[1].each { break "s" }
  end
  def opaque(v)
    @saved=v
  end
  def run(trace)
    seed
    trace.each do |op|
      case op
      when :other then @other=1
      when :clear then @saved=nil
      when :integer then @saved=1
      when :opaque then opaque(yield)
      end
    end
    @saved
  end
end
letters={other:{store:{key:"@other",a:"number"}},clear:{store:{key:"@saved",a:"absent"}},
         integer:{store:{key:"@saved",a:"number"}},opaque:"opaque"}
paths=(0..4).flat_map { |n| letters.keys.repeated_permutation(n).to_a }
file="#{out}/writes.json"
File.write(file,JSON.generate(paths.map { |ops| {start:"text",ops:ops.map { |x| letters.fetch(x) }} }))
log,status=Open3.capture2e("lean","--run","#{__dir__}/BreakWrite.lean",file)
raise log unless status.success?
answers=JSON.parse(log.lines.last)
raise unless paths.size==answers.size
recovered=0
paths.zip(answers).each do |ops,answer|
  results=[nil,1,"s",false].repeated_permutation(ops.count(:opaque)).map do |values|
    v=WriterProbe.new.run(ops) { values.shift }
    v.nil? ? "nil" : "::#{v.class}"
  end.uniq
  if answer
    raise unless results==[answer]
    recovered+=1 if ops.include?(:opaque)
  else
    raise unless results.size==4
  end
end
p [answers.tally,recovered]
