# Load the same RailsFacts overlay + ModelCoverage index used for the denominator.
full,delta,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
base=ModelCoverage.index(full+"/sig/sigfactory")
current=ModelCoverage.index(delta)
rows=[]
held=[]
current.keys.sort.each do |key|
  pair=[base.fetch(key,[]),current.fetch(key)]
  next if pair.map { |ms| ms.map { _1.location.source } }.uniq.one?
  unless pair.all? { |ms| ms.one? && ms.first.overloads.one? && !ms.first.overloading? }
    held << key
    next
  end
  before,after=pair.map { _1.first.overloads.first.method_type.location.source }
  rows << {key:,before:,after:} unless before==after
end
File.write(out,JSON.generate({boot:,rows:,held:,verified:false,rename:false}))
p [rows.size,held.size]
